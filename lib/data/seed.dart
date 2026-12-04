import 'dart:convert';

import '../core/format.dart';
import 'backend.dart';
import 'document_store.dart';
import 'models.dart';
import 'store.dart';

/// Dados fictícios reproduzíveis. As viagens do dia são calculadas a partir do
/// relógio para que o roteiro de demonstração funcione em qualquer horário.
AppData buildSeed(DateTime nowUtc) {
  final nowLocal = toBahia(nowUtc);
  final admin = _user(
    id: 'user-admin',
    name: 'Ana Ribeiro',
    email: 'admin@unitransporte.demo',
    phone: '(75) 99999-0001',
    password: 'admin123',
    role: UserRole.admin,
    status: AccountStatus.approved,
    now: nowUtc,
  );
  final carlos = _user(
    id: 'user-driver-carlos',
    name: 'Carlos Menezes',
    email: 'motorista@unitransporte.demo',
    phone: '(75) 99999-0002',
    password: 'motorista123',
    role: UserRole.driver,
    status: AccountStatus.approved,
    driverId: 'driver-carlos',
    now: nowUtc,
  );
  final renata = _user(
    id: 'user-driver-renata',
    name: 'Renata Alves',
    email: 'renata@unitransporte.demo',
    phone: '(75) 99999-0003',
    password: 'motorista123',
    role: UserRole.driver,
    status: AccountStatus.approved,
    driverId: 'driver-renata',
    now: nowUtc,
  );
  final maria = _user(
    id: 'user-maria',
    name: 'Maria Souza',
    email: 'maria@unitransporte.demo',
    phone: '(75) 99999-0004',
    password: 'estudante123',
    role: UserRole.student,
    status: AccountStatus.approved,
    collegeId: 'college-aurora',
    now: nowUtc,
    reviewedBy: admin.id,
  );
  final joao = _user(
    id: 'user-joao',
    name: 'João Batista',
    email: 'joao@unitransporte.demo',
    phone: '(75) 99999-0005',
    password: 'estudante123',
    role: UserRole.student,
    status: AccountStatus.approved,
    collegeId: 'college-serra',
    now: nowUtc,
    reviewedBy: admin.id,
  );
  // Aprovado e sem confirmação na volta de hoje: demonstra o embarque de
  // quem não confirmou, incluído pelo motorista na chamada.
  final pedro = _user(
    id: 'user-pedro',
    name: 'Pedro Almeida',
    email: 'pedro@unitransporte.demo',
    phone: '(75) 99999-0008',
    password: 'estudante123',
    role: UserRole.student,
    status: AccountStatus.approved,
    collegeId: 'college-aurora',
    now: nowUtc,
    reviewedBy: admin.id,
  );
  final lucas = _user(
    id: 'user-lucas',
    name: 'Lucas Ferreira',
    email: 'lucas@unitransporte.demo',
    phone: '(75) 99999-0006',
    password: 'estudante123',
    role: UserRole.student,
    status: AccountStatus.pending,
    collegeId: 'college-aurora',
    now: nowUtc,
  );
  final bia = _user(
    id: 'user-bia',
    name: 'Beatriz Lima',
    email: 'bia@unitransporte.demo',
    phone: '(75) 99999-0007',
    password: 'estudante123',
    role: UserRole.student,
    status: AccountStatus.rejected,
    collegeId: 'college-serra',
    now: nowUtc,
    rejectionReason: 'Comprovante de matrícula ilegível. Reenvie o documento.',
    reviewedBy: admin.id,
  );

  final colleges = [
    College(
      id: 'college-aurora',
      name: 'Faculdade Aurora',
      city: 'Feira de Santana',
    ),
    College(
      id: 'college-serra',
      name: 'Centro Universitário Serra Azul',
      city: 'Feira de Santana',
    ),
  ];
  final buses = [
    Bus(id: 'bus-1', plate: 'JPA-1A23', model: 'Volare Attack 9', capacity: 32),
    Bus(
      id: 'bus-2',
      plate: 'JPA-4B56',
      model: 'Marcopolo Volare W9',
      capacity: 28,
    ),
  ];
  final drivers = [
    Driver(
      id: 'driver-carlos',
      name: 'Carlos Menezes',
      phone: '(75) 99999-0002',
      license: '0123456789',
      userId: carlos.id,
    ),
    Driver(
      id: 'driver-renata',
      name: 'Renata Alves',
      phone: '(75) 99999-0003',
      license: '9876543210',
      userId: renata.id,
    ),
  ];
  final routes = [
    BusRoute(
      id: 'route-aurora',
      name: 'Ipirá → Faculdade Aurora',
      origin: 'Ipirá',
      destination: 'Faculdade Aurora',
      collegeId: 'college-aurora',
      stops: [
        Stop(
          id: 'stop-a1',
          name: 'Terminal Rodoviário de Ipirá',
          order: 1,
          time: '05:40',
        ),
        Stop(id: 'stop-a2', name: 'Praça da Bandeira', order: 2, time: '05:50'),
        Stop(id: 'stop-a3', name: 'Posto BR-116', order: 3, time: '06:10'),
        Stop(
          id: 'stop-a4',
          name: 'Portaria da Faculdade Aurora',
          order: 4,
          time: '07:20',
        ),
      ],
    ),
    BusRoute(
      id: 'route-aurora-volta',
      name: 'Faculdade Aurora → Ipirá',
      origin: 'Faculdade Aurora',
      destination: 'Ipirá',
      collegeId: 'college-aurora',
      stops: [
        Stop(
          id: 'stop-a5',
          name: 'Portaria da Faculdade Aurora',
          order: 1,
          time: '18:00',
        ),
        Stop(id: 'stop-a6', name: 'Posto BR-116', order: 2, time: '19:10'),
        Stop(id: 'stop-a7', name: 'Praça da Bandeira', order: 3, time: '19:30'),
        Stop(
          id: 'stop-a8',
          name: 'Terminal Rodoviário de Ipirá',
          order: 4,
          time: '19:40',
        ),
      ],
    ),
    BusRoute(
      id: 'route-serra',
      name: 'Ipirá → Serra Azul',
      origin: 'Ipirá',
      destination: 'Centro Universitário Serra Azul',
      collegeId: 'college-serra',
      stops: [
        Stop(
          id: 'stop-s1',
          name: 'Terminal Rodoviário de Ipirá',
          order: 1,
          time: '05:45',
        ),
        Stop(id: 'stop-s2', name: 'Feira do Rato', order: 2, time: '05:55'),
        Stop(id: 'stop-s3', name: 'Trevo da BR-116', order: 3, time: '06:15'),
        Stop(
          id: 'stop-s4',
          name: 'Portaria do Serra Azul',
          order: 4,
          time: '07:35',
        ),
      ],
    ),
    BusRoute(
      id: 'route-serra-volta',
      name: 'Serra Azul → Ipirá',
      origin: 'Centro Universitário Serra Azul',
      destination: 'Ipirá',
      collegeId: 'college-serra',
      stops: [
        Stop(
          id: 'stop-s5',
          name: 'Portaria do Serra Azul',
          order: 1,
          time: '18:10',
        ),
        Stop(id: 'stop-s6', name: 'Trevo da BR-116', order: 2, time: '19:15'),
        Stop(id: 'stop-s7', name: 'Feira do Rato', order: 3, time: '19:35'),
        Stop(
          id: 'stop-s8',
          name: 'Terminal Rodoviário de Ipirá',
          order: 4,
          time: '19:45',
        ),
      ],
    ),
  ];

  // Partida arredondada para 5 min (relógio de parede da Bahia). Data, horário
  // e limite derivam do mesmo instante, inclusive perto da meia-noite.
  DateTime departureWall(int addMinutes) {
    final value = nowLocal.add(Duration(minutes: addMinutes));
    return DateTime.utc(
      value.year,
      value.month,
      value.day,
      value.hour,
      (value.minute ~/ 5) * 5,
    );
  }

  String departure(int addMinutes) {
    final value = departureWall(addMinutes);
    return '${value.hour.toString().padLeft(2, '0')}:'
        '${value.minute.toString().padLeft(2, '0')}';
  }

  String serviceDateFor(int addMinutes) => isoDate(departureWall(addMinutes));

  DateTime deadlineFor(int addMinutes, int beforeMinutes) => bahiaToUtc(
    departureWall(addMinutes).subtract(Duration(minutes: beforeMinutes)),
  );

  // Volta de hoje: até 8 h depois de agora, mas no mesmo dia (no máximo
  // 23:30), para a chamada da volta poder ser feita na demonstração mesmo à
  // tarde ou à noite. Nunca menos de 3 h depois de agora.
  final minutesToEndOfDay =
      (23 * 60 + 30) - (nowLocal.hour * 60 + nowLocal.minute);
  int returnOffset(int extra) {
    final capped = minutesToEndOfDay < 480 ? minutesToEndOfDay : 480;
    // Perto da meia-noite preserva a data da chamada, mesmo com janela curta.
    final desired = capped + extra;
    final remaining = 24 * 60 - 1 - (nowLocal.hour * 60 + nowLocal.minute);
    return desired.clamp(0, remaining);
  }

  final tomorrow = isoDate(nowLocal.add(const Duration(days: 1)));
  final yesterday = isoDate(nowLocal.subtract(const Duration(days: 1)));

  Trip trip({
    required String id,
    required String date,
    required TripDirection direction,
    required String routeId,
    required String collegeId,
    required String departureTime,
    String? deadlineTime,
    DateTime? deadlineUtc,
    required String busId,
    required String driverId,
    required int limit,
    String? notes,
    TripStatus status = TripStatus.scheduled,
  }) => Trip(
    id: id,
    serviceDate: date,
    direction: direction,
    routeId: routeId,
    collegeId: collegeId,
    departureTime: departureTime,
    boardingDeadlineUtc:
        deadlineUtc ?? serviceDateTimeToUtc(date, deadlineTime!),
    busId: busId,
    driverId: driverId,
    seatLimit: limit,
    notes: notes,
    status: status,
    createdAtUtc: nowUtc.subtract(const Duration(days: 3)),
  );

  final trips = [
    trip(
      id: 'trip-aurora-ida-hoje',
      date: serviceDateFor(120),
      direction: TripDirection.outbound,
      routeId: 'route-aurora',
      collegeId: 'college-aurora',
      departureTime: departure(120),
      deadlineUtc: deadlineFor(120, 45),
      busId: 'bus-1',
      driverId: 'driver-carlos',
      limit: 32,
      notes: 'Saída única do Terminal de Ipirá. Pontualidade obrigatória.',
    ),
    trip(
      id: 'trip-aurora-volta-hoje',
      date: serviceDateFor(returnOffset(0)),
      direction: TripDirection.inbound,
      routeId: 'route-aurora-volta',
      collegeId: 'college-aurora',
      departureTime: departure(returnOffset(0)),
      deadlineUtc: deadlineFor(returnOffset(0), 45),
      busId: 'bus-1',
      driverId: 'driver-carlos',
      limit: 32,
      notes: 'Conferência dos passageiros antes de retornar a Ipirá.',
    ),
    trip(
      id: 'trip-serra-ida-hoje',
      date: serviceDateFor(135),
      direction: TripDirection.outbound,
      routeId: 'route-serra',
      collegeId: 'college-serra',
      departureTime: departure(135),
      deadlineUtc: deadlineFor(135, 45),
      busId: 'bus-2',
      driverId: 'driver-renata',
      limit: 28,
    ),
    trip(
      id: 'trip-serra-volta-hoje',
      date: serviceDateFor(returnOffset(15)),
      direction: TripDirection.inbound,
      routeId: 'route-serra-volta',
      collegeId: 'college-serra',
      departureTime: departure(returnOffset(15)),
      deadlineUtc: deadlineFor(returnOffset(15), 45),
      busId: 'bus-2',
      driverId: 'driver-renata',
      limit: 28,
      notes: 'Embarque no portão principal do Serra Azul.',
    ),
    trip(
      id: 'trip-aurora-ida-amanha',
      date: tomorrow,
      direction: TripDirection.outbound,
      routeId: 'route-aurora',
      collegeId: 'college-aurora',
      departureTime: '06:30',
      deadlineTime: '05:50',
      busId: 'bus-1',
      driverId: 'driver-carlos',
      limit: 32,
    ),
    trip(
      id: 'trip-aurora-volta-amanha',
      date: tomorrow,
      direction: TripDirection.inbound,
      routeId: 'route-aurora-volta',
      collegeId: 'college-aurora',
      departureTime: '18:00',
      deadlineTime: '17:30',
      busId: 'bus-1',
      driverId: 'driver-carlos',
      limit: 32,
    ),
    trip(
      id: 'trip-serra-ida-amanha',
      date: tomorrow,
      direction: TripDirection.outbound,
      routeId: 'route-serra',
      collegeId: 'college-serra',
      departureTime: '06:40',
      deadlineTime: '06:00',
      busId: 'bus-2',
      driverId: 'driver-renata',
      limit: 28,
    ),
    trip(
      id: 'trip-serra-volta-amanha',
      date: tomorrow,
      direction: TripDirection.inbound,
      routeId: 'route-serra-volta',
      collegeId: 'college-serra',
      departureTime: '18:10',
      deadlineTime: '17:40',
      busId: 'bus-2',
      driverId: 'driver-renata',
      limit: 28,
    ),
    trip(
      id: 'trip-aurora-volta-ontem',
      date: yesterday,
      direction: TripDirection.inbound,
      routeId: 'route-aurora-volta',
      collegeId: 'college-aurora',
      departureTime: '18:00',
      deadlineTime: '17:30',
      busId: 'bus-1',
      driverId: 'driver-carlos',
      limit: 32,
    ),
    trip(
      id: 'trip-serra-volta-ontem',
      date: yesterday,
      direction: TripDirection.inbound,
      routeId: 'route-serra-volta',
      collegeId: 'college-serra',
      departureTime: '18:10',
      deadlineTime: '17:40',
      busId: 'bus-2',
      driverId: 'driver-renata',
      limit: 28,
    ),
  ];

  final confirmations = [
    Confirmation(
      id: 'conf-maria-ida',
      tripId: 'trip-aurora-ida-hoje',
      studentId: maria.id,
      status: ConfirmationStatus.confirmed,
      createdAtUtc: nowUtc.subtract(const Duration(hours: 3)),
      updatedAtUtc: nowUtc.subtract(const Duration(hours: 3)),
    ),
    Confirmation(
      id: 'conf-maria-volta',
      tripId: 'trip-aurora-volta-hoje',
      studentId: maria.id,
      status: ConfirmationStatus.confirmed,
      createdAtUtc: nowUtc.subtract(const Duration(hours: 2)),
      updatedAtUtc: nowUtc.subtract(const Duration(hours: 2)),
    ),
    Confirmation(
      id: 'conf-joao-ida',
      tripId: 'trip-serra-ida-hoje',
      studentId: joao.id,
      status: ConfirmationStatus.confirmed,
      createdAtUtc: nowUtc.subtract(const Duration(hours: 2)),
      updatedAtUtc: nowUtc.subtract(const Duration(hours: 2)),
    ),
    Confirmation(
      id: 'conf-maria-volta-ontem',
      tripId: 'trip-aurora-volta-ontem',
      studentId: maria.id,
      status: ConfirmationStatus.confirmed,
      createdAtUtc: nowUtc.subtract(const Duration(days: 1, hours: 4)),
      updatedAtUtc: nowUtc.subtract(const Duration(days: 1, hours: 4)),
    ),
    Confirmation(
      id: 'conf-joao-volta-ontem',
      tripId: 'trip-serra-volta-ontem',
      studentId: joao.id,
      status: ConfirmationStatus.confirmed,
      createdAtUtc: nowUtc.subtract(const Duration(days: 1, hours: 4)),
      updatedAtUtc: nowUtc.subtract(const Duration(days: 1, hours: 4)),
    ),
  ];

  final attendances = [
    Attendance(
      id: 'att-maria-ontem',
      tripId: 'trip-aurora-volta-ontem',
      studentId: maria.id,
      status: AttendanceStatus.present,
      updatedAtUtc: nowUtc.subtract(const Duration(days: 1, hours: 1)),
      updatedBy: carlos.id,
    ),
    Attendance(
      id: 'att-joao-ontem',
      tripId: 'trip-serra-volta-ontem',
      studentId: joao.id,
      status: AttendanceStatus.absent,
      updatedAtUtc: nowUtc.subtract(const Duration(days: 1, hours: 1)),
      updatedBy: renata.id,
    ),
  ];

  final rollCalls = [
    RollCall(
      id: 'call-aurora-ontem',
      tripId: 'trip-aurora-volta-ontem',
      status: RollCallStatus.closed,
      openedAtUtc: nowUtc.subtract(const Duration(days: 1, hours: 2)),
      openedBy: carlos.id,
      closedAtUtc: nowUtc.subtract(const Duration(days: 1, hours: 1)),
      closedBy: carlos.id,
    ),
    RollCall(
      id: 'call-serra-ontem',
      tripId: 'trip-serra-volta-ontem',
      status: RollCallStatus.closed,
      openedAtUtc: nowUtc.subtract(const Duration(days: 1, hours: 2)),
      openedBy: renata.id,
      closedAtUtc: nowUtc.subtract(const Duration(days: 1, hours: 1)),
      closedBy: renata.id,
    ),
  ];

  final documents = <StudentDocument>[
    ..._documentsFor(maria.id, DocumentStatus.approved, nowUtc),
    ..._documentsFor(joao.id, DocumentStatus.approved, nowUtc),
    ..._documentsFor(pedro.id, DocumentStatus.approved, nowUtc),
    ..._documentsFor(lucas.id, DocumentStatus.pending, nowUtc),
    ..._documentsFor(bia.id, DocumentStatus.rejected, nowUtc),
  ];

  final notices = [
    Notice(
      id: 'notice-1',
      title: 'Volta de hoje: confira seu embarque',
      body:
          'A chamada da volta começa 30 minutos antes da saída no portão '
          'principal. Estudantes confirmados devem se apresentar ao motorista.',
      authorId: admin.id,
      publishedAtUtc: nowUtc.subtract(const Duration(hours: 5)),
      audience: NoticeAudience.students,
    ),
    Notice(
      id: 'notice-2',
      title: 'Documentos pendentes',
      body:
          'Cadastros com documentos ilegíveis voltam para análise. Acompanhe '
          'o status na tela inicial e reenvie os arquivos necessários.',
      authorId: admin.id,
      publishedAtUtc: nowUtc.subtract(const Duration(days: 1)),
    ),
    Notice(
      id: 'notice-3',
      title: 'Rota do Serra Azul',
      body:
          'O ponto do Trevo da BR-116 passa a ser o terceiro embarque da rota '
          'do Centro Universitário Serra Azul.',
      authorId: admin.id,
      publishedAtUtc: nowUtc.subtract(const Duration(days: 2)),
      audience: NoticeAudience.students,
      collegeId: 'college-serra',
    ),
  ];

  final audit = [
    AuditEntry(
      id: 'audit-seed-${nowUtc.microsecondsSinceEpoch}-1',
      actorId: admin.id,
      actorName: admin.role.label,
      action: 'Carregar histórico fictício',
      entity: 'usuario',
      entityId: maria.id,
      atUtc: nowUtc,
      details:
          'Dados fictícios de demonstração: cadastro previamente aprovado.',
    ),
    AuditEntry(
      id: 'audit-seed-${nowUtc.microsecondsSinceEpoch}-2',
      actorId: admin.id,
      actorName: admin.role.label,
      action: 'Carregar histórico fictício',
      entity: 'usuario',
      entityId: bia.id,
      atUtc: nowUtc,
      details:
          'Motivo: Comprovante de matrícula ilegível. Reenvie o documento.',
    ),
  ];

  final result = AppData(
    colleges: colleges,
    buses: buses,
    drivers: drivers,
    routes: routes,
    trips: trips,
    users: [admin, carlos, renata, maria, joao, pedro, lucas, bia],
    documents: documents,
    confirmations: confirmations,
    attendances: attendances,
    rollCalls: rollCalls,
    notices: notices,
    audit: audit,
  );
  return AppData.fromJson(result.toJson());
}

