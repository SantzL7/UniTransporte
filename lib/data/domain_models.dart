import 'models.dart';
import 'store.dart';

/// Validação compartilhada pelo domínio e pelos fluxos do provedor de acesso.
abstract final class PasswordPolicy {
  static void validateNewPassword(String password) {
    if (password.length < 6) {
      throw const AppException(
        'A nova senha deve ter pelo menos 6 caracteres.',
        code: 'validation',
      );
    }
  }
}

class PickedDocument {
  const PickedDocument({
    required this.type,
    required this.fileName,
    required this.mimeType,
    required this.bytes,
  });

  final DocumentType type;
  final String fileName;
  final String mimeType;
  final List<int> bytes;

  int get sizeBytes => bytes.length;
}

class BoardingEntry {
  const BoardingEntry({
    required this.studentId,
    required this.name,
    required this.confirmedAtUtc,
    required this.attendanceStatus,
    this.attendanceUpdatedAtUtc,
    this.attendanceNote,
    this.walkIn = false,
  });

  /// Embarcou sem ter confirmado (incluído pelo motorista na chamada).
  final bool walkIn;
  final String studentId;
  final String name;
  final DateTime confirmedAtUtc;
  final AttendanceStatus attendanceStatus;
  final DateTime? attendanceUpdatedAtUtc;
  final String? attendanceNote;
}

class DashboardStats {
  const DashboardStats({
    required this.totalStudents,
    required this.pendingStudents,
    required this.approvedStudents,
    required this.confirmedOutbound,
    required this.confirmedInbound,
    required this.presentToday,
    required this.absentToday,
  });

  final int totalStudents;
  final int pendingStudents;
  final int approvedStudents;
  final int confirmedOutbound;
  final int confirmedInbound;
  final int presentToday;
  final int absentToday;
}

class StudentTripStatus {
  const StudentTripStatus({
    required this.confirmation,
    required this.attendance,
  });

  final Confirmation? confirmation;
  final Attendance? attendance;

  bool get isConfirmed => confirmation?.status == ConfirmationStatus.confirmed;
}

class TripInfo {
  const TripInfo({
    required this.trip,
    required this.route,
    required this.bus,
    required this.college,
    required this.driver,
    required this.confirmedCount,
    required this.rollCall,
  });

  final Trip trip;
  final BusRoute? route;
  final Bus? bus;
  final College? college;
  final Driver? driver;
  final int confirmedCount;
  final RollCall? rollCall;
}

class AdminCatalog {
  const AdminCatalog({
    required this.colleges,
    required this.buses,
    required this.drivers,
    required this.routes,
    required this.trips,
    required this.users,
    required this.notices,
  });

  final List<College> colleges;
  final List<Bus> buses;
  final List<Driver> drivers;
  final List<BusRoute> routes;
  final List<Trip> trips;
  final List<UserAccount> users;
  final List<Notice> notices;
}

class StudentFrequencyRow {
  StudentFrequencyRow({
    required this.studentId,
    required this.name,
    required this.collegeName,
  });

  final String studentId;
  final String name;
  final String collegeName;

  /// Viagens confirmadas pelo próprio estudante.
  int confirmed = 0;
  int present = 0;

  /// Faltas depois de confirmar.
  int absent = 0;

  /// Confirmadas ainda sem conferência (viagem futura ou chamada aberta).
  int notChecked = 0;

  /// Embarques sem confirmação.
  int walkIns = 0;

  /// Faltas sobre as viagens conferidas, de 0 a 100.
  int get absenceRate {
    final checked = present + absent;
    return checked == 0 ? 0 : (absent * 100 / checked).round();
  }
}

class TripRepeatResult {
  const TripRepeatResult({required this.created, required this.skipped});

  final List<Trip> created;

  /// Datas não criadas, com o motivo (conflito, já existente, prazo...).
  final List<String> skipped;
}

class StudentHistoryEntry {
  const StudentHistoryEntry({
    required this.trip,
    required this.confirmation,
    this.attendance,
    this.routeName,
  });

  final Trip trip;
  final Confirmation confirmation;
  final Attendance? attendance;

  /// Nome da rota no momento da consulta (o histórico não exige acesso
  /// atual à viagem, que pode ser de outra faculdade ou estar cancelada).
  final String? routeName;
}
