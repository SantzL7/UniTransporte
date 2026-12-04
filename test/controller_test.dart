import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:unitransporte/core/telemetry.dart';
import 'package:unitransporte/data/auth_gateway.dart';
import 'package:unitransporte/data/backend.dart';
import 'package:unitransporte/data/controller.dart';
import 'package:unitransporte/data/document_store.dart';
import 'package:unitransporte/data/models.dart';
import 'package:unitransporte/data/seed.dart';
import 'package:unitransporte/data/store.dart';
import 'package:unitransporte/data/firebase/firebase_telemetry.dart';

final _now = DateTime.utc(2026, 12, 1, 10);
const _adminEmail = 'admin@unitransporte.demo';
const _mariaEmail = 'maria@unitransporte.demo';
const _newEmail = 'paula@exemplo.com';

/// Só os limites externos são controlados: regras, persistência ordenada e
/// recuperação continuam sendo executadas pelos objetos reais do aplicativo.
class _Store extends MemoryStore {
  Completer<void>? saveGate;
  Completer<void>? loadGate;
  Object? writeError;
  String? Function()? onLoad;
  int writes = 0;
  String? savedSnapshot;

  @override
  Future<void> save(String value) async {
    writes++;
    final gate = saveGate;
    saveGate = null;
    if (gate != null) await gate.future;
    if (writeError != null) throw writeError!;
    await super.save(value);
    savedSnapshot = value;
  }

  @override
  Future<String?> load() async {
    final gate = loadGate;
    loadGate = null;
    if (gate != null) await gate.future;
    return onLoad != null ? onLoad!() : super.load();
  }

  Future<String?> persistedValue() => super.load();
}

class _Documents extends MemoryDocumentStore {
  bool failDeletes = false;

  @override
  Future<void> delete(String documentId) async {
    if (failDeletes) {
      throw const AppException('Não foi possível apagar o comprovante.');
    }
    await super.delete(documentId);
  }
}

class _Auth extends LocalAuthGateway {
  _Auth(super.backend, this.email);

  String? email;
  String? googleEmail;
  bool google = false;
  Completer<void>? createGate;
  int creates = 0;
  int passwordChanges = 0;
  int verifications = 0;
  int googleReauthentications = 0;
  int passwordReauthentications = 0;
  int deletedAccounts = 0;
  int signOuts = 0;
  final discardedAccounts = <String>[];

  @override
  bool get isLocal => false;
  @override
  String? get currentEmail => email;
  @override
  String? get restoredEmail => email;
  @override
  String? get currentUid => email == null ? null : 'uid-$email';
  @override
  bool get supportsGoogleSignIn => true;
  @override
  bool get usesGoogleIdentity => google;

  @override
  Future<String?> createAccount(String email, String password) async {
    creates++;
    await createGate?.future;
    return 'uid-${email.toLowerCase()}';
  }

  @override
  Future<void> signIn(String email, String password) async {
    this.email = email;
  }

  @override
  Future<void> signInWithGoogle() async {
    google = true;
    email = googleEmail;
  }

  @override
  Future<void> reauthenticateGoogle() async {
    googleReauthentications++;
  }

  @override
  Future<void> verifyPassword(String email, String password) async {
    passwordReauthentications++;
    if (email != this.email || password != 'senha-correta') {
      throw const AppException('Credencial de reautenticação inválida.');
    }
  }

  @override
  Future<void> changePassword({
    required String email,
    required String currentPassword,
    required String newPassword,
  }) async {
    passwordChanges++;
  }

  @override
  Future<void> sendEmailVerification() async {
    verifications++;
  }

  @override
  Future<void> deleteCurrentAccount() async {
    deletedAccounts++;
  }

  @override
  Future<void> discardAccount(String email, String password) async {
    discardedAccounts.add(email);
  }

  @override
  Future<void> signOut() async {
    signOuts++;
    email = null;
  }
}

class _Telemetry extends TelemetryService {
  bool _enabled = false;
  bool failConsent = false;
  final events = <String>[];

