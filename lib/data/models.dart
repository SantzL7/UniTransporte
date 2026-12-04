import 'dart:convert';

import '../core/format.dart';

enum UserRole { student, driver, admin }

enum AccountStatus { pending, approved, rejected }

enum TripDirection { outbound, inbound }

enum TripStatus { scheduled, cancelled, completed }

enum ConfirmationStatus { confirmed, cancelled }

enum AttendanceStatus { notChecked, present, absent }

enum RollCallStatus { notStarted, open, closed }

enum DocumentType { identity, enrollment, residence }

enum DocumentStatus { pending, approved, rejected }

enum NoticeAudience { all, students, drivers }

extension UserRoleLabel on UserRole {
  String get label => switch (this) {
    UserRole.student => 'Estudante',
    UserRole.driver => 'Motorista',
    UserRole.admin => 'Administrador',
  };
}

extension AccountStatusLabel on AccountStatus {
  String get label => switch (this) {
    AccountStatus.pending => 'Aguardando análise',
    AccountStatus.approved => 'Aprovado',
    AccountStatus.rejected => 'Rejeitado',
  };
}

extension TripDirectionLabel on TripDirection {
  String get label => switch (this) {
    TripDirection.outbound => 'Ida',
    TripDirection.inbound => 'Volta',
  };
}

extension TripStatusLabel on TripStatus {
  String get label => switch (this) {
    TripStatus.scheduled => 'Programada',
    TripStatus.cancelled => 'Cancelada',
    TripStatus.completed => 'Concluída',
  };
}

extension AttendanceStatusLabel on AttendanceStatus {
  String get label => switch (this) {
    AttendanceStatus.notChecked => 'Não conferida',
    AttendanceStatus.present => 'Presente',
    AttendanceStatus.absent => 'Falta',
  };
}

extension RollCallStatusLabel on RollCallStatus {
  String get label => switch (this) {
    RollCallStatus.notStarted => 'Chamada não iniciada',
    RollCallStatus.open => 'Chamada aberta',
    RollCallStatus.closed => 'Chamada encerrada',
  };
}

extension DocumentTypeLabel on DocumentType {
  String get label => switch (this) {
    DocumentType.identity => 'Documento com foto (RG/CPF)',
    DocumentType.enrollment => 'Comprovante de matrícula',
    DocumentType.residence => 'Comprovante de residência',
  };
}

extension NoticeAudienceLabel on NoticeAudience {
  String get label => switch (this) {
    NoticeAudience.all => 'Todos',
    NoticeAudience.students => 'Estudantes',
    NoticeAudience.drivers => 'Motoristas',
  };
}

String _dateToJson(DateTime value) => value.toUtc().toIso8601String();

DateTime _dateFromJson(Object? value) =>
    DateTime.parse(value! as String).toUtc();

class College {
  College({
    required this.id,
    required this.name,
    required this.city,
    this.active = true,
  });

  final String id;
  final String name;
  final String city;
  final bool active;

  College copyWith({String? name, String? city, bool? active}) => College(
    id: id,
    name: name ?? this.name,
    city: city ?? this.city,
    active: active ?? this.active,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'city': city,
    'active': active,
  };

  factory College.fromJson(Map<String, Object?> json) => College(
    id: json['id']! as String,
    name: json['name']! as String,
    city: json['city']! as String,
    active: json['active'] as bool? ?? true,
  );
}

class Bus {
  Bus({
    required this.id,
    required this.plate,
    required this.model,
    required this.capacity,
    this.active = true,
  });

  final String id;
  final String plate;
  final String model;
  final int capacity;
  final bool active;

  Bus copyWith({String? plate, String? model, int? capacity, bool? active}) =>
      Bus(
        id: id,
        plate: plate ?? this.plate,
        model: model ?? this.model,
        capacity: capacity ?? this.capacity,
        active: active ?? this.active,
      );

  Map<String, Object?> toJson() => {
    'id': id,
    'plate': plate,
    'model': model,
    'capacity': capacity,
    'active': active,
  };