UserAccount _user({
  required String id,
  required String name,
  required String email,
  required String phone,
  required String password,
  required UserRole role,
  required AccountStatus status,
  required DateTime now,
  String? collegeId,
  String? driverId,
  String? rejectionReason,
  String? reviewedBy,
}) {
  final salt = LocalBackend.newSalt();
  return UserAccount(
    id: id,
    name: name,
    email: email,
    phone: phone,
    passwordSalt: salt,
    passwordHash: LocalBackend.hashPassword(password, salt),
    role: role,
    status: status,
    collegeId: collegeId,
    driverId: driverId,
    rejectionReason: rejectionReason,
    reviewedBy: reviewedBy,
    reviewedAtUtc: reviewedBy == null ? null : now,
    createdAtUtc: now.subtract(const Duration(days: 5)),
    updatedAtUtc: now,
  );
}

List<StudentDocument> _documentsFor(
  String ownerId,
  DocumentStatus status,
  DateTime now,
) {
  return DocumentType.values.map((type) {
    return StudentDocument(
      id: 'doc-$ownerId-${type.name}',
      ownerId: ownerId,
      type: type,
      fileName: '${type.name}-$ownerId.txt',
      mimeType: 'text/plain',
      sizeBytes: _seedDocumentBytes(type).length,
      uploadedAtUtc: now.subtract(const Duration(days: 3)),
      status: status,
      reviewNote: status == DocumentStatus.rejected
          ? 'Arquivo ilegível na demonstração.'
          : null,
    );
  }).toList();
}