  @override
  bool get available => true;
  @override
  bool get enabled => _enabled;
  @override
  Future<void> setConsent(bool allowed) async {
    if (failConsent) throw StateError('Diagnóstico indisponível.');
    _enabled = allowed;
  }

  @override
  Future<T> trace<T>(String name, Future<T> Function() operation) async {
    final result = await operation();
    if (_enabled) events.add(name);
    return result;
  }

  @override
  Future<void> reportFailure(
    String operation,
    Object error,
    StackTrace stack,
  ) async {
    if (_enabled) events.add(operation);
  }
}

class _Fixture {
  _Fixture(
    this.backend,
    this.store,
    this.documents,
    this.auth,
    this.controller,
  );

  final LocalBackend backend;
  final _Store store;
  final _Documents documents;
  final _Auth auth;
  final AppController controller;
  bool controllerDisposed = false;

  void disposeController() {
    controller.dispose();
    controllerDisposed = true;
  }
}

Future<_Fixture> _fixture({
  String? email = _adminEmail,
  TelemetryService telemetry = const NoopTelemetry(),
}) async {
  final store = _Store();
  final documents = _Documents();
  final data = buildSeed(_now);
  await store.save(data.encode());
  await storeSeedDocuments(data, documents);
  final backend = LocalBackend(
    data: data,
    store: store,
    documentStore: documents,
    clock: FixedClock(_now),
  );
  final auth = _Auth(backend, email);
  final controller = AppController(backend, auth, telemetry);
  final fixture = _Fixture(backend, store, documents, auth, controller);
  addTearDown(() async {
    if (!fixture.controllerDisposed) controller.dispose();
    await backend.dispose();
  });
  await Future<void>.delayed(Duration.zero);
  return fixture;
}

List<PickedDocument> _documents() => [
  for (final type in DocumentType.values)
    PickedDocument(
      type: type,
      fileName: '${type.name}.txt',
      mimeType: 'text/plain',
      bytes: utf8.encode('Comprovante fictício ${type.name}'),
    ),
];

Future<UserAccount> _register(_Fixture f, Object key) =>
    f.controller.registerStudent(
      name: 'Paula Teste',
      email: _newEmail,
      phone: '(75) 98888-1234',
      password: 'segredo1',
      collegeId: 'college-aurora',
      documents: _documents(),
      privacyConsent: true,
      operationKey: key,
    );

Future<Driver> _createDriver(_Fixture f, Object key) =>
    f.controller.createDriver(
      name: 'Paulo Teste',
      email: 'paulo@exemplo.com',
      phone: '(75) 98888-2222',
      license: 'CNH-123',
      password: 'inicial1',
      active: true,
      operationKey: key,
    );

Future<Object?> _outcome<T>(Future<T> future) => future.then<Object?>(
  (value) => value,
  onError: (Object error, StackTrace _) => error,
);