  factory Bus.fromJson(Map<String, Object?> json) => Bus(
    id: json['id']! as String,
    plate: json['plate']! as String,
    model: json['model']! as String,
    capacity: json['capacity']! as int,
    active: json['active'] as bool? ?? true,
  );
}

class Driver {
  Driver({
    required this.id,
    required this.name,
    required this.phone,
    required this.license,
    this.userId,
    this.active = true,
  });

  final String id;
  final String name;
  final String phone;
  final String license;
  final String? userId;
  final bool active;

  Driver copyWith({
    String? name,
    String? phone,
    String? license,
    String? userId,
    bool? active,
  }) => Driver(
    id: id,
    name: name ?? this.name,
    phone: phone ?? this.phone,
    license: license ?? this.license,
    userId: userId ?? this.userId,
    active: active ?? this.active,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'phone': phone,
    'license': license,
    'userId': userId,
    'active': active,
  };

  factory Driver.fromJson(Map<String, Object?> json) => Driver(
    id: json['id']! as String,
    name: json['name']! as String,
    phone: json['phone']! as String,
    license: json['license']! as String,
    userId: json['userId'] as String?,
    active: json['active'] as bool? ?? true,
  );
}

class Stop {
  Stop({required this.id, required this.name, required this.order, this.time});

  final String id;
  final String name;
  final int order;
  final String? time;

  Stop copyWith({String? name, int? order, String? time}) => Stop(
    id: id,
    name: name ?? this.name,
    order: order ?? this.order,
    time: time ?? this.time,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'order': order,
    'time': time,
  };

  factory Stop.fromJson(Map<String, Object?> json) => Stop(
    id: json['id']! as String,
    name: json['name']! as String,
    order: json['order']! as int,
    time: json['time'] as String?,
  );
}

class BusRoute {
  BusRoute({
    required this.id,
    required this.name,
    required this.origin,
    required this.destination,
    required this.collegeId,
    required List<Stop> stops,
    this.active = true,
  }) : stops = List.unmodifiable(stops);

  final String id;
  final String name;
  final String origin;
  final String destination;
  final String collegeId;
  final List<Stop> stops;
  final bool active;

  BusRoute copyWith({
    String? name,
    String? origin,
    String? destination,
    String? collegeId,
    List<Stop>? stops,
    bool? active,
  }) => BusRoute(
    id: id,
    name: name ?? this.name,
    origin: origin ?? this.origin,
    destination: destination ?? this.destination,
    collegeId: collegeId ?? this.collegeId,
    stops: stops ?? this.stops,
    active: active ?? this.active,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'origin': origin,
    'destination': destination,
    'collegeId': collegeId,
    'stops': stops.map((stop) => stop.toJson()).toList(),
    'active': active,
  };

  factory BusRoute.fromJson(Map<String, Object?> json) => BusRoute(
    id: json['id']! as String,
    name: json['name']! as String,
    origin: json['origin']! as String,
    destination: json['destination']! as String,
    collegeId: json['collegeId']! as String,
    stops: (json['stops']! as List<Object?>)
        .map((item) => Stop.fromJson(item! as Map<String, Object?>))
        .toList(),
    active: json['active'] as bool? ?? true,
  );
}

class Trip {
  Trip({
    required this.id,
    required this.serviceDate,
    required this.direction,
    required this.routeId,
    required this.collegeId,
    required this.departureTime,
    required this.boardingDeadlineUtc,
    required this.busId,
    required this.driverId,
    required this.seatLimit,
    this.status = TripStatus.scheduled,
    this.notes,
    required this.createdAtUtc,
    this.serverConfirmed,
  });

  /// Total de confirmados mantido pelo servidor (Firestore). O estudante só
  /// lê as próprias confirmações, então as vagas vêm deste contador. Não é
  /// gravado pelo app: o servidor o mantém.
  final int? serverConfirmed;

  final String id;
  final String serviceDate;
  final TripDirection direction;
  final String routeId;
  final String collegeId;
  final String departureTime;
  final DateTime boardingDeadlineUtc;
  final String busId;
  final String driverId;
  final int seatLimit;
  final TripStatus status;
  final String? notes;
  final DateTime createdAtUtc;