List<int> _seedDocumentBytes(DocumentType type) =>
    utf8.encode('Documento fictício de demonstração: ${type.label}.');

/// Grava no [DocumentStore] o conteúdo fictício dos documentos do seed.
Future<void> storeSeedDocuments(
  AppData data,
  DocumentStore documents, {
  Set<String>? existingDocumentIds,
  bool missingOnly = false,
}) async {
  for (final doc in data.documents) {
    if (existingDocumentIds != null && !existingDocumentIds.contains(doc.id)) {
      continue;
    }
    if (missingOnly && await documents.get(doc.id) != null) continue;
    await documents.put(doc.id, _seedDocumentBytes(doc.type));
  }
}

/// Senha fictícia de cada conta do seed, pelo perfil. Usada para preencher o
/// login no modo demonstração e para criar as contas no Firebase Auth.
String demoPasswordFor(UserRole role) => switch (role) {
  UserRole.admin => 'admin123',
  UserRole.driver => 'motorista123',
  UserRole.student => 'estudante123',
};

/// E-mail do primeiro administrador do seed.
const demoAdminEmail = 'admin@unitransporte.demo';

Future<AppData> loadOrSeed(
  LocalStore store,
  Clock clock, {
  DocumentStore? documents,
}) async {
  final stored = await store.load();
  if (stored != null && stored.isNotEmpty) {
    AppData? data;
    var version = AppData.schemaVersion;
    try {
      final json = jsonDecode(stored) as Map<String, Object?>;
      version = json['version'] as int? ?? 1;
      data = AppData.fromJson(json);
    } on Object {
      // Dados corrompidos: recria a demonstração.
      data = null;
    }
    if (data != null && data.users.isNotEmpty) {
      // Migração do formato 1: move o conteúdo embutido para o store e
      // regrava o estado já com os prazos corrigidos. Dados já no formato
      // atual não são regravados (no Firebase, um visitante só lê).
      if (version < AppData.schemaVersion ||
          data.legacyDocumentContents.isNotEmpty) {
        if (documents != null) {
          for (final entry in data.legacyDocumentContents.entries) {
            await documents.put(entry.key, base64Decode(entry.value));
          }
        }
        await store.save(data.encode());
      }
      return data;
    }
  }
  return seedInto(store, clock, documents: documents);
}

/// Grava um seed novo, com as viagens de hoje calculadas pelo relógio.
Future<AppData> seedInto(
  LocalStore store,
  Clock clock, {
  DocumentStore? documents,
}) async {
  final seed = buildSeed(clock.nowUtc());
  store.markDemoFilesPending();
  await store.save(seed.encode());
  if (documents != null) await storeSeedDocuments(seed, documents);
  await store.completeDemoFiles();
  return seed;
}
