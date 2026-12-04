import 'dart:async';

import 'document_store.dart';
import 'domain_models.dart';
import 'models.dart';
import 'store.dart';

export 'domain_models.dart';

/// Contrato do domínio consumido pela apresentação e pelo controlador.
/// A implementação coordena regras, consultas e persistência por adaptadores;
/// quem a consome não precisa conhecer LocalBackend ou um SDK Firebase.
abstract interface class TransportRepository {
  AppData get data;

  LocalStore get store;

  Clock get clock;

  bool get requireDocuments;

  bool get requirePrivacyConsent;

  DocumentStore get documentStore;

  Stream<void> get changes;

  Stream<Object> get persistErrors;

  Future<void> reloadFromStore();

  Future<void> dispose();

  bool get hasPendingFiles;

  Future<void> retryPersistence();

  Future<void> flush({bool throwOnError = false});

  UserAccount bootstrapFirstAdmin({
    required String email,
    required String authUid,
  });

  UserAccount authenticate(String email, String password);

  void changePassword({
    required String userId,
    required String currentPassword,
    required String newPassword,
  });

  void markPasswordChanged(String userId);

  List<StudentFrequencyRow> studentFrequency({
    required String adminId,
    required String fromDate,
    required String toDate,
    String? collegeId,
  });

  UserAccount accountForEmail(String email);

  Future<void> resetDemo(String adminId);

  UserAccount requireAdmin(String userId);

  UserAccount requireApprovedStudent(String userId);

  UserAccount registerStudent({
    required String name,
    required String email,
    required String phone,
    required String password,
    required String collegeId,
    required List<PickedDocument> documents,
    bool dryRun = false,
    bool privacyConsent = false,
    String? authUid,
  });

  void updateStudentRegistration({
    required String studentId,
    required String name,
    required String phone,
    required String collegeId,
    List<PickedDocument> documents = const [],
  });

  void updateContact({
    required String userId,
    required String name,
    required String phone,
  });

  void requestDataDeletion(String userId);

  List<UserAccount> deletionRequests(String adminId);

  UserAccount completeDataDeletion({
    required String adminId,
    required String userId,
  });

  UserAccount deleteOwnAccount(String userId);

  void setTelemetryConsent(String userId, bool allowed);

  List<StudentDocument> documentsFor({
    required String requesterId,
    required String studentId,
  });

  Future<List<int>> documentContent({
    required String requesterId,
    required String documentId,
  });

  List<UserAccount> pendingStudents(String adminId);

  List<UserAccount> reviewedStudents(String adminId);

  UserAccount reviewStudent({
    required String adminId,
    required String studentId,
    required bool approve,
    String? reason,
    Map<String, DocumentStatus> documentDecisions = const {},
    Map<String, String> documentNotes = const {},
  });

  List<Trip> eligibleTrips(String studentId);

  StudentTripStatus studentTripStatus({
    required String requesterId,
    required String tripId,
    required String studentId,
  });

  Confirmation confirmTrip({required String studentId, required String tripId});

  Confirmation? cancelConfirmation({
    required String studentId,
    required String tripId,
  });

  List<StudentHistoryEntry> studentHistory({
    required String requesterId,
    required String studentId,
  });

  List<Trip> driverTrips(String driverUserId);

  Trip tripForDriver({required String driverUserId, required String tripId});

  Driver tripDriverContact({
    required String requesterId,
    required String tripId,
  });

  List<BoardingEntry> boardingList({
    required String driverUserId,
    required String tripId,
  });

  List<({String id, String name})> walkInCandidates({
    required String driverUserId,
    required String tripId,
  });

  void addWalkIn({
    required String driverUserId,
    required String tripId,
    required String studentId,
  });

  void removeWalkIn({
    required String driverUserId,
    required String tripId,
    required String studentId,
  });

  RollCall openRollCall({required String driverUserId, required String tripId});

  void markAttendance({
    required String driverUserId,
    required String tripId,
    required String studentId,
    required AttendanceStatus status,
  });

  void closeRollCall({required String driverUserId, required String tripId});

  void adminCorrectAttendance({
    required String adminId,
    required String tripId,
    required String studentId,
    required AttendanceStatus status,
    required String reason,
  });

  College saveCollege({
    required String adminId,
    String? id,
    required String name,
    required String city,
    bool active = true,
  });

  Bus saveBus({
    required String adminId,
    String? id,
    required String plate,
    required String model,
    required int capacity,
    bool active = true,
  });

  Driver createDriver({
    required String adminId,
    required String name,
    required String phone,
    required String license,
    required String email,
    required String password,
    bool active = true,
    bool dryRun = false,
    String? authUid,
  });

  Driver saveDriver({
    required String adminId,
    required String driverId,
    required String name,
    required String phone,
    required String license,
    required bool active,
  });

  BusRoute saveRoute({
    required String adminId,
    String? id,
    required String name,
    required String origin,
    required String destination,
    required String collegeId,
    required List<Stop> stops,
    bool active = true,
  });

  Trip saveTrip({
    required String adminId,
    String? id,
    required String serviceDate,
    required TripDirection direction,
    required String routeId,
    required String departureTime,
    required String deadlineTime,
    required String busId,
    required String driverId,
    required int seatLimit,
    String? notes,
  });

  TripRepeatResult repeatTrip({
    required String adminId,
    required String tripId,
    required String fromDate,
    required String toDate,
    required Set<int> weekdays,
  });

  Trip cancelTrip({
    required String adminId,
    required String tripId,
    required String reason,
  });

  Notice publishNotice({
    required String adminId,
    required String title,
    required String body,
    required NoticeAudience audience,
    String? collegeId,
  });

  Notice updateNotice({
    required String adminId,
    required String noticeId,
    required String title,
    required String body,
    required NoticeAudience audience,
    String? collegeId,
    bool active = true,
  });

  List<Notice> noticesFor(UserAccount user);

  List<AuditEntry> auditEntries(String adminId);

  DashboardStats dashboardStats(String adminId);

  List<StudentHistoryEntry> tripReport({
    required String adminId,
    required String tripId,
  });

  TripInfo tripInfo({required String requesterId, required String tripId});

  AdminCatalog adminCatalog(String adminId);

  List<College> publicColleges();

  College? ownCollege(String userId);

  Driver? ownDriverProfile(String userId);

  Map<String, String> noticeAuthorNames(UserAccount user);

  List<UserAccount> demoAccounts();

  void recordSession(String userId, {required bool signIn});
}