  Trip copyWith({
    String? serviceDate,
    TripDirection? direction,
    String? routeId,
    String? collegeId,
    String? departureTime,
    DateTime? boardingDeadlineUtc,
    String? busId,
    String? driverId,
    int? seatLimit,
    TripStatus? status,
    String? notes,
  }) => Trip(
    id: id,
    serviceDate: serviceDate ?? this.serviceDate,
    direction: direction ?? this.direction,
    routeId: routeId ?? this.routeId,
    collegeId: collegeId ?? this.collegeId,
    departureTime: departureTime ?? this.departureTime,
    boardingDeadlineUtc: boardingDeadlineUtc ?? this.boardingDeadlineUtc,
    busId: busId ?? this.busId,
    driverId: driverId ?? this.driverId,
    seatLimit: seatLimit ?? this.seatLimit,
    status: status ?? this.status,
    notes: notes ?? this.notes,
    createdAtUtc: createdAtUtc,
    serverConfirmed: serverConfirmed,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'serviceDate': serviceDate,
    'direction': direction.name,
    'routeId': routeId,
    'collegeId': collegeId,
    'departureTime': departureTime,
    'boardingDeadlineUtc': _dateToJson(boardingDeadlineUtc),
    'busId': busId,
    'driverId': driverId,
    'seatLimit': seatLimit,
    'status': status.name,
    'notes': notes,
    'createdAtUtc': _dateToJson(createdAtUtc),
  };

  factory Trip.fromJson(Map<String, Object?> json) => Trip(
    id: json['id']! as String,
    serviceDate: json['serviceDate']! as String,
    direction: TripDirection.values.byName(json['direction']! as String),
    routeId: json['routeId']! as String,
    collegeId: json['collegeId']! as String,
    departureTime: json['departureTime']! as String,
    boardingDeadlineUtc: _dateFromJson(json['boardingDeadlineUtc']),
    busId: json['busId']! as String,
    driverId: json['driverId']! as String,
    seatLimit: json['seatLimit']! as int,
    status: TripStatus.values.byName(json['status']! as String),
    notes: json['notes'] as String?,
    createdAtUtc: _dateFromJson(json['createdAtUtc']),
    serverConfirmed: (json['serverConfirmed'] as num?)?.toInt(),
  );
}

class UserAccount {
  UserAccount({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.passwordSalt,
    required this.passwordHash,
    required this.role,
    required this.status,
    required this.createdAtUtc,
    required this.updatedAtUtc,
    this.collegeId,
    this.driverId,
    this.rejectionReason,
    this.reviewedBy,
    this.reviewedAtUtc,
    this.authUid,
    this.privacyConsentAtUtc,
    this.deletionRequestedAtUtc,
    this.anonymizedAtUtc,
    this.mustChangePassword = false,
    this.telemetryAllowed = false,
    this.telemetryConsentAtUtc,
  });

  /// Quando os dados pessoais foram excluídos (o cadastro fica anônimo, só
  /// para manter o histórico de viagens).
  final DateTime? anonymizedAtUtc;

  /// Senha definida pela administração: o titular troca no primeiro acesso.
  final bool mustChangePassword;

  final bool telemetryAllowed;
  final DateTime? telemetryConsentAtUtc;

  /// Conta correspondente no Firebase Auth (vínculo usado pelas regras).
  final String? authUid;

  /// Quando o titular aceitou o termo de uso e privacidade (LGPD).
  final DateTime? privacyConsentAtUtc;

  /// Pedido do titular para excluir os dados (LGPD, art. 18).
  final DateTime? deletionRequestedAtUtc;

  final String id;
  final String name;
  final String email;
  final String phone;
  final String passwordSalt;
  final String passwordHash;
  final UserRole role;
  final AccountStatus status;
  final String? collegeId;
  final String? driverId;
  final String? rejectionReason;
  final String? reviewedBy;
  final DateTime? reviewedAtUtc;
  final DateTime createdAtUtc;
  final DateTime updatedAtUtc;

