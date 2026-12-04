import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:unitransporte/bootstrap.dart';
import 'package:unitransporte/core/format.dart';
import 'package:unitransporte/core/retry.dart';
import 'package:unitransporte/data/backend.dart';
import 'package:unitransporte/data/document_store.dart';
import 'package:unitransporte/data/models.dart';
import 'package:unitransporte/data/seed.dart';
import 'package:unitransporte/data/store.dart';

final _now = DateTime.utc(2026, 12, 3, 12);

class _MetadataStore extends MemoryStore {
  final List<String> events = [];
  bool fail = false;
  @override
  Future<void> save(String value) async {
    if (fail) throw const AppException('Servidor recusou a gravação.');
    await super.save(value);
    events.add('metadata');
  }
}

class _GuardedDocuments extends MemoryDocumentStore {
  _GuardedDocuments(this.metadata);
  final _MetadataStore metadata;
  @override
  Future<void> put(String documentId, List<int> bytes) async {
    final saved = await metadata.load();
    expect(saved, isNotNull, reason: 'O upload exige metadados persistidos.');
    final data = AppData.decode(saved!);
    expect(data.documents.any((document) => document.id == documentId), isTrue);
    metadata.events.add('file');
    await super.put(documentId, bytes);
  }
}

void main() {
  test(
    'dois aparelhos com o mesmo relógio criam identificadores distintos',
    () {
      LocalBackend repository() => LocalBackend(
        data: buildSeed(_now),
        store: MemoryStore(),
        clock: FixedClock(_now),
        requireDocuments: false,
      );
      final first = repository();
      final second = repository();
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      UserAccount register(LocalBackend backend, String email) =>
          backend.registerStudent(
            name: 'Pessoa Teste',
            email: email,
            phone: '75999999999',
            password: 'senha123',
            collegeId: 'college-aurora',
            documents: const [],
          );
      expect(
        register(first, 'primeiro@example.com').id,
        isNot(register(second, 'segundo@example.com').id),
      );
    },
  );

  group('Persistência de documentos', () {
    test(
      'metadados são confirmados antes dos arquivos e falha pode ser retomada',
      () async {
        final store = _MetadataStore()..fail = true;
        final documents = _GuardedDocuments(store);
        final backend = LocalBackend(
          data: buildSeed(_now),
          store: store,
          clock: FixedClock(_now),
          documentStore: documents,
        );
        addTearDown(backend.dispose);
        final user = backend.registerStudent(
          name: 'Pessoa Teste',
          email: 'teste@example.com',
          phone: '75999999999',
          password: 'senha123',
          collegeId: 'college-aurora',
          documents: [
            for (final type in DocumentType.values)
              PickedDocument(
                type: type,
                fileName: 'ficticio.txt',
                mimeType: 'text/plain',
                bytes: utf8.encode('Fictício'),
              ),
          ],
        );
        await expectLater(
          backend.flush(throwOnError: true),
          throwsA(isA<AppException>()),
        );
        expect(store.events, isEmpty);
        store.fail = false;
        await backend.retryPersistence();
        expect(store.events, ['metadata', 'file', 'file', 'file']);
        expect(backend.hasPendingFiles, isFalse);
        final first = backend
            .documentsFor(requesterId: user.id, studentId: user.id)
            .first;
        expect(await documents.get(first.id), isNotEmpty);
      },
    );

    test(
      'formato legado mantém vínculos e recebe identificadores canônicos',
      () {
        final json = buildSeed(_now).toJson()..['version'] = 2;
        final rows = json['confirmations']! as List;
        (rows.first as Map)['id'] = 'identificador-antigo';
        final migrated = AppData.fromJson(json);
        for (final row in migrated.confirmations) {
          expect(row.id, '${row.tripId}_${row.studentId}');
        }
        for (final call in migrated.rollCalls) {
          expect(call.id, call.tripId);
        }
        expect(migrated.confirmations.length, rows.length);
        expect(migrated.toJson()['version'], AppData.schemaVersion);
      },
    );
  });

  test('a volta demonstrável continua no dia mesmo depois das 21h', () {
    for (final hour in [21, 22, 23]) {
      final now = DateTime.utc(2026, 12, 4, hour - 21, 58);
      final today = isoDate(toBahia(now));
      final data = buildSeed(now);
      for (final id in ['trip-aurora-volta-hoje', 'trip-serra-volta-hoje']) {
        expect(
          data.trips.singleWhere((trip) => trip.id == id).serviceDate,
          today,
        );
      }
      expect(data.audit.every((entry) => entry.atUtc == now), isTrue);
    }
  });

  group('Retentativas de leitura', () {
    test(
      'erro temporário usa espera exponencial limitada com jitter',
      () async {
        var attempts = 0;
        final waits = <Duration>[];
        final policy = RetryPolicy(
          wait: (duration) async {
            waits.add(duration);
          },
          random: () => 0.5,
        );
        final result = await policy.read(() async {
          if (++attempts < 3) throw StateError('temporário');
          return 'ok';
        }, isTransient: (_) => true);
        expect(result, 'ok');
        expect(waits, [
          const Duration(milliseconds: 250),
          const Duration(milliseconds: 500),
        ]);
      },
    );
    test('permissão negada não é repetida', () async {
      var attempts = 0;
      final policy = RetryPolicy(
        wait: (_) async => fail('Não deveria esperar.'),
      );
      await expectLater(
        policy.read(() async {
          attempts++;
          throw const AppException('Acesso negado.', code: 'forbidden');
        }, isTransient: (_) => false),
        throwsA(isA<AppException>()),
      );
      expect(attempts, 1);
    });
  });

  testWidgets(
    'inicialização informa carregamento, falha e oferece recuperação',
    (tester) async {
      var calls = 0;
      final gate = Completer<Widget>();
      await tester.pumpWidget(
        BootstrapApp(
          load: () {
            calls++;
            return calls == 1
                ? gate.future
                : Future.value(
                    const MaterialApp(home: Text('Aplicativo aberto')),
                  );
          },
        ),
      );
      expect(find.text('Preparando suas viagens…'), findsOneWidget);
      gate.completeError(StateError('Rede indisponível'));
      await tester.pumpAndSettle();
      expect(
        find.text('Não foi possível abrir o UniTransporte.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Tentar novamente'));
      await tester.pumpAndSettle();
      expect(find.text('Aplicativo aberto'), findsOneWidget);
      expect(calls, 2);
    },
  );
}