void main() {
  group('Credenciais e confirmação de cadastro', () {
    test('cadastro inválido não cria credencial no provedor', () async {
      final f = await _fixture(email: null);
      await expectLater(
        f.controller.registerStudent(
          name: 'Paula Teste',
          email: 'invalido',
          phone: '(75) 98888-1234',
          password: 'segredo1',
          collegeId: 'college-aurora',
          documents: _documents(),
        ),
        throwsA(isA<AppException>()),
      );
      expect(f.auth.creates, 0);
      expect(f.auth.discardedAccounts, isEmpty);
    });

    test(
      'falha de gravação preserva credencial e retoma cadastro único',
      () async {
        final f = await _fixture(email: null);
        final key = Object();
        f.store.writeError = const AppException('Gravação recusada.');
        await expectLater(_register(f, key), throwsA(isA<AppException>()));
        expect(f.auth.discardedAccounts, isEmpty);
        expect(f.controller.hasUnconfirmedChanges, isTrue);

        f.store.writeError = null;
        final student = await _register(f, key);

        expect(f.auth.creates, 1);
        expect(
          f.backend.data.users.where((user) => user.email == _newEmail),
          hasLength(1),
        );
        expect(f.controller.currentUser?.id, student.id);
        expect(f.auth.verifications, 1);
        for (final doc in f.backend.data.documents.where(
          (doc) => doc.ownerId == student.id,
        )) {
          expect(await f.documents.get(doc.id), isNotEmpty);
        }
      },
    );

    test(
      'falha de recarga após cadastro confirmado não apaga credencial',
      () async {
        final f = await _fixture(email: null);
        var failedOnce = false;
        final key = Object();
        f.store.onLoad = () {
          if (!failedOnce && f.store.savedSnapshot!.contains(_newEmail)) {
            failedOnce = true;
            throw const AppException('Conexão perdida ao atualizar.');
          }
          return f.store.savedSnapshot;
        };
        await _outcome(_register(f, key));

        expect(failedOnce, isTrue);
        expect((await f.store.persistedValue())!, contains(_newEmail));
        expect(
          f.auth.discardedAccounts,
          isEmpty,
          reason: 'o perfil já confirmado não pode perder sua credencial',
        );
        f.store.onLoad = null;
        final student = await _register(f, key);
        expect(f.auth.creates, 1);
        expect(f.auth.verifications, 1);
        expect(f.controller.currentUser?.id, student.id);
      },
    );

    test(
      'envio repetido enquanto Auth cria motorista não duplica credencial',
      () async {
        final f = await _fixture();
        final key = Object();
        final gate = Completer<void>();
        f.auth.createGate = gate;
        final first = _outcome(_createDriver(f, key));
        await Future<void>.delayed(Duration.zero);
        final savingDuringAuth = f.controller.pendingWrites;
        final second = _outcome(_createDriver(f, key));
        gate.complete();
        final results = await Future.wait([first, second]);

        expect(savingDuringAuth, isTrue);
        expect(f.auth.creates, 1);
        expect(results.whereType<Driver>(), isNotEmpty);
        expect(
          f.backend.data.users.where(
            (user) => user.email == 'paulo@exemplo.com',
          ),
          hasLength(1),
        );
        expect(f.auth.currentEmail, _adminEmail);
        expect(f.auth.discardedAccounts, isEmpty);
      },
    );

    test(
      'motorista retoma falha sem recriar Auth nem mudar sessão admin',
      () async {
        final f = await _fixture();
        final key = Object();
        f.store.writeError = const AppException('Gravação recusada.');
        await expectLater(_createDriver(f, key), throwsA(isA<AppException>()));
        expect(f.auth.discardedAccounts, isEmpty);
        f.store.writeError = null;
        await f.controller.retryPersistence();
        await _createDriver(f, key);

        expect(f.auth.creates, 1);
        expect(f.auth.currentEmail, _adminEmail);
        expect(
          f.backend.data.users.where(
            (user) => user.email == 'paulo@exemplo.com',
          ),
          hasLength(1),
        );
      },
    );

    test(
      'retry da troca de senha não tenta repetir a alteração no Auth',
      () async {
        final f = await _fixture(email: _mariaEmail);
        final key = Object();
        Future<void> change() => f.controller.changePassword(
          currentPassword: 'antiga1',
          newPassword: 'novaSenha9',
          operationKey: key,
        );
        f.store.writeError = const AppException('Gravação recusada.');
        await expectLater(change(), throwsA(isA<AppException>()));
        f.store.writeError = null;
        await change();
        expect(f.auth.passwordChanges, 1);
      },
    );
  });

  test(
    'envio repetido de cadastro durante Auth cria uma única conta',
    () async {
      final f = await _fixture(email: null);
      final key = Object();
      final gate = Completer<void>();
      f.auth.createGate = gate;
      final first = _outcome(_register(f, key));
      await Future<void>.delayed(Duration.zero);
      final savingDuringAuth = f.controller.pendingWrites;
      final second = _outcome(_register(f, key));
      gate.complete();
      final results = await Future.wait([first, second]);

      expect(savingDuringAuth, isTrue);
      expect(f.auth.creates, 1);
      expect(results.whereType<UserAccount>(), isNotEmpty);
      expect(
        f.backend.data.users.where((user) => user.email == _newEmail),
        hasLength(1),
      );
      expect(f.auth.discardedAccounts, isEmpty);
    },
  );

  group('Google e exclusão de dados', () {
    test('Google acessa perfil existente e libera senha provisória', () async {
      final f = await _fixture(email: null);
      f.backend.createDriver(
        adminId: 'user-admin',
        name: 'Paulo Google',
        phone: '(75) 98888-2222',
        license: 'CNH-456',
        email: 'google@exemplo.com',
        password: 'inicial1',
      );
      await f.backend.flush(throwOnError: true);
      f.auth.googleEmail = 'google@exemplo.com';
      await f.controller.signInWithGoogle();

      expect(f.controller.currentUser?.email, 'google@exemplo.com');
      expect(f.controller.currentUser?.mustChangePassword, isFalse);
      expect(f.auth.passwordChanges, 0);
      expect(f.auth.signOuts, 0);
    });

    test(
      'Google sem perfil encerra sessão e remove dados privados da memória',
      () async {
        final f = await _fixture(email: null);
        final privateSnapshot = f.backend.data.encode();
        f.auth.googleEmail = 'naocadastrado@exemplo.com';
        f.store.onLoad = () => f.auth.currentEmail == null
            ? AppData.empty().encode()
            : privateSnapshot;
        await expectLater(
          f.controller.signInWithGoogle(),
          throwsA(isA<AppException>()),
        );

        expect(f.controller.currentUser, isNull);
        expect(f.auth.currentEmail, isNull);
        expect(f.backend.data.users, isEmpty);
        expect(f.backend.data.documents, isEmpty);
      },
    );

    for (final retryGlobally in [false, true]) {
      test(
        'falha ao apagar arquivo impede Auth delete; recupera ${retryGlobally ? 'via retry global' : 'na própria exclusão'}',
        () async {
          final f = await _fixture(email: _mariaEmail);
          final ids = f.backend.data.documents
              .where((doc) => doc.ownerId == 'user-maria')
              .map((doc) => doc.id)
              .toList();
          f.documents.failDeletes = true;
          await expectLater(
            f.controller.deleteOwnAccount('senha-correta'),
            throwsA(isA<AppException>()),
          );
          expect(f.auth.deletedAccounts, 0);
          expect((await f.store.persistedValue())!, contains(_mariaEmail));
          expect(f.backend.hasPendingFiles, isTrue);

          f.documents.failDeletes = false;
          if (retryGlobally) await f.controller.retryPersistence();
          await f.controller.deleteOwnAccount('senha-correta');

          expect(f.auth.deletedAccounts, 1);
          expect(f.controller.currentUser, isNull);
          expect(f.backend.hasPendingFiles, isFalse);
          expect(
            (await f.store.persistedValue())!,
            isNot(contains(_mariaEmail)),
          );
          for (final id in ids) {
            expect(await f.documents.get(id), isNull);
          }
        },
      );
    }

    test(
      'exclusão Google usa reautenticação federada, sem exigir senha',
      () async {
        final f = await _fixture(email: _mariaEmail);
        f.auth.google = true;
        await f.controller.deleteOwnAccount('');
        expect(f.auth.googleReauthentications, 1);
        expect(f.auth.passwordReauthentications, 0);
        expect(f.auth.deletedAccounts, 1);
      },
    );
  });

  group('Consentimento opcional e ciclo de vida', () {
    test(
      'gravação pendente impede trocar identidade por senha ou Google',
      () async {
        final f = await _fixture();
        f.store.writeError = const AppException('Gravação recusada.');
        await expectLater(
          f.controller.mutateAndPersist(
            () => f.backend.saveCollege(
              adminId: 'user-admin',
              name: 'Faculdade Pendente',
              city: 'Ipirá',
              active: true,
            ),
            operationKey: Object(),
          ),
          throwsA(isA<AppException>()),
        );
        final pending = throwsA(
          isA<AppException>().having(
            (error) => error.code,
            'code',
            'pending-sync',
          ),
        );
        await expectLater(
          f.controller.signIn(_mariaEmail, 'estudante123'),
          pending,
        );
        expect(f.auth.currentEmail, _adminEmail);

        f.auth.googleEmail = _mariaEmail;
        await expectLater(f.controller.signInWithGoogle(), pending);
        expect(f.auth.google, isFalse);
        expect(f.auth.currentEmail, _adminEmail);
        expect(f.controller.currentUser?.email, _adminEmail);
        expect(f.controller.hasUnconfirmedChanges, isTrue);
      },
    );

    test(
      'sessão com gravação pendente só sai após recuperar a alteração',
      () async {
        final f = await _fixture();
        f.store.writeError = const AppException('Gravação recusada.');
        await expectLater(
          f.controller.mutateAndPersist(
            () => f.backend.saveCollege(
              adminId: 'user-admin',
              name: 'Faculdade Pendente',
              city: 'Ipirá',
              active: true,
            ),
            operationKey: Object(),
          ),
          throwsA(isA<AppException>()),
        );
        await expectLater(
          f.controller.signOut(),
          throwsA(
            isA<AppException>().having(
              (error) => error.code,
              'code',
              'pending-sync',
            ),
          ),
        );
        expect(f.auth.signOuts, 0);
        expect(f.controller.currentUser?.email, _adminEmail);
        f.store.writeError = null;
        await f.controller.retryPersistence();
        await f.controller.signOut();
        expect(f.auth.signOuts, 1);
        expect(f.controller.currentUser, isNull);
      },
    );

    test(
      'telemetria desligada executa operação sem inicializar SDK Firebase',
      () async {
        final service = FirebaseTelemetry();
        expect(await service.trace('sem_consentimento', () async => 42), 42);
        await service.reportFailure(
          'sem_consentimento',
          StateError('erro'),
          StackTrace.current,
        );
        expect(service.enabled, isFalse);
      },
    );

    test(
      'só ativa coleta após gravar consentimento e revoga mesmo offline',
      () async {
        final telemetry = _Telemetry();
        final f = await _fixture(email: _mariaEmail, telemetry: telemetry);
        final gate = Completer<void>();
        f.store.saveGate = gate;
        final acceptance = f.controller.setTelemetryConsent(true);
        await Future<void>.delayed(Duration.zero);
        expect(telemetry.enabled, isFalse);
        gate.complete();
        await acceptance;
        expect(telemetry.enabled, isTrue);
        expect(f.controller.currentUser?.telemetryConsentAtUtc, _now);

        telemetry.events.clear();
        f.store.writeError = const AppException('Sem conexão.');
        await expectLater(
          f.controller.setTelemetryConsent(false),
          throwsA(isA<AppException>()),
        );
        expect(telemetry.enabled, isFalse);
        f.store.writeError = null;
        await f.controller.retryPersistence();
        expect(telemetry.events, isEmpty);
        expect(f.controller.currentUser?.telemetryAllowed, isFalse);
      },
    );

    test('falha do diagnóstico opcional não impede sair da conta', () async {
      final telemetry = _Telemetry();
      final f = await _fixture(email: _mariaEmail, telemetry: telemetry);
      telemetry.failConsent = true;
      await f.controller.signOut();
      expect(f.auth.signOuts, 1);
      expect(f.controller.currentUser, isNull);
    });

    test(
      'salvamento e recarga terminam após dispose sem notificar tela morta',
      () async {
        final saving = await _fixture();
        final reading = await _fixture();
        var notifications = 0;
        saving.controller.addListener(() => notifications++);
        reading.controller.addListener(() => notifications++);
        final saveGate = Completer<void>();
        final readGate = Completer<void>();
        saving.store.saveGate = saveGate;
        reading.store.loadGate = readGate;
        final write = saving.controller.mutateAndPersist(
          () => saving.backend.saveCollege(
            adminId: 'user-admin',
            name: 'Faculdade Teste',
            city: 'Ipirá',
            active: true,
          ),
          operationKey: Object(),
        );
        final refresh = reading.controller.refreshData();
        await Future<void>.delayed(Duration.zero);
        saving.disposeController();
        reading.disposeController();
        final beforeCompletion = notifications;
        saveGate.complete();
        readGate.complete();
        await Future.wait([write, refresh]);
        expect(notifications, beforeCompletion);
      },
    );
  });
}