  UserAccount copyWith({
    String? name,
    String? phone,
    String? passwordSalt,
    String? passwordHash,
    UserRole? role,
    AccountStatus? status,
    String? collegeId,
    String? driverId,
    String? rejectionReason,
    bool clearRejectionReason = false,
    bool clearReview = false,
    String? reviewedBy,
    DateTime? reviewedAtUtc,
    DateTime? updatedAtUtc,
    String? authUid,
    DateTime? deletionRequestedAtUtc,
    bool? mustChangePassword,
    bool? telemetryAllowed,
    DateTime? telemetryConsentAtUtc,
  }) => UserAccount(
    id: id,
    anonymizedAtUtc: anonymizedAtUtc,
    mustChangePassword: mustChangePassword ?? this.mustChangePassword,
    telemetryAllowed: telemetryAllowed ?? this.telemetryAllowed,
    telemetryConsentAtUtc: telemetryConsentAtUtc ?? this.telemetryConsentAtUtc,
    authUid: authUid ?? this.authUid,
    privacyConsentAtUtc: privacyConsentAtUtc,
    deletionRequestedAtUtc:
        deletionRequestedAtUtc ?? this.deletionRequestedAtUtc,
    name: name ?? this.name,
    email: email,
    phone: phone ?? this.phone,
    passwordSalt: passwordSalt ?? this.passwordSalt,
    passwordHash: passwordHash ?? this.passwordHash,
    role: role ?? this.role,
    status: status ?? this.status,
    collegeId: collegeId ?? this.collegeId,
    driverId: driverId ?? this.driverId,
    rejectionReason: clearRejectionReason
        ? null
        : (rejectionReason ?? this.rejectionReason),
    reviewedBy: clearReview ? null : (reviewedBy ?? this.reviewedBy),
    reviewedAtUtc: clearReview ? null : (reviewedAtUtc ?? this.reviewedAtUtc),
    createdAtUtc: createdAtUtc,
    updatedAtUtc: updatedAtUtc ?? this.updatedAtUtc,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'email': email,
    'phone': phone,
    'passwordSalt': passwordSalt,
    'passwordHash': passwordHash,
    'role': role.name,
    'status': status.name,
    'collegeId': collegeId,
    'driverId': driverId,
    'rejectionReason': rejectionReason,
    'reviewedBy': reviewedBy,
    'reviewedAtUtc': reviewedAtUtc == null ? null : _dateToJson(reviewedAtUtc!),
    'createdAtUtc': _dateToJson(createdAtUtc),
    'updatedAtUtc': _dateToJson(updatedAtUtc),
    if (authUid != null) 'authUid': authUid,
    if (privacyConsentAtUtc != null)
      'privacyConsentAtUtc': _dateToJson(privacyConsentAtUtc!),
    if (deletionRequestedAtUtc != null)
      'deletionRequestedAtUtc': _dateToJson(deletionRequestedAtUtc!),
    if (anonymizedAtUtc != null)
      'anonymizedAtUtc': _dateToJson(anonymizedAtUtc!),
    if (mustChangePassword) 'mustChangePassword': true,
    'telemetryAllowed': telemetryAllowed,
    if (telemetryConsentAtUtc != null)
      'telemetryConsentAtUtc': _dateToJson(telemetryConsentAtUtc!),
  };

  factory UserAccount.fromJson(Map<String, Object?> json) => UserAccount(
    id: json['id']! as String,
    authUid: json['authUid'] as String?,
    privacyConsentAtUtc: json['privacyConsentAtUtc'] == null
        ? null
        : _dateFromJson(json['privacyConsentAtUtc']),
    deletionRequestedAtUtc: json['deletionRequestedAtUtc'] == null
        ? null
        : _dateFromJson(json['deletionRequestedAtUtc']),
    anonymizedAtUtc: json['anonymizedAtUtc'] == null
        ? null
        : _dateFromJson(json['anonymizedAtUtc']),
    mustChangePassword: json['mustChangePassword'] == true,
    telemetryAllowed: json['telemetryAllowed'] == true,
    telemetryConsentAtUtc: json['telemetryConsentAtUtc'] == null
        ? null
        : _dateFromJson(json['telemetryConsentAtUtc']),
    name: json['name']! as String,
    email: json['email']! as String,
    phone: json['phone']! as String,
    passwordSalt: json['passwordSalt']! as String,
    passwordHash: json['passwordHash']! as String,
    role: UserRole.values.byName(json['role']! as String),
    status: AccountStatus.values.byName(json['status']! as String),
    collegeId: json['collegeId'] as String?,
    driverId: json['driverId'] as String?,
    rejectionReason: json['rejectionReason'] as String?,
    reviewedBy: json['reviewedBy'] as String?,
    reviewedAtUtc: json['reviewedAtUtc'] == null
        ? null
        : _dateFromJson(json['reviewedAtUtc']),
    createdAtUtc: _dateFromJson(json['createdAtUtc']),
    updatedAtUtc: _dateFromJson(json['updatedAtUtc']),
  );
}

