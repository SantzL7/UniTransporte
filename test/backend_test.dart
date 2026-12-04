import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:unitransporte/core/csv.dart';
import 'package:unitransporte/core/format.dart';
import 'package:unitransporte/data/backend.dart';
import 'package:unitransporte/data/document_store.dart';
import 'package:unitransporte/data/models.dart';
import 'package:unitransporte/data/seed.dart';
import 'package:unitransporte/data/store.dart';

/// 07:00 em America/Bahia: as viagens de ida e volta "de hoje" do seed ainda
/// estão com a janela de confirmação aberta.
final _now = DateTime.utc(2026, 12, 1, 10);

const _admin = 'user-admin';
const _maria = 'user-maria'; // aprovada, Faculdade Aurora
const _joao = 'user-joao'; // aprovado, Serra Azul
const _lucas = 'user-lucas'; // pendente, Faculdade Aurora
const _bia = 'user-bia'; // rejeitada, Serra Azul
const _carlos = 'user-driver-carlos'; // viagens da Aurora
const _renata = 'user-driver-renata'; // viagens da Serra Azul

const _auroraIda = 'trip-aurora-ida-hoje';
const _auroraVolta = 'trip-aurora-volta-hoje';
const _serraIda = 'trip-serra-ida-hoje';

late FixedClock clock;
late LocalBackend backend;

Matcher _throwsCode(String code) =>
    throwsA(isA<AppException>().having((error) => error.code, 'code', code));

List<PickedDocument> _documents() => [
  for (final type in DocumentType.values)
    PickedDocument(
      type: type,
      fileName: '${type.name}.txt',
      mimeType: 'text/plain',
      bytes: utf8.encode('Documento fictício ${type.name}'),
    ),
];

UserAccount _user(String id) =>
    backend.adminCatalog(_admin).users.firstWhere((user) => user.id == id);