class StudentDocument {
  StudentDocument({
    required this.id,
    required this.ownerId,
    required this.type,
    required this.fileName,
    required this.mimeType,
    required this.sizeBytes,
    required this.uploadedAtUtc,
    this.status = DocumentStatus.pending,
    this.reviewNote,
  });

  final String id;
  final String ownerId;
  final DocumentType type;
  final String fileName;
  final String mimeType;
  final int sizeBytes;
  final DateTime uploadedAtUtc;
  final DocumentStatus status;
  final String? reviewNote;

  StudentDocument copyWith({DocumentStatus? status, String? reviewNote}) =>
      StudentDocument(
        id: id,
        ownerId: ownerId,
        type: type,
        fileName: fileName,
        mimeType: mimeType,
        sizeBytes: sizeBytes,
        uploadedAtUtc: uploadedAtUtc,
        status: status ?? this.status,
        reviewNote: reviewNote ?? this.reviewNote,
      );

  Map<String, Object?> toJson() => {
    'id': id,
    'ownerId': ownerId,
    'type': type.name,
    'fileName': fileName,
    'mimeType': mimeType,
    'sizeBytes': sizeBytes,
    'uploadedAtUtc': _dateToJson(uploadedAtUtc),
    'status': status.name,
    'reviewNote': reviewNote,
  };

  factory StudentDocument.fromJson(Map<String, Object?> json) =>
      StudentDocument(
        id: json['id']! as String,
        ownerId: json['ownerId']! as String,
        type: DocumentType.values.byName(json['type']! as String),
        fileName: json['fileName']! as String,
        mimeType: json['mimeType']! as String,
        sizeBytes: json['sizeBytes']! as int,
        uploadedAtUtc: _dateFromJson(json['uploadedAtUtc']),
        status: DocumentStatus.values.byName(json['status']! as String),
        reviewNote: json['reviewNote'] as String?,
      );
}

class Confirmation {
  Confirmation({
    required this.id,
    required this.tripId,
    required this.studentId,
    required this.status,
    required this.createdAtUtc,
    required this.updatedAtUtc,
    this.cancelledAtUtc,
    this.walkIn = false,
  });

  final String id;
  final String tripId;
  final String studentId;
  final ConfirmationStatus status;
  final DateTime createdAtUtc;
  final DateTime updatedAtUtc;
  final DateTime? cancelledAtUtc;

  /// Embarcou sem ter confirmado: incluído pelo motorista durante a chamada.
  final bool walkIn;

  Confirmation copyWith({
    ConfirmationStatus? status,
    DateTime? updatedAtUtc,
    DateTime? cancelledAtUtc,
  }) => Confirmation(
    id: id,
    tripId: tripId,
    studentId: studentId,
    status: status ?? this.status,
    createdAtUtc: createdAtUtc,
    updatedAtUtc: updatedAtUtc ?? this.updatedAtUtc,
    cancelledAtUtc: cancelledAtUtc ?? this.cancelledAtUtc,
    walkIn: walkIn,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'tripId': tripId,
    'studentId': studentId,
    'status': status.name,
    if (walkIn) 'walkIn': true,
    'createdAtUtc': _dateToJson(createdAtUtc),
    'updatedAtUtc': _dateToJson(updatedAtUtc),
    'cancelledAtUtc': cancelledAtUtc == null
        ? null
        : _dateToJson(cancelledAtUtc!),
  };

  factory Confirmation.fromJson(Map<String, Object?> json) => Confirmation(
    id: json['id']! as String,
    tripId: json['tripId']! as String,
    studentId: json['studentId']! as String,
    status: ConfirmationStatus.values.byName(json['status']! as String),
    createdAtUtc: _dateFromJson(json['createdAtUtc']),
    updatedAtUtc: _dateFromJson(json['updatedAtUtc']),
    cancelledAtUtc: json['cancelledAtUtc'] == null
        ? null
        : _dateFromJson(json['cancelledAtUtc']),
    walkIn: json['walkIn'] == true,
  );
}

class Attendance {
  Attendance({
    required this.id,
    required this.tripId,
    required this.studentId,
    required this.status,
    required this.updatedAtUtc,
    required this.updatedBy,
    this.note,
  });

  final String id;
  final String tripId;
  final String studentId;
  final AttendanceStatus status;
  final DateTime updatedAtUtc;
  final String updatedBy;
  final String? note;

  Attendance copyWith({
    AttendanceStatus? status,
    DateTime? updatedAtUtc,
    String? updatedBy,
    String? note,
  }) => Attendance(
    id: id,
    tripId: tripId,
    studentId: studentId,
    status: status ?? this.status,
    updatedAtUtc: updatedAtUtc ?? this.updatedAtUtc,
    updatedBy: updatedBy ?? this.updatedBy,
    note: note ?? this.note,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'tripId': tripId,
    'studentId': studentId,
    'status': status.name,
    'updatedAtUtc': _dateToJson(updatedAtUtc),
    'updatedBy': updatedBy,
    'note': note,
  };

  factory Attendance.fromJson(Map<String, Object?> json) => Attendance(
    id: json['id']! as String,
    tripId: json['tripId']! as String,
    studentId: json['studentId']! as String,
    status: AttendanceStatus.values.byName(json['status']! as String),
    updatedAtUtc: _dateFromJson(json['updatedAtUtc']),
    updatedBy: json['updatedBy']! as String,
    note: json['note'] as String?,
  );
}

class RollCall {
  RollCall({
    required this.id,
    required this.tripId,
    required this.status,
    this.openedAtUtc,
    this.openedBy,
    this.closedAtUtc,
    this.closedBy,
  });

  final String id;
  final String tripId;
  final RollCallStatus status;
  final DateTime? openedAtUtc;
  final String? openedBy;
  final DateTime? closedAtUtc;
  final String? closedBy;

  RollCall copyWith({
    RollCallStatus? status,
    DateTime? openedAtUtc,
    String? openedBy,
    DateTime? closedAtUtc,
    String? closedBy,
  }) => RollCall(
    id: id,
    tripId: tripId,
    status: status ?? this.status,
    openedAtUtc: openedAtUtc ?? this.openedAtUtc,
    openedBy: openedBy ?? this.openedBy,
    closedAtUtc: closedAtUtc ?? this.closedAtUtc,
    closedBy: closedBy ?? this.closedBy,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'tripId': tripId,
    'status': status.name,
    'openedAtUtc': openedAtUtc == null ? null : _dateToJson(openedAtUtc!),
    'openedBy': openedBy,
    'closedAtUtc': closedAtUtc == null ? null : _dateToJson(closedAtUtc!),
    'closedBy': closedBy,
  };

  factory RollCall.fromJson(Map<String, Object?> json) => RollCall(
    id: json['id']! as String,
    tripId: json['tripId']! as String,
    status: RollCallStatus.values.byName(json['status']! as String),
    openedAtUtc: json['openedAtUtc'] == null
        ? null
        : _dateFromJson(json['openedAtUtc']),
    openedBy: json['openedBy'] as String?,
    closedAtUtc: json['closedAtUtc'] == null
        ? null
        : _dateFromJson(json['closedAtUtc']),
    closedBy: json['closedBy'] as String?,
  );
}

class Notice {
  Notice({
    required this.id,
    required this.title,
    required this.body,
    required this.authorId,
    required this.publishedAtUtc,
    this.audience = NoticeAudience.all,
    this.collegeId,
    this.active = true,
  });