Trip _trip(String id) => backend.data.trips.firstWhere((trip) => trip.id == id);

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  setUp(() {
    clock = FixedClock(_now);
    backend = LocalBackend(
      data: buildSeed(_now),
      store: MemoryStore(),
      clock: clock,
    );
  });

  group('Cadastro e aprovação', () {
    test('cadastro público cria estudante pendente sem acesso às viagens', () {
      final student = backend.registerStudent(
        name: 'Paula Teste',
        email: 'Paula@Exemplo.com',
        phone: '(75) 98888-1234',
        password: 'segredo1',
        collegeId: 'college-aurora',
        documents: _documents(),
      );

      expect(student.role, UserRole.student);
      expect(student.status, AccountStatus.pending);
      expect(student.email, 'paula@exemplo.com');
      expect(
        () => backend.eligibleTrips(student.id),
        _throwsCode('account-pending'),
      );
      expect(
        () => backend.confirmTrip(studentId: student.id, tripId: _auroraIda),
        _throwsCode('account-pending'),
      );
    });

    test('exige todos os documentos e e-mail único', () {
      expect(
        () => backend.registerStudent(
          name: 'Sem Docs',
          email: 'semdocs@exemplo.com',
          phone: '(75) 98888-0000',
          password: 'segredo1',
          collegeId: 'college-aurora',
          documents: _documents().take(1).toList(),
        ),
        _throwsCode('missing-document'),
      );
      expect(
        () => backend.registerStudent(
          name: 'Duplicada',
          email: 'maria@unitransporte.demo',
          phone: '(75) 98888-0000',
          password: 'segredo1',
          collegeId: 'college-aurora',
          documents: _documents(),
        ),
        _throwsCode('email-in-use'),
      );
    });

    test('usuário comum não aprova cadastro nem lê documentos alheios', () {
      expect(
        () => backend.reviewStudent(
          adminId: _maria,
          studentId: _lucas,
          approve: true,
        ),
        _throwsCode('forbidden'),
      );
      expect(
        () => backend.reviewStudent(
          adminId: _carlos,
          studentId: _lucas,
          approve: true,
        ),
        _throwsCode('forbidden'),
      );
      expect(
        () => backend.documentsFor(requesterId: _maria, studentId: _lucas),
        _throwsCode('forbidden'),
      );
      expect(
        () => backend.documentsFor(requesterId: _carlos, studentId: _lucas),
        _throwsCode('forbidden'),
      );
      expect(
        backend.documentsFor(requesterId: _lucas, studentId: _lucas),
        hasLength(DocumentType.values.length),
      );
      expect(
        backend.documentsFor(requesterId: _admin, studentId: _lucas),
        hasLength(DocumentType.values.length),
      );
    });

    test('aprovação registra autor, horário e auditoria', () {
      final auditBefore = backend.data.audit.length;
      final approved = backend.reviewStudent(
        adminId: _admin,
        studentId: _lucas,
        approve: true,
      );

      expect(approved.status, AccountStatus.approved);
      expect(approved.reviewedBy, _admin);
      expect(approved.reviewedAtUtc, _now);
      expect(backend.data.audit.length, auditBefore + 1);
      final entry = backend.data.audit.last;
      expect(entry.actorId, _admin);
      expect(entry.entityId, _lucas);
      expect(entry.action, 'Aprovar cadastro');
      expect(entry.atUtc, _now);
      expect(backend.eligibleTrips(_lucas), isNotEmpty);
    });

    test('rejeição exige motivo visível ao titular e permite reenvio', () {
      expect(
        () => backend.reviewStudent(
          adminId: _admin,
          studentId: _lucas,
          approve: false,
          reason: '',
        ),
        _throwsCode('validation'),
      );
      backend.reviewStudent(
        adminId: _admin,
        studentId: _lucas,
        approve: false,
        reason: 'Comprovante de residência vencido.',
      );
      final rejected = _user(_lucas);
      expect(rejected.status, AccountStatus.rejected);
      expect(rejected.rejectionReason, 'Comprovante de residência vencido.');
      expect(backend.data.audit.last.action, 'Rejeitar cadastro');

      backend.updateStudentRegistration(
        studentId: _lucas,
        name: 'Lucas Ferreira',
        phone: '(75) 99999-0006',
        collegeId: 'college-aurora',
        documents: _documents().take(1).toList(),
      );
      final resent = _user(_lucas);
      expect(resent.status, AccountStatus.pending);
      expect(resent.rejectionReason, isNull);
    });

    test('conta rejeitada entra, mas não confirma viagens', () {
      expect(
        backend.authenticate('bia@unitransporte.demo', 'estudante123').id,
        _bia,
      );
      expect(() => backend.eligibleTrips(_bia), _throwsCode('account-pending'));
    });

    test('login inválido usa mensagem genérica', () {
      expect(
        () => backend.authenticate('maria@unitransporte.demo', 'errada'),
        _throwsCode('auth'),
      );
      expect(
        () => backend.authenticate('ninguem@exemplo.com', 'x'),
        _throwsCode('auth'),
      );
    });
  });

  group('Elegibilidade e confirmação por trecho', () {
    test('cada estudante vê apenas viagens da sua faculdade', () {
      final mariaTrips = backend.eligibleTrips(_maria);
      final joaoTrips = backend.eligibleTrips(_joao);

      expect(mariaTrips, isNotEmpty);
      expect(joaoTrips, isNotEmpty);
      expect(mariaTrips.every((t) => t.collegeId == 'college-aurora'), isTrue);
      expect(joaoTrips.every((t) => t.collegeId == 'college-serra'), isTrue);
      expect(
        () => backend.confirmTrip(studentId: _maria, tripId: _serraIda),
        _throwsCode('forbidden'),
      );
    });

    test(
      'cancelar a ida mantém a volta confirmada; reconfirmar é possível',
      () {
        backend.reviewStudent(
          adminId: _admin,
          studentId: _lucas,
          approve: true,
        );
        backend.confirmTrip(studentId: _lucas, tripId: _auroraIda);
        backend.confirmTrip(studentId: _lucas, tripId: _auroraVolta);

        backend.cancelConfirmation(studentId: _lucas, tripId: _auroraIda);

        expect(
          backend
              .studentTripStatus(
                requesterId: _admin,
                tripId: _auroraIda,
                studentId: _lucas,
              )
              .confirmation!
              .status,
          ConfirmationStatus.cancelled,
        );
        expect(
          backend
              .studentTripStatus(
                requesterId: _admin,
                tripId: _auroraVolta,
                studentId: _lucas,
              )
              .confirmation!
              .status,
          ConfirmationStatus.confirmed,
        );

        backend.confirmTrip(studentId: _lucas, tripId: _auroraIda);
        expect(
          backend
              .studentTripStatus(
                requesterId: _admin,
                tripId: _auroraIda,
                studentId: _lucas,
              )
              .confirmation!
              .status,
          ConfirmationStatus.confirmed,
        );
      },
    );

    test('ações repetidas não duplicam registros', () {
      backend.reviewStudent(adminId: _admin, studentId: _lucas, approve: true);
      final first = backend.confirmTrip(studentId: _lucas, tripId: _auroraIda);
      final second = backend.confirmTrip(studentId: _lucas, tripId: _auroraIda);
      final third = backend.confirmTrip(studentId: _lucas, tripId: _auroraIda);
      backend.cancelConfirmation(studentId: _lucas, tripId: _auroraIda);
      backend.cancelConfirmation(studentId: _lucas, tripId: _auroraIda);
      backend.confirmTrip(studentId: _lucas, tripId: _auroraIda);

      expect(second.id, first.id);
      expect(third.id, first.id);
      final records = backend.data.confirmations.where(
        (c) => c.tripId == _auroraIda && c.studentId == _lucas,
      );
      expect(records, hasLength(1));
      expect(records.single.id, first.id);
    });

    test('confirmações concorrentes resultam em um único registro', () async {
      backend.reviewStudent(adminId: _admin, studentId: _lucas, approve: true);
      await Future.wait([
        for (var i = 0; i < 20; i++)
          Future(
            () => backend.confirmTrip(studentId: _lucas, tripId: _auroraVolta),
          ),
      ]);
      expect(
        backend.data.confirmations.where(
          (c) => c.tripId == _auroraVolta && c.studentId == _lucas,
        ),
        hasLength(1),
      );
    });

    test('no instante do limite e depois dele o backend bloqueia', () {
      final deadline = _trip(_auroraIda).boardingDeadlineUtc;

      clock.instant = deadline.subtract(const Duration(seconds: 1));
      backend.cancelConfirmation(studentId: _maria, tripId: _auroraIda);

      clock.instant = deadline;
      expect(
        () => backend.confirmTrip(studentId: _maria, tripId: _auroraIda),
        _throwsCode('deadline'),
      );
      expect(
        () => backend
            .cancelConfirmation(studentId: _maria, tripId: _auroraVolta)
            .toString(),
        returnsNormally,
        reason: 'A volta tem limite próprio e continua aberta.',
      );

      clock.instant = deadline.add(const Duration(minutes: 5));
      expect(
        () => backend.confirmTrip(studentId: _maria, tripId: _auroraIda),
        _throwsCode('deadline'),
      );
      expect(
        () => backend.cancelConfirmation(studentId: _maria, tripId: _auroraIda),
        _throwsCode('deadline'),
      );
    });
  });

  group('Motorista e chamada', () {
    test('motorista acessa apenas as viagens atribuídas', () {
      final trips = backend.driverTrips(_carlos);
      expect(trips, isNotEmpty);
      expect(trips.every((t) => t.driverId == 'driver-carlos'), isTrue);
      expect(
        () => backend.boardingList(driverUserId: _carlos, tripId: _serraIda),
        _throwsCode('forbidden'),
      );
      expect(
        () => backend.openRollCall(driverUserId: _carlos, tripId: _serraIda),
        _throwsCode('forbidden'),
      );
      expect(
        () => backend.boardingList(driverUserId: _maria, tripId: _auroraIda),
        _throwsCode('forbidden'),
      );
    });

    test(
      'chamada da volta: confirmado sem conferência → presente no histórico',
      () {
        final before = backend.boardingList(
          driverUserId: _carlos,
          tripId: _auroraVolta,
        );
        final mariaEntry = before.singleWhere((e) => e.studentId == _maria);
        expect(mariaEntry.attendanceStatus, AttendanceStatus.notChecked);

        expect(
          () => backend.markAttendance(
            driverUserId: _carlos,
            tripId: _auroraVolta,
            studentId: _maria,
            status: AttendanceStatus.present,
          ),
          _throwsCode('roll-call-closed'),
          reason: 'Presença só pode ser marcada com a chamada aberta.',
        );

        backend.openRollCall(driverUserId: _carlos, tripId: _auroraVolta);
        expect(
          () => backend.closeRollCall(
            driverUserId: _carlos,
            tripId: _auroraVolta,
          ),
          _throwsCode('pending-attendance'),
        );
        backend.markAttendance(
          driverUserId: _carlos,
          tripId: _auroraVolta,
          studentId: _maria,
          status: AttendanceStatus.present,
        );
        backend.closeRollCall(driverUserId: _carlos, tripId: _auroraVolta);

        final attendance = backend
            .studentTripStatus(
              requesterId: _admin,
              tripId: _auroraVolta,
              studentId: _maria,
            )
            .attendance!;
        expect(attendance.status, AttendanceStatus.present);
        expect(attendance.updatedBy, _carlos);
        expect(attendance.updatedAtUtc, _now);
        expect(
          backend
              .tripInfo(requesterId: _admin, tripId: _auroraVolta)
              .rollCall!
              .status,
          RollCallStatus.closed,
        );

        final history = backend
            .studentHistory(requesterId: _maria, studentId: _maria)
            .singleWhere((h) => h.trip.id == _auroraVolta);
        expect(history.attendance!.status, AttendanceStatus.present);

        expect(
          () => backend.markAttendance(
            driverUserId: _carlos,
            tripId: _auroraVolta,
            studentId: _maria,
            status: AttendanceStatus.absent,
          ),
          _throwsCode('roll-call-closed'),
          reason: 'Após encerrar, só a administração corrige.',
        );
      },
    );

    test('falta na ida preserva a confirmação da volta', () {
      backend.openRollCall(driverUserId: _carlos, tripId: _auroraIda);
      backend.markAttendance(
        driverUserId: _carlos,
        tripId: _auroraIda,
        studentId: _maria,
        status: AttendanceStatus.absent,
      );
      expect(
        backend
            .studentTripStatus(
              requesterId: _admin,
              tripId: _auroraVolta,
              studentId: _maria,
            )
            .confirmation!
            .status,
        ConfirmationStatus.confirmed,
      );
      expect(
        backend
            .boardingList(driverUserId: _carlos, tripId: _auroraVolta)
            .map((e) => e.studentId),
        contains(_maria),
      );
    });

    test(
      'correção posterior só pelo administrador, com motivo e auditoria',
      () {
        backend.openRollCall(driverUserId: _carlos, tripId: _auroraVolta);
        backend.markAttendance(
          driverUserId: _carlos,
          tripId: _auroraVolta,
          studentId: _maria,
          status: AttendanceStatus.absent,
        );
        backend.closeRollCall(driverUserId: _carlos, tripId: _auroraVolta);

        expect(
          () => backend.adminCorrectAttendance(
            adminId: _carlos,
            tripId: _auroraVolta,
            studentId: _maria,
            status: AttendanceStatus.present,
            reason: 'Embarcou atrasada',
          ),
          _throwsCode('forbidden'),
        );
        expect(
          () => backend.adminCorrectAttendance(
            adminId: _admin,
            tripId: _auroraVolta,
            studentId: _maria,
            status: AttendanceStatus.present,
            reason: '',
          ),
          _throwsCode('validation'),
        );
        backend.adminCorrectAttendance(
          adminId: _admin,
          tripId: _auroraVolta,
          studentId: _maria,
          status: AttendanceStatus.present,
          reason: 'Embarcou atrasada',
        );
        expect(
          backend
              .studentTripStatus(
                requesterId: _admin,
                tripId: _auroraVolta,
                studentId: _maria,
              )
              .attendance!
              .status,
          AttendanceStatus.present,
        );
        expect(backend.data.audit.last.action, 'Corrigir presença');
      },
    );

    test('viagem cancelada preserva histórico e bloqueia o fluxo normal', () {
      backend.cancelTrip(
        adminId: _admin,
        tripId: _auroraVolta,
        reason: 'Ônibus em manutenção',
      );
      expect(backend.data.audit.last.action, 'Cancelar viagem');

      expect(
        backend
            .studentTripStatus(
              requesterId: _admin,
              tripId: _auroraVolta,
              studentId: _maria,
            )
            .confirmation!
            .status,
        ConfirmationStatus.confirmed,
      );
      expect(
        backend
            .studentHistory(requesterId: _maria, studentId: _maria)
            .map((h) => h.trip.id),
        contains(_auroraVolta),
      );
      expect(
        backend.eligibleTrips(_maria).map((t) => t.id),
        isNot(contains(_auroraVolta)),
      );
      expect(
        () => backend.confirmTrip(studentId: _maria, tripId: _auroraVolta),
        _throwsCode('trip-cancelled'),
      );
      expect(
        () =>
            backend.cancelConfirmation(studentId: _maria, tripId: _auroraVolta),
        _throwsCode('trip-cancelled'),
      );
      expect(
        () => backend.openRollCall(driverUserId: _carlos, tripId: _auroraVolta),
        _throwsCode('trip-cancelled'),
      );
    });

    test('contato do motorista segue a finalidade operacional', () {
      expect(
        backend.tripDriverContact(requesterId: _maria, tripId: _auroraIda).id,
        'driver-carlos',
      );
      expect(
        backend.tripDriverContact(requesterId: _admin, tripId: _auroraIda).id,
        'driver-carlos',
      );
      expect(
        () => backend.tripDriverContact(requesterId: _joao, tripId: _auroraIda),
        _throwsCode('forbidden'),
      );
      expect(
        () =>
            backend.tripDriverContact(requesterId: _lucas, tripId: _auroraIda),
        _throwsCode('forbidden'),
      );
      expect(
        () =>
            backend.tripDriverContact(requesterId: _renata, tripId: _auroraIda),
        _throwsCode('forbidden'),
      );
    });
  });

  group('Fuso America/Bahia', () {
    test(
      'horário local da Bahia vira instante UTC sem depender do aparelho',
      () {
        expect(
          serviceDateTimeToUtc('2026-12-01', '11:35'),
          DateTime.utc(2026, 12, 1, 14, 35),
        );
        expect(
          formatDateTime(DateTime.utc(2026, 12, 1, 14, 35)),
          '01/12/2026 11:35',
        );
      },
    );

    test('limite do seed fica antes da partida, inclusive à meia-noite', () {
      final instants = [
        _now,
        // 23:50, 23:58 e 00:03 em America/Bahia.
        DateTime.utc(2026, 12, 2, 2, 50),
        DateTime.utc(2026, 12, 2, 2, 58),
        DateTime.utc(2026, 12, 2, 3, 3),
      ];
      for (final trip in [
        for (final instant in instants) ...buildSeed(instant).trips,
      ]) {
        final departure = serviceDateTimeToUtc(
          trip.serviceDate,
          trip.departureTime,
        );
        expect(
          trip.boardingDeadlineUtc.isBefore(departure),
          isTrue,
          reason: '${trip.id}: limite deve preceder a saída',
        );
      }
    });
  });

  group('Bloco 1: permissões e estados', () {
    test('histórico só para o titular e a administração', () {
      expect(
        () => backend.studentHistory(requesterId: _joao, studentId: _maria),
        _throwsCode('forbidden'),
      );
      expect(
        () => backend.studentHistory(requesterId: _carlos, studentId: _maria),
        _throwsCode('forbidden'),
      );
      expect(
        backend.studentHistory(requesterId: _admin, studentId: _maria),
        isNotEmpty,
      );
    });

    test('tripInfo segue o vínculo com a viagem', () {
      final info = backend.tripInfo(requesterId: _maria, tripId: _auroraIda);
      expect(info.route!.collegeId, 'college-aurora');
      expect(info.driver!.id, 'driver-carlos');
      expect(
        backend.tripInfo(requesterId: _carlos, tripId: _auroraIda).trip.id,
        _auroraIda,
      );
      for (final outsider in [_joao, _lucas, _bia, _renata]) {
        expect(
          () => backend.tripInfo(requesterId: outsider, tripId: _auroraIda),
          _throwsCode('forbidden'),
          reason: outsider,
        );
      }
    });

    test('catálogo administrativo exige administrador', () {
      expect(backend.adminCatalog(_admin).users, isNotEmpty);
      for (final user in [_maria, _carlos, _lucas]) {
        expect(() => backend.adminCatalog(user), _throwsCode('forbidden'));
      }
      expect(
        backend.publicColleges().every((college) => college.active),
        isTrue,
      );
    });

    test('situação na viagem: titular, motorista da viagem e admin', () {
      for (final allowed in [_maria, _carlos, _admin]) {
        expect(
          backend
              .studentTripStatus(
                requesterId: allowed,
                tripId: _auroraVolta,
                studentId: _maria,
              )
              .isConfirmed,
          isTrue,
          reason: allowed,
        );
      }
      for (final outsider in [_joao, _lucas, _renata]) {
        expect(
          () => backend.studentTripStatus(
            requesterId: outsider,
            tripId: _auroraVolta,
            studentId: _maria,
          ),
          _throwsCode('forbidden'),
          reason: outsider,
        );
      }
    });

    test('avisos expõem apenas os nomes dos autores', () {
      final maria = _user(_maria);
      final names = backend.noticeAuthorNames(maria);
      final authors = backend.noticesFor(maria).map((n) => n.authorId).toSet();
      expect(names.keys.toSet(), authors);
      expect(names.containsKey(_joao), isFalse);
    });

    test('encerrar a chamada conclui a viagem e bloqueia alterações', () {
      backend.openRollCall(driverUserId: _carlos, tripId: _auroraVolta);
      backend.markAttendance(
        driverUserId: _carlos,
        tripId: _auroraVolta,
        studentId: _maria,
        status: AttendanceStatus.present,
      );
      backend.closeRollCall(driverUserId: _carlos, tripId: _auroraVolta);

      expect(_trip(_auroraVolta).status, TripStatus.completed);
      expect(
        () =>
            backend.cancelConfirmation(studentId: _maria, tripId: _auroraVolta),
        _throwsCode('trip-completed'),
      );
      expect(
        () => backend.openRollCall(driverUserId: _carlos, tripId: _auroraVolta),
        _throwsCode('roll-call-closed'),
      );
      expect(
        backend.eligibleTrips(_maria).map((t) => t.id),
        isNot(contains(_auroraVolta)),
      );
      expect(
        backend
            .studentHistory(requesterId: _maria, studentId: _maria)
            .singleWhere((h) => h.trip.id == _auroraVolta)
            .attendance!
            .status,
        AttendanceStatus.present,
      );
    });
  });

  group('Documentos privados', () {
    test('conteúdo fica no DocumentStore; só titular e admin leem', () async {
      final student = backend.registerStudent(
        name: 'Paula Teste',
        email: 'paula@exemplo.com',
        phone: '(75) 98888-1234',
        password: 'segredo1',
        collegeId: 'college-aurora',
        documents: _documents(),
      );
      final doc = backend
          .documentsFor(requesterId: student.id, studentId: student.id)
          .first;
      expect(backend.data.encode(), isNot(contains('Documento fictício')));
      // Upload só é concluído depois que os metadados autorizam o arquivo.
      await backend.flush(throwOnError: true);
      final bytes = await backend.documentContent(
        requesterId: _admin,
        documentId: doc.id,
      );
      expect(utf8.decode(bytes), startsWith('Documento fictício'));
      expect(
        () => backend.documentContent(requesterId: _maria, documentId: doc.id),
        _throwsCode('forbidden'),
      );
    });

    test('reenvio inválido não altera os documentos existentes', () {
      final before = backend
          .documentsFor(requesterId: _bia, studentId: _bia)
          .map((d) => d.id)
          .toList();
      expect(
        () => backend.updateStudentRegistration(
          studentId: _bia,
          name: 'Beatriz Lima',
          phone: '(75) 99999-0007',
          collegeId: 'college-serra',
          documents: const [
            PickedDocument(
              type: DocumentType.enrollment,
              fileName: 'vazio.pdf',
              mimeType: 'application/pdf',
              bytes: [],
            ),
          ],
        ),
        _throwsCode('validation'),
      );
      expect(
        backend
            .documentsFor(requesterId: _bia, studentId: _bia)
            .map((d) => d.id),
        before,
      );
      expect(_user(_bia).status, AccountStatus.rejected);
    });
  });

  group('Migração do formato 1', () {
    test('corrige prazos e move documentos para o store', () async {
      final current = buildSeed(_now);
      final json = jsonDecode(current.encode()) as Map<String, Object?>;
      json['version'] = 1;
      final expected = <String, DateTime>{};
      for (final raw in json['trips']! as List<Object?>) {
        final trip = raw! as Map<String, Object?>;
        final correct = DateTime.parse(trip['boardingDeadlineUtc']! as String);
        expected[trip['id']! as String] = correct;
        // Como a versão 1 gravava: relógio da Bahia no fuso do aparelho + 3h.
        final wall = toBahia(correct);
        final legacy = DateTime(
          wall.year,
          wall.month,
          wall.day,
          wall.hour,
          wall.minute,
        ).add(const Duration(hours: 3));
        trip['boardingDeadlineUtc'] = legacy.toUtc().toIso8601String();
      }
      for (final raw in json['documents']! as List<Object?>) {
        final doc = raw! as Map<String, Object?>;
        doc['contentBase64'] = base64Encode(utf8.encode('legado ${doc['id']}'));
      }

      final store = MemoryStore();
      await store.save(jsonEncode(json));
      final documents = MemoryDocumentStore();
      final migrated = await loadOrSeed(store, clock, documents: documents);

      for (final trip in migrated.trips) {
        expect(trip.boardingDeadlineUtc, expected[trip.id], reason: trip.id);
      }
      final first = migrated.documents.first;
      expect(
        utf8.decode((await documents.get(first.id))!),
        'legado ${first.id}',
      );
      final saved = jsonDecode((await store.load())!) as Map<String, Object?>;
      expect(saved['version'], AppData.schemaVersion);
      expect(jsonEncode(saved), isNot(contains('contentBase64')));
    });
  });

  group('Persistência local', () {
    test('dados sobrevivem a codificação e recarga', () async {
      final store = MemoryStore();
      final seeded = await loadOrSeed(store, clock);
      final local = LocalBackend(data: seeded, store: store, clock: clock);
      local.confirmTrip(studentId: _joao, tripId: 'trip-serra-volta-hoje');
      await store.save(local.data.encode());

      final reloaded = await loadOrSeed(store, clock);
      expect(
        reloaded.confirmations.where(
          (c) => c.tripId == 'trip-serra-volta-hoje' && c.studentId == _joao,
        ),
        hasLength(1),
      );
      expect(reloaded.users.length, seeded.users.length);
    });
  });

  group('Sincronização e demonstração', () {
    test('alteração de outro aparelho chega em tempo real', () async {
      final remote = _RemoteStore();
      final synced = LocalBackend(
        data: buildSeed(_now),
        store: remote,
        clock: clock,
      );
      final notified = synced.changes.first;

      // Outro aparelho: Maria confirma a volta.
      final other = LocalBackend(
        data: buildSeed(_now),
        store: MemoryStore(),
        clock: clock,
      );
      other.confirmTrip(studentId: _maria, tripId: _auroraVolta);
      remote.emit(other.data.encode());

      await notified;
      expect(
        synced
            .studentTripStatus(
              requesterId: _admin,
              tripId: _auroraVolta,
              studentId: _maria,
            )
            .isConfirmed,
        isTrue,
      );
      await synced.dispose();
    });

    test('exclusão da própria conta não segue se o servidor recusar', () async {
      final failing = LocalBackend(
        data: buildSeed(_now),
        store: _FailingStore(),
        clock: clock,
      );
      failing.persistErrors.listen((_) {});
      failing.deleteOwnAccount(_maria);
      // O app só remove a conta de acesso depois desta espera; com a
      // gravação recusada, ela falha e a conta continua.
      await expectLater(
        failing.flush(throwOnError: true),
        throwsA(isA<AppException>()),
      );
    });

    test('falha ao gravar é avisada, não engolida', () async {
      final failing = LocalBackend(
        data: buildSeed(_now),
        store: _FailingStore(),
        clock: clock,
      );
      final error = failing.persistErrors.first;
      failing.confirmTrip(studentId: _joao, tripId: 'trip-serra-volta-hoje');
      expect(await error, isA<StateError>());
    });

    test('cadastro com dryRun valida sem gravar', () {
      final before = backend.data.users.length;
      backend.registerStudent(
        name: 'Teste Silva',
        email: 'teste@exemplo.com',
        phone: '(75) 98888-0000',
        password: 'segredo1',
        collegeId: 'college-aurora',
        documents: _documents(),
        dryRun: true,
      );
      expect(backend.data.users.length, before);
      expect(
        () => backend.registerStudent(
          name: 'Teste Silva',
          email: 'maria@unitransporte.demo',
          phone: '(75) 98888-0000',
          password: 'segredo1',
          collegeId: 'college-aurora',
          documents: _documents(),
          dryRun: true,
        ),
        _throwsCode('email-in-use'),
      );
    });

    test('perfil localizado pelo e-mail autenticado no provedor', () {
      expect(backend.accountForEmail(' MARIA@unitransporte.demo ').id, _maria);
      expect(
        () => backend.accountForEmail('ninguem@exemplo.com'),
        _throwsCode('not-found'),
      );
    });

    test('restaurar demonstração recria o seed e exige admin', () async {
      final seedCount = backend.data.confirmations.length;
      backend.confirmTrip(studentId: _joao, tripId: 'trip-serra-volta-hoje');
      expect(backend.data.confirmations.length, seedCount + 1);
      await expectLater(
        backend.resetDemo(_maria),
        throwsA(isA<AppException>()),
      );
      await backend.resetDemo(_admin);
      expect(backend.data.confirmations.length, seedCount);
    });

    test('carregar dados atuais não regrava o banco', () async {
      final store = _CountingStore();
      await loadOrSeed(store, clock);
      final saves = store.saves;
      await loadOrSeed(store, clock);
      expect(store.saves, saves);
    });

    test('horário dos pontos acompanha a partida da viagem', () {
      expect(
        stopTimeForTrip(
          stopTime: '06:10',
          firstStopTime: '05:40',
          departureTime: '16:00',
        ),
        '16:30',
      );
      expect(
        stopTimeForTrip(
          stopTime: '00:20',
          firstStopTime: '23:50',
          departureTime: '23:50',
        ),
        '00:20',
      );
      expect(
        stopTimeForTrip(
          stopTime: null,
          firstStopTime: '05:40',
          departureTime: '16:00',
        ),
        isNull,
      );
    });
  });

  group('Operação: agenda de viagens', () {
    setUp(
      () => backend.data.buses.add(
        Bus(id: 'bus-3', plate: 'TST-3C33', model: 'Reserva', capacity: 40),
      ),
    );

    Trip save({
      String? id,
      String date = '2026-12-01',
      String departure = '09:30',
      String deadline = '08:45',
      String bus = 'bus-3',
      String driver = 'driver-carlos',
      String route = 'route-aurora',
      int seats = 20,
    }) => backend.saveTrip(
      adminId: _admin,
      id: id,
      serviceDate: date,
      direction: TripDirection.outbound,
      routeId: route,
      departureTime: departure,
      deadlineTime: deadline,
      busId: bus,
      driverId: driver,
      seatLimit: seats,
    );

    test('motorista em duas viagens no mesmo horário é bloqueado', () {
      // Carlos já sai às 09:00 com a ida da Aurora.
      expect(() => save(), _throwsCode('conflict'));
    });

    test('ônibus em duas viagens no mesmo horário é bloqueado', () {
      // bus-1 já está na ida da Aurora às 09:00.
      expect(
        () => save(
          bus: 'bus-1',
          driver: 'driver-renata',
          departure: '10:00',
          deadline: '09:30',
        ),
        _throwsCode('conflict'),
      );
    });

    test('saídas com 90 minutos ou mais de intervalo não conflitam', () {
      final trip = save(departure: '10:30', deadline: '09:45');
      expect(trip.serviceDate, '2026-12-01');
    });

    test('data passada e prazo vencido são recusados', () {
      expect(
        () => save(date: '2026-11-30', departure: '18:00', deadline: '17:00'),
        _throwsCode('validation'),
      );
      // 07:00 na Bahia: prazo às 06:50 já passou.
      expect(
        () => save(departure: '07:20', deadline: '06:50'),
        _throwsCode('validation'),
      );
    });

    test('limite não fica abaixo do número de confirmados', () {
      backend.reviewStudent(adminId: _admin, studentId: _lucas, approve: true);
      backend.confirmTrip(studentId: _maria, tripId: _auroraVolta);
      backend.confirmTrip(studentId: _lucas, tripId: _auroraVolta);
      final trip = _trip(_auroraVolta);
      expect(
        () => save(
          id: trip.id,
          date: trip.serviceDate,
          departure: trip.departureTime,
          deadline: '14:15',
          bus: trip.busId,
          route: trip.routeId,
          seats: 1,
        ),
        _throwsCode('validation'),
      );
    });

    test('mudar horário com confirmados publica aviso para a faculdade', () {
      backend.confirmTrip(studentId: _maria, tripId: _auroraVolta);
      final trip = _trip(_auroraVolta);
      final before = backend.noticesFor(_user(_maria)).length;
      save(
        id: trip.id,
        date: trip.serviceDate,
        departure: '15:30',
        deadline: '14:15',
        bus: trip.busId,
        route: trip.routeId,
        seats: trip.seatLimit,
      );
      final notices = backend.noticesFor(_user(_maria));
      expect(notices.length, before + 1);
      expect(notices.map((n) => n.body).join(), contains('15:30'));
      // Estudante de outra faculdade não recebe.
      expect(
        backend.noticesFor(_user(_joao)).map((n) => n.body).join(),
        isNot(contains('15:30')),
      );
    });

    test('cancelar viagem com confirmados avisa os estudantes', () {
      backend.confirmTrip(studentId: _maria, tripId: _auroraVolta);
      backend.cancelTrip(
        adminId: _admin,
        tripId: _auroraVolta,
        reason: 'Ônibus em manutenção',
      );
      expect(
        backend.noticesFor(_user(_maria)).map((n) => n.body).join(),
        contains('Ônibus em manutenção'),
      );
    });

    test('repetir viagem cria as datas e pula conflitos e duplicadas', () {
      // Ida da Aurora (09:00) repetida de 01/12 (terça) a 14/12, dias úteis.
      final result = backend.repeatTrip(
        adminId: _admin,
        tripId: _auroraIda,
        fromDate: '2026-12-01',
        toDate: '2026-12-14',
        weekdays: {1, 2, 3, 4, 5},
      );
      final dates = result.created.map((trip) => trip.serviceDate).toList();
      // 01/12 é a própria viagem; 02/12 já tem a ida de "amanhã" no seed.
      expect(dates, isNot(contains('2026-12-01')));
      expect(dates, isNot(contains('2026-12-02')));
      expect(dates, contains('2026-12-03'));
      expect(dates, isNot(contains('2026-12-05'))); // sábado
      expect(dates, contains('2026-12-14')); // segunda
      expect(result.skipped.join(), contains('já existe'));
      final copy = result.created.first;
      final source = _trip(_auroraIda);
      expect(copy.departureTime, source.departureTime);
      expect(copy.driverId, source.driverId);
      expect(
        serviceDateTimeToUtc(
          copy.serviceDate,
          copy.departureTime,
        ).difference(copy.boardingDeadlineUtc),
        serviceDateTimeToUtc(
          source.serviceDate,
          source.departureTime,
        ).difference(source.boardingDeadlineUtc),
      );
      // Repetir de novo não duplica.
      final again = backend.repeatTrip(
        adminId: _admin,
        tripId: _auroraIda,
        fromDate: '2026-12-01',
        toDate: '2026-12-14',
        weekdays: {1, 2, 3, 4, 5},
      );
      expect(again.created, isEmpty);
      expect(
        () => backend.repeatTrip(
          adminId: _maria,
          tripId: _auroraIda,
          fromDate: '2026-12-01',
          toDate: '2026-12-14',
          weekdays: {1},
        ),
        _throwsCode('forbidden'),
      );
    });
  });

  group('Operação: chamada', () {
    test('chamada só abre no dia da viagem', () {
      expect(
        () => backend.openRollCall(
          driverUserId: _carlos,
          tripId: 'trip-aurora-volta-amanha',
        ),
        _throwsCode('roll-call-window'),
      );
      backend.openRollCall(driverUserId: _carlos, tripId: _auroraVolta);
    });

    test('com a chamada aberta o estudante não altera a confirmação', () {
      backend.confirmTrip(studentId: _maria, tripId: _auroraVolta);
      backend.openRollCall(driverUserId: _carlos, tripId: _auroraVolta);
      expect(
        () =>
            backend.cancelConfirmation(studentId: _maria, tripId: _auroraVolta),
        _throwsCode('roll-call-open'),
      );
    });

    test(
      'passageiro sem confirmação entra presente e aparece no histórico',
      () {
        backend.reviewStudent(
          adminId: _admin,
          studentId: _lucas,
          approve: true,
        );
        backend.openRollCall(driverUserId: _carlos, tripId: _auroraVolta);
        final candidates = backend.walkInCandidates(
          driverUserId: _carlos,
          tripId: _auroraVolta,
        );
        expect(candidates.map((c) => c.id), contains(_lucas));
        // Só estudantes da faculdade da viagem.
        expect(candidates.map((c) => c.id), isNot(contains(_joao)));

        backend.addWalkIn(
          driverUserId: _carlos,
          tripId: _auroraVolta,
          studentId: _lucas,
        );
        final entry = backend
            .boardingList(driverUserId: _carlos, tripId: _auroraVolta)
            .singleWhere((item) => item.studentId == _lucas);
        expect(entry.walkIn, isTrue);
        expect(entry.attendanceStatus, AttendanceStatus.present);

        final history = backend.studentHistory(
          requesterId: _lucas,
          studentId: _lucas,
        );
        expect(history.single.confirmation.walkIn, isTrue);
        expect(history.single.attendance?.status, AttendanceStatus.present);
      },
    );

    test(
      'inclusão sem confirmação exige faculdade certa e pode ser desfeita',
      () {
        backend.reviewStudent(
          adminId: _admin,
          studentId: _lucas,
          approve: true,
        );
        expect(
          () => backend.addWalkIn(
            driverUserId: _carlos,
            tripId: _auroraVolta,
            studentId: _lucas,
          ),
          _throwsCode('roll-call-closed'),
        );
        backend.openRollCall(driverUserId: _carlos, tripId: _auroraVolta);
        expect(
          () => backend.addWalkIn(
            driverUserId: _carlos,
            tripId: _auroraVolta,
            studentId: _joao,
          ),
          _throwsCode('forbidden'),
        );
        expect(
          () => backend.removeWalkIn(
            driverUserId: _carlos,
            tripId: _auroraVolta,
            studentId: _maria,
          ),
          _throwsCode('invalid-state'),
        );
        backend.addWalkIn(
          driverUserId: _carlos,
          tripId: _auroraVolta,
          studentId: _lucas,
        );
        backend.removeWalkIn(
          driverUserId: _carlos,
          tripId: _auroraVolta,
          studentId: _lucas,
        );
        expect(
          backend
              .boardingList(driverUserId: _carlos, tripId: _auroraVolta)
              .map((item) => item.studentId),
          isNot(contains(_lucas)),
        );
      },
    );
  });

  group('Gestão: frequência, senha e lista do estudante', () {
    test('viagem que já partiu sai da lista do estudante', () {
      expect(
        backend.eligibleTrips(_maria).map((trip) => trip.id),
        contains(_auroraIda),
      );
      // Ida da Aurora sai às 09:00 (Bahia); agora são 09:00 em ponto.
      clock.instant = serviceDateTimeToUtc('2026-12-01', '09:00');
      expect(
        backend.eligibleTrips(_maria).map((trip) => trip.id),
        isNot(contains(_auroraIda)),
      );
      expect(
        backend.eligibleTrips(_maria).map((trip) => trip.id),
        contains(_auroraVolta),
      );
    });

    test('frequência conta presenças, faltas e embarques sem confirmação', () {
      backend.reviewStudent(adminId: _admin, studentId: _lucas, approve: true);
      backend.confirmTrip(studentId: _maria, tripId: _auroraVolta);
      backend.openRollCall(driverUserId: _carlos, tripId: _auroraVolta);
      backend.markAttendance(
        driverUserId: _carlos,
        tripId: _auroraVolta,
        studentId: _maria,
        status: AttendanceStatus.absent,
      );
      backend.addWalkIn(
        driverUserId: _carlos,
        tripId: _auroraVolta,
        studentId: _lucas,
      );
      final rows = backend.studentFrequency(
        adminId: _admin,
        fromDate: '2026-12-01',
        toDate: '2026-12-01',
        collegeId: 'college-aurora',
      );
      final maria = rows.firstWhere((row) => row.studentId == _maria);
      final lucas = rows.firstWhere((row) => row.studentId == _lucas);
      expect(maria.absent, 1);
      expect(maria.absenceRate, greaterThan(0));
      expect(lucas.walkIns, 1);
      expect(lucas.present, 1);
      expect(lucas.confirmed, 0);
      // Mais faltas primeiro; outra faculdade fora do filtro.
      expect(rows.first.studentId, _maria);
      expect(rows.map((row) => row.studentId), isNot(contains(_joao)));
      expect(
        () => backend.studentFrequency(
          adminId: _maria,
          fromDate: '2026-12-01',
          toDate: '2026-12-01',
        ),
        _throwsCode('forbidden'),
      );
    });

    test('frequência ignora viagens canceladas', () {
      backend.confirmTrip(studentId: _maria, tripId: _auroraVolta);
      backend.cancelTrip(
        adminId: _admin,
        tripId: _auroraVolta,
        reason: 'Chuva forte na BR',
      );
      final maria = backend
          .studentFrequency(
            adminId: _admin,
            fromDate: '2026-12-01',
            toDate: '2026-12-01',
          )
          .firstWhere((row) => row.studentId == _maria);
      final volta = backend.data.confirmations.where(
        (c) => c.tripId == _auroraVolta && c.studentId == _maria,
      );
      expect(volta, isNotEmpty);
      expect(maria.notChecked, lessThanOrEqualTo(1)); // só a ida conta
    });

    test('troca de senha confere a atual e passa a valer a nova', () {
      expect(
        () => backend.changePassword(
          userId: _maria,
          currentPassword: 'errada',
          newPassword: 'novaSenha1',
        ),
        _throwsCode('auth'),
      );
      expect(
        () => backend.changePassword(
          userId: _maria,
          currentPassword: 'estudante123',
          newPassword: '123',
        ),
        _throwsCode('validation'),
      );
      backend.changePassword(
        userId: _maria,
        currentPassword: 'estudante123',
        newPassword: 'novaSenha1',
      );
      expect(
        backend.authenticate('maria@unitransporte.demo', 'novaSenha1').id,
        _maria,
      );
      expect(
        () => backend.authenticate('maria@unitransporte.demo', 'estudante123'),
        _throwsCode('auth'),
      );
    });

    test('CSV abre no Excel em português', () {
      final bytes = encodeCsv([
        ['Nome', 'Obs'],
        ['João; Silva', 'disse "oi"'],
      ]);
      expect(bytes.take(3), [0xEF, 0xBB, 0xBF]);
      expect(
        utf8.decode(bytes.skip(3).toList()),
        [
          'Nome;Obs',
          '"João; Silva";"disse ""oi"""',
          '',
        ].join(String.fromCharCodes([13, 10])),
      );
    });
  });

  group('LGPD e primeiro acesso', () {
    test('administração conclui a exclusão e o histórico fica anônimo', () {
      backend.confirmTrip(studentId: _joao, tripId: 'trip-serra-volta-hoje');
      backend.requestDataDeletion(_joao);
      expect(backend.deletionRequests(_admin).map((u) => u.id), [_joao]);

      backend.completeDataDeletion(adminId: _admin, userId: _joao);
      final anonymous = _user(_joao);
      expect(anonymous.name, 'Titular excluído');
      expect(anonymous.phone, isEmpty);
      expect(anonymous.email, isNot('joao@unitransporte.demo'));
      expect(anonymous.email, endsWith('@removido.invalid'));
      expect(anonymous.authUid, isNull);
      expect(anonymous.anonymizedAtUtc, isNotNull);
      expect(backend.data.documents.where((d) => d.ownerId == _joao), isEmpty);
      // Histórico mantido, sem identificar a pessoa.
      expect(
        backend.data.confirmations.where((c) => c.studentId == _joao),
        isNotEmpty,
      );
      expect(backend.deletionRequests(_admin), isEmpty);
      expect(
        () => backend.authenticate('joao@unitransporte.demo', 'estudante123'),
        _throwsCode('auth'),
      );
      expect(
        backend.auditEntries(_admin).map((entry) => entry.action),
        contains('Excluir dados pessoais'),
      );
    });

    test('só a administração exclui, e não o próprio cadastro', () {
      expect(
        () => backend.completeDataDeletion(adminId: _maria, userId: _joao),
        _throwsCode('forbidden'),
      );
      expect(
        () => backend.completeDataDeletion(adminId: _admin, userId: _admin),
        _throwsCode('forbidden'),
      );
    });

    test('motorista criado pela administração troca a senha no 1º acesso', () {
      backend.createDriver(
        adminId: _admin,
        name: 'Paulo Teste',
        phone: '(75) 98888-2222',
        license: 'CNH-123',
        email: 'paulo@exemplo.com',
        password: 'inicial1',
      );
      final paulo = backend.accountForEmail('paulo@exemplo.com');
      expect(paulo.mustChangePassword, isTrue);
      backend.changePassword(
        userId: paulo.id,
        currentPassword: 'inicial1',
        newPassword: 'minhaSenha9',
      );
      expect(
        backend.accountForEmail('paulo@exemplo.com').mustChangePassword,
        isFalse,
      );
    });

    test('troca feita no provedor de identidade também libera o acesso', () {
      backend.createDriver(
        adminId: _admin,
        name: 'Paula Teste',
        phone: '(75) 98888-3333',
        license: 'CNH-456',
        email: 'paula@exemplo.com',
        password: 'inicial1',
      );
      final paula = backend.accountForEmail('paula@exemplo.com');
      backend.markPasswordChanged(paula.id);
      expect(
        backend.accountForEmail('paula@exemplo.com').mustChangePassword,
        isFalse,
      );
    });
  });

  test('demonstração à tarde mantém a volta de hoje no mesmo dia', () {
    // 16:50 na Bahia (19:50 UTC): a volta não pode passar da meia-noite.
    final seed = buildSeed(DateTime.utc(2026, 12, 3, 19, 50));
    final volta = seed.trips.firstWhere((t) => t.id == _auroraVolta);
    final ida = seed.trips.firstWhere((t) => t.id == _auroraIda);
    expect(volta.serviceDate, '2026-12-03');
    expect(ida.serviceDate, '2026-12-03');
    expect(volta.departureTime.compareTo(ida.departureTime), greaterThan(0));
    expect(volta.departureTime.compareTo('23:31'), lessThan(0));
  });

  group('Registro de atividades', () {
    List<String> actions() =>
        backend.auditEntries(_admin).map((entry) => entry.action).toList();

    test('registra entrada, cadastro, confirmação, cancelamento e chamada', () {
      backend.recordSession(_maria, signIn: true);
      backend.confirmTrip(studentId: _joao, tripId: 'trip-serra-volta-hoje');
      backend.cancelConfirmation(studentId: _maria, tripId: _auroraIda);
      backend.openRollCall(driverUserId: _carlos, tripId: _auroraVolta);
      backend.markAttendance(
        driverUserId: _carlos,
        tripId: _auroraVolta,
        studentId: _maria,
        status: AttendanceStatus.present,
      );
      backend.closeRollCall(driverUserId: _carlos, tripId: _auroraVolta);
      backend.registerStudent(
        name: 'Nova Pessoa',
        email: 'nova@exemplo.com',
        phone: '(75) 98888-4444',
        password: 'segredo1',
        collegeId: 'college-aurora',
        documents: _documents(),
        privacyConsent: true,
      );
      expect(
        actions(),
        containsAll([
          'Entrar no app',
          'Confirmar trecho',
          'Cancelar trecho',
          'Abrir chamada',
          'Registrar presente',
          'Encerrar chamada',
          'Solicitar cadastro',
        ]),
      );
      final confirm = backend
          .auditEntries(_admin)
          .firstWhere((entry) => entry.action == 'Confirmar trecho');
      expect(confirm.actorId, _joao);
      expect(confirm.entity, 'viagem');
      expect(confirm.atUtc, _now);
    });

    test('repetir a mesma confirmação não gera registro novo', () {
      backend.confirmTrip(studentId: _joao, tripId: 'trip-serra-volta-hoje');
      final count = actions().length;
      backend.confirmTrip(studentId: _joao, tripId: 'trip-serra-volta-hoje');
      expect(actions().length, count);
    });

    test('restaurar a demonstração mantém os registros anteriores', () async {
      backend.recordSession(_maria, signIn: true);
      final before = backend.data.audit.map((entry) => entry.id).toSet();
      await backend.resetDemo(_admin);
      final after = backend.data.audit.map((entry) => entry.id).toSet();
      expect(after.containsAll(before), isTrue);
      expect(actions(), contains('Restaurar demonstração'));
    });
  });
}

class _RemoteStore extends MemoryStore {
  final _controller = StreamController<String>.broadcast();

  void emit(String json) => _controller.add(json);

  @override
  Stream<String> get remoteChanges => _controller.stream;
}

class _FailingStore extends MemoryStore {
  @override
  Future<void> save(String value) async => throw StateError('sem conexão');
}

class _CountingStore extends MemoryStore {
  int saves = 0;

  @override
  Future<void> save(String value) {
    saves++;
    return super.save(value);
  }
}