  final String id;
  final String title;
  final String body;
  final String authorId;
  final DateTime publishedAtUtc;
  final NoticeAudience audience;
  final String? collegeId;
  final bool active;

  Notice copyWith({
    String? title,
    String? body,
    NoticeAudience? audience,
    String? collegeId,
    bool? active,
  }) => Notice(
    id: id,
    title: title ?? this.title,
    body: body ?? this.body,
    authorId: authorId,
    publishedAtUtc: publishedAtUtc,
    audience: audience ?? this.audience,
    collegeId: collegeId ?? this.collegeId,
    active: active ?? this.active,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'body': body,
    'authorId': authorId,
    'publishedAtUtc': _dateToJson(publishedAtUtc),
    'audience': audience.name,
    'collegeId': collegeId,
    'active': active,
  };

  factory Notice.fromJson(Map<String, Object?> json) => Notice(
    id: json['id']! as String,
    title: json['title']! as String,
    body: json['body']! as String,
    authorId: json['authorId']! as String,
    publishedAtUtc: _dateFromJson(json['publishedAtUtc']),
    audience: NoticeAudience.values.byName(json['audience']! as String),
    collegeId: json['collegeId'] as String?,
    active: json['active'] as bool? ?? true,
  );
}

class AuditEntry {
  AuditEntry({
    required this.id,
    required this.actorId,
    required this.actorName,
    required this.action,
    required this.entity,
    required this.entityId,
    required this.atUtc,
    this.details,
    this.serverAtUtc,
  });

  /// Hora em que o servidor gravou o registro (Firestore). No armazenamento
  /// local, vale [atUtc].
  final DateTime? serverAtUtc;

  /// Hora oficial do registro: a do servidor, quando houver.
  DateTime get recordedAtUtc => serverAtUtc ?? atUtc;

  final String id;
  final String actorId;
  final String actorName;
  final String action;
  final String entity;
  final String entityId;
  final DateTime atUtc;
  final String? details;

  Map<String, Object?> toJson() => {
    'id': id,
    'actorId': actorId,
    'actorName': actorName,
    'action': action,
    'entity': entity,
    'entityId': entityId,
    'atUtc': _dateToJson(atUtc),
    'details': details,
  };

  factory AuditEntry.fromJson(Map<String, Object?> json) => AuditEntry(
    id: json['id']! as String,
    actorId: json['actorId']! as String,
    actorName: json['actorName']! as String,
    action: json['action']! as String,
    entity: json['entity']! as String,
    entityId: json['entityId']! as String,
    atUtc: _dateFromJson(json['atUtc']),
    details: json['details'] as String?,
    serverAtUtc: json['serverAtUtc'] == null
        ? null
        : _dateFromJson(json['serverAtUtc']),
  );
}

class AppData {
  AppData({
    required this.colleges,
    required this.buses,
    required this.drivers,
    required this.routes,
    required this.trips,
    required this.users,
    required this.documents,
    required this.confirmations,
    required this.attendances,
    required this.rollCalls,
    required this.notices,
    required this.audit,
    Map<String, String>? legacyDocumentContents,
  }) : legacyDocumentContents = legacyDocumentContents ?? {};

  /// Versão do formato salvo. Histórico:
  /// - 1: conteúdo dos documentos embutido e prazos convertidos com o fuso
  ///   do aparelho (3h de atraso em aparelhos no Brasil).
  /// - 2: documentos em [DocumentStore] e prazos em UTC corretos.
  static const schemaVersion = 3;

  /// Conteúdo (base64) de documentos lidos de um formato antigo, que ainda
  /// precisa ser movido para o [DocumentStore]. Não é salvo de volta.
  final Map<String, String> legacyDocumentContents;

  factory AppData.empty() => AppData(
    colleges: [],
    buses: [],
    drivers: [],
    routes: [],
    trips: [],
    users: [],
    documents: [],
    confirmations: [],
    attendances: [],
    rollCalls: [],
    notices: [],
    audit: [],
  );

  final List<College> colleges;
  final List<Bus> buses;
  final List<Driver> drivers;
  final List<BusRoute> routes;
  final List<Trip> trips;
  final List<UserAccount> users;
  final List<StudentDocument> documents;
  final List<Confirmation> confirmations;
  final List<Attendance> attendances;
  final List<RollCall> rollCalls;
  final List<Notice> notices;
  final List<AuditEntry> audit;

  Map<String, Object?> toJson() => {
    'version': schemaVersion,
    'colleges': colleges.map((item) => item.toJson()).toList(),
    'buses': buses.map((item) => item.toJson()).toList(),
    'drivers': drivers.map((item) => item.toJson()).toList(),
    'routes': routes.map((item) => item.toJson()).toList(),
    'trips': trips.map((item) => item.toJson()).toList(),
    'users': users.map((item) => item.toJson()).toList(),
    'documents': documents.map((item) => item.toJson()).toList(),
    'confirmations': confirmations.map((item) => item.toJson()).toList(),
    'attendances': attendances.map((item) => item.toJson()).toList(),
    'rollCalls': rollCalls.map((item) => item.toJson()).toList(),
    'notices': notices.map((item) => item.toJson()).toList(),
    'audit': audit.map((item) => item.toJson()).toList(),
  };

  String encode() => jsonEncode(toJson());

  /// Troca todo o conteúdo pelo de [other], mantendo as mesmas listas (o
  /// backend guarda a referência de [AppData]). Usado ao receber o estado
  /// gravado por outro aparelho e ao restaurar a demonstração.
  void replaceWith(AppData other) {
    void swap<T>(List<T> target, List<T> source) {
      final copy = List<T>.of(source);
      target
        ..clear()
        ..addAll(copy);
    }

    swap(colleges, other.colleges);
    swap(buses, other.buses);
    swap(drivers, other.drivers);
    swap(routes, other.routes);
    swap(trips, other.trips);
    swap(users, other.users);
    swap(documents, other.documents);
    swap(confirmations, other.confirmations);
    swap(attendances, other.attendances);
    swap(rollCalls, other.rollCalls);
    swap(notices, other.notices);
    swap(audit, other.audit);
  }

  factory AppData.fromJson(Map<String, Object?> json) {
    List<T> parse<T>(String key, T Function(Map<String, Object?>) build) =>
        (json[key] as List<Object?>? ?? const [])
            .map((item) => build(item! as Map<String, Object?>))
            .toList();
    List<T> canonical<T>(String key, T Function(Map<String, Object?>) build) =>
        (json[key] as List<Object?>? ?? const []).map((item) {
          final row = Map<String, Object?>.from(item! as Map);
          row['id'] = key == 'rollCalls'
              ? row['tripId']
              : '${row['tripId']}_${row['studentId']}';
          return build(row);
        }).toList();
    final version = json['version'] as int? ?? 1;
    final trips = parse('trips', Trip.fromJson);
    final legacyContents = <String, String>{};
    if (version < 2) {
      for (var i = 0; i < trips.length; i++) {
        trips[i] = trips[i].copyWith(
          boardingDeadlineUtc: fixLegacyBahiaInstant(
            trips[i].boardingDeadlineUtc,
          ),
        );
      }
      for (final item in json['documents'] as List<Object?>? ?? const []) {
        final doc = item! as Map<String, Object?>;
        final content = doc['contentBase64'] as String?;
        if (content != null) legacyContents[doc['id']! as String] = content;
      }
    }
    return AppData(
      legacyDocumentContents: legacyContents,
      colleges: parse('colleges', College.fromJson),
      buses: parse('buses', Bus.fromJson),
      drivers: parse('drivers', Driver.fromJson),
      routes: parse('routes', BusRoute.fromJson),
      trips: trips,
      users: parse('users', UserAccount.fromJson),
      documents: parse('documents', StudentDocument.fromJson),
      confirmations: canonical('confirmations', Confirmation.fromJson),
      attendances: canonical('attendances', Attendance.fromJson),
      rollCalls: canonical('rollCalls', RollCall.fromJson),
      notices: parse('notices', Notice.fromJson),
      audit: parse('audit', AuditEntry.fromJson),
    );
  }

  factory AppData.decode(String source) =>
      AppData.fromJson(jsonDecode(source) as Map<String, Object?>);
}
