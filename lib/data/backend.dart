import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../core/config.dart';
import '../core/format.dart';
import 'document_store.dart';
import 'models.dart';
import 'seed.dart';
import 'store.dart';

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

/// "Backend" local que concentra autenticação, autorização e regras de negócio.
/// A interface nunca altera os dados diretamente: todas as mutações passam por
/// aqui, o que permite testar as permissões sem depender do Flutter.
class LocalBackend {
  LocalBackend({
    required this.data,
    required this.store,
    required this.clock,
    DocumentStore? documentStore,
    this.requireDocuments = true,
    this.requirePrivacyConsent = false,
  }) : documentStore = documentStore ?? MemoryDocumentStore() {
    _remoteSubscription = store.remoteChanges.listen(_applyRemote);
  }

  final AppData data;
  final LocalStore store;
  final Clock clock;

  /// Exige os três comprovantes no cadastro. No piloto com alunos reais os
  /// comprovantes ficam desligados (minimização de dados, LGPD).
  final bool requireDocuments;

  /// Exige o aceite do termo de uso e privacidade no cadastro.
  final bool requirePrivacyConsent;

  /// Versão do termo de uso e privacidade aceito no cadastro.
  static const privacyTermsVersion = '2026-12';

  /// Conteúdo privado dos comprovantes (fora do estado principal).
  final DocumentStore documentStore;
  int _sequence = 0;

  static final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  String _newId(String prefix) =>
      '$prefix-${clock.nowUtc().microsecondsSinceEpoch}-${_sequence++}';

  final StreamController<void> _changes = StreamController.broadcast();
  final StreamController<Object> _persistErrors = StreamController.broadcast();
  StreamSubscription<String>? _remoteSubscription;

  /// Emite quando outro aparelho altera os dados (tempo real).
  Stream<void> get changes => _changes.stream;

  /// Emite quando uma gravação falha (sem conexão, permissão, espaço).
  Stream<Object> get persistErrors => _persistErrors.stream;

  void _applyRemote(String json) {
    try {
      data.replaceWith(AppData.decode(json));
      _changes.add(null);
    } on Object catch (error) {
      _persistErrors.add(error);
    }
  }

  /// Recarrega o estado do banco: depois do login (banco completo) e depois
  /// de sair (no Firebase, só o catálogo público fica na memória).
  Future<void> reloadFromStore() async {
    final json = await store.load();
    if (json == null) return;
    data.replaceWith(AppData.decode(json));
    _changes.add(null);
  }

  Future<void> dispose() async {
    await _remoteSubscription?.cancel();
    await _changes.close();
    await _persistErrors.close();
  }

  Future<void> _lastSave = Future.value();
  Object? _lastSaveError;

  void _persist() {
    final previous = _lastSave;
    // Gravações em ordem: a próxima só começa depois da anterior.
    final next = previous.then((_) => store.save(data.encode()));
    _lastSave = next.then(
      (_) => _lastSaveError = null,
      onError: (Object error) => _lastSaveError = error,
    );
    _report(next);
  }

  /// Espera as gravações pendentes chegarem ao servidor. Com
  /// [throwOnError], falha se a última gravação foi recusada.
  Future<void> flush({bool throwOnError = false}) async {
    await _lastSave;
    final error = _lastSaveError;
    if (throwOnError && error != null) {
      throw error is AppException
          ? error
          : const AppException(
              'Não foi possível concluir no servidor. Tente de novo.',
              code: 'unavailable',
            );
    }
  }

  /// Primeiro administrador de um banco vazio (projeto real do piloto). A
  /// conta já existe no provedor de identidade; aqui nasce o cadastro.
  UserAccount bootstrapFirstAdmin({
    required String email,
    required String authUid,
  }) {
    if (data.users.any((user) => user.role == UserRole.admin)) {
      throw const AppException(
        'O sistema já tem administração cadastrada.',
        code: 'forbidden',
      );
    }
    final now = clock.nowUtc();
    final admin = UserAccount(
      id: _newId('user'),
      name: 'Administração',
      email: email.trim().toLowerCase(),
      phone: '',
      passwordSalt: '',
      passwordHash: '',
      role: UserRole.admin,
      status: AccountStatus.approved,
      createdAtUtc: now,
      updatedAtUtc: now,
      authUid: authUid,
    );
    data.users.add(admin);
    _audit(
      actor: admin,
      action: 'Iniciar sistema',
      entity: 'usuario',
      entityId: admin.id,
      details: 'Primeiro administrador do piloto.',
    );
    _persist();
    return admin;
  }

  void _report(Future<void> future) {
    unawaited(
      future.catchError((Object error) {
        if (!_persistErrors.isClosed) _persistErrors.add(error);
      }),
    );
  }

  static String newSalt() {
    final random = Random.secure();
    return base64UrlEncode(List<int>.generate(16, (_) => random.nextInt(256)));
  }

  static String hashPassword(String password, String salt) =>
      sha256.convert(utf8.encode('$salt::$password')).toString();

  // ---------------------------------------------------------------------------
  // Autenticação e cadastro
  // ---------------------------------------------------------------------------

  UserAccount authenticate(String email, String password) {
    final normalized = email.trim().toLowerCase();
    final matches = data.users.where((user) => user.email == normalized);
    if (matches.isEmpty) {
      throw const AppException('E-mail ou senha inválidos.', code: 'auth');
    }
    final user = matches.first;
    if (hashPassword(password, user.passwordSalt) != user.passwordHash) {
      throw const AppException('E-mail ou senha inválidos.', code: 'auth');
    }
    return user;
  }

  /// Troca de senha no armazenamento local. No Firebase, quem troca é o
  /// Firebase Auth (o hash local não é usado).
  void changePassword({
    required String userId,
    required String currentPassword,
    required String newPassword,
  }) {
    final user = _userById(userId);
    if (hashPassword(currentPassword, user.passwordSalt) != user.passwordHash) {
      throw const AppException('Senha atual incorreta.', code: 'auth');
    }
    validateNewPassword(newPassword);
    final salt = newSalt();
    _replaceUser(
      user.copyWith(
        passwordSalt: salt,
        passwordHash: hashPassword(newPassword, salt),
        updatedAtUtc: clock.nowUtc(),
        mustChangePassword: false,
      ),
    );
    _log(user, 'Trocar senha', 'usuario', user.id);
    _persist();
  }

  /// Senha trocada no provedor de identidade (Firebase Auth): libera o
  /// acesso de quem precisava trocar a senha inicial.
  void markPasswordChanged(String userId) {
    final user = _userById(userId);
    if (!user.mustChangePassword) return;
    _replaceUser(
      user.copyWith(mustChangePassword: false, updatedAtUtc: clock.nowUtc()),
    );
    _log(user, 'Trocar senha', 'usuario', user.id);
    _persist();
  }

  static void validateNewPassword(String password) {
    if (password.length < 6) {
      throw const AppException(
        'A nova senha deve ter pelo menos 6 caracteres.',
        code: 'validation',
      );
    }
  }

  /// Frequência por estudante no período (datas de serviço, inclusive):
  /// quantas viagens confirmou, em quantas embarcou, quantas faltou depois
  /// de confirmar e quantas vezes embarcou sem confirmar. Viagens canceladas
  /// não contam. Ordena por faltas, as maiores primeiro.
  List<StudentFrequencyRow> studentFrequency({
    required String adminId,
    required String fromDate,
    required String toDate,
    String? collegeId,
  }) {
    requireAdmin(adminId);
    if (toDate.compareTo(fromDate) < 0) {
      throw const AppException(
        'A data final deve ser depois da inicial.',
        code: 'validation',
      );
    }
    final trips = {
      for (final trip in data.trips)
        if (trip.status != TripStatus.cancelled &&
            trip.serviceDate.compareTo(fromDate) >= 0 &&
            trip.serviceDate.compareTo(toDate) <= 0 &&
            (collegeId == null || trip.collegeId == collegeId))
          trip.id: trip,
    };
    final rows = <String, StudentFrequencyRow>{};
    for (final student in data.users) {
      if (student.role != UserRole.student ||
          student.status != AccountStatus.approved ||
          (collegeId != null && student.collegeId != collegeId)) {
        continue;
      }
      rows[student.id] = StudentFrequencyRow(
        studentId: student.id,
        name: student.name,
        collegeName: _collegeName(student.collegeId),
      );
    }
    for (final confirmation in data.confirmations) {
      final trip = trips[confirmation.tripId];
      final row = rows[confirmation.studentId];
      if (trip == null ||
          row == null ||
          confirmation.status != ConfirmationStatus.confirmed) {
        continue;
      }
      final status =
          _attendanceFor(trip.id, confirmation.studentId)?.status ??
          AttendanceStatus.notChecked;
      if (confirmation.walkIn) {
        row.walkIns++;
      } else {
        row.confirmed++;
      }
      switch (status) {
        case AttendanceStatus.present:
          row.present++;
        case AttendanceStatus.absent:
          row.absent++;
        case AttendanceStatus.notChecked:
          row.notChecked++;
      }
    }
    final result = rows.values.toList()
      ..sort((a, b) {
        final byAbsent = b.absent.compareTo(a.absent);
        if (byAbsent != 0) return byAbsent;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return result;
  }

  String _collegeName(String? collegeId) {
    for (final college in data.colleges) {
      if (college.id == collegeId) return college.name;
    }
    return '—';
  }

  /// Conta já autenticada por um provedor externo (Firebase Auth): a senha
  /// foi validada lá, aqui só se localiza o perfil pelo e-mail.
  UserAccount accountForEmail(String email) {
    final normalized = email.trim().toLowerCase();
    for (final user in data.users) {
      if (user.email == normalized) return user;
    }
    throw const AppException(
      'Conta autenticada, mas sem cadastro no UniTransporte.',
      code: 'not-found',
    );
  }

  /// Recria os dados fictícios (viagens de hoje pelo relógio atual). Só o
  /// administrador, e só no modo demonstração.
  Future<void> resetDemo(String adminId) async {
    requireAdmin(adminId);
    if (!demoMode) {
      throw const AppException(
        'Disponível apenas no modo demonstração.',
        code: 'forbidden',
      );
    }
    final seed = buildSeed(clock.nowUtc());
    // Mantém o vínculo com as contas do Firebase Auth (mesmos e-mails).
    final uids = {
      for (final user in data.users)
        if (user.authUid != null) user.email: user.authUid!,
    };
    for (var i = 0; i < seed.users.length; i++) {
      final uid = uids[seed.users[i].email];
      if (uid != null) seed.users[i] = seed.users[i].copyWith(authUid: uid);
    }
    await storeSeedDocuments(seed, documentStore);
    // A auditoria não se apaga: os registros anteriores continuam.
    final history = List<AuditEntry>.of(data.audit);
    data.replaceWith(seed);
    final seedIds = {for (final entry in data.audit) entry.id};
    data.audit.insertAll(
      0,
      history.where((entry) => !seedIds.contains(entry.id)),
    );
    _audit(
      actor: _userById(adminId),
      action: 'Restaurar demonstração',
      entity: 'sistema',
      entityId: 'demo',
    );
    await store.save(data.encode());
  }

  UserAccount _userById(String id) {
    for (final user in data.users) {
      if (user.id == id) return user;
    }
    throw const AppException('Usuário não encontrado.', code: 'not-found');
  }

  bool _isActiveAdmin(UserAccount user) =>
      user.role == UserRole.admin && user.status == AccountStatus.approved;

  UserAccount requireAdmin(String userId) {
    final user = _userById(userId);
    if (user.role != UserRole.admin || user.status != AccountStatus.approved) {
      throw const AppException(
        'Ação restrita à administração.',
        code: 'forbidden',
      );
    }
    return user;
  }

  UserAccount requireApprovedStudent(String userId) {
    final user = _userById(userId);
    if (user.role != UserRole.student) {
      throw const AppException(
        'Ação exclusiva de estudantes.',
        code: 'forbidden',
      );
    }
    if (user.status != AccountStatus.approved) {
      throw const AppException(
        'Seu cadastro ainda não foi aprovado.',
        code: 'account-pending',
      );
    }
    if (user.collegeId == null) {
      throw const AppException(
        'Cadastro sem faculdade vinculada.',
        code: 'invalid-account',
      );
    }
    return user;
  }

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
  }) {
    final cleanName = name.trim();
    if (requirePrivacyConsent && !privacyConsent) {
      throw const AppException(
        'Leia e aceite o termo de uso e privacidade para continuar.',
        code: 'consent-required',
      );
    }
    final cleanEmail = email.trim().toLowerCase();
    final cleanPhone = phone.trim();

    if (cleanName.length < 3) {
      throw const AppException('Informe o nome completo.', code: 'validation');
    }
    if (!_emailPattern.hasMatch(cleanEmail)) {
      throw const AppException('Informe um e-mail válido.', code: 'validation');
    }
    if (cleanPhone.replaceAll(RegExp(r'\D'), '').length < 10) {
      throw const AppException(
        'Informe um telefone com DDD.',
        code: 'validation',
      );
    }
    if (password.length < 6) {
      throw const AppException(
        'A senha deve ter pelo menos 6 caracteres.',
        code: 'validation',
      );
    }
    if (data.users.any((user) => user.email == cleanEmail)) {
      throw const AppException(
        'Já existe uma conta com este e-mail.',
        code: 'email-in-use',
      );
    }
    final college = _college(collegeId);
    if (!college.active) {
      throw const AppException(
        'Faculdade indisponível para cadastro.',
        code: 'validation',
      );
    }
    final presentTypes = documents.map((doc) => doc.type).toSet();
    for (final type in DocumentType.values) {
      if (requireDocuments && !presentTypes.contains(type)) {
        throw AppException(
          'Envie o documento: ${type.label}.',
          code: 'missing-document',
        );
      }
    }
    documents.forEach(_validateDocument);

    final now = clock.nowUtc();
    final salt = newSalt();
    final student = UserAccount(
      id: _newId('user'),
      name: cleanName,
      email: cleanEmail,
      phone: cleanPhone,
      passwordSalt: salt,
      passwordHash: hashPassword(password, salt),
      role: UserRole.student,
      status: AccountStatus.pending,
      collegeId: collegeId,
      createdAtUtc: now,
      updatedAtUtc: now,
      authUid: authUid,
      privacyConsentAtUtc: privacyConsent ? now : null,
    );
    // `dryRun`: só valida (usado antes de criar a conta no Firebase Auth).
    if (dryRun) return student;
    data.users.add(student);
    for (final picked in documents) {
      _storeDocument(ownerId: student.id, picked: picked, now: now);
    }
    _log(
      student,
      'Solicitar cadastro',
      'usuario',
      student.id,
      privacyConsent
          ? 'Termo de uso aceito (versão $privacyTermsVersion).'
          : null,
    );
    _persist();
    return student;
  }

  void _validateDocument(PickedDocument picked) {
    if (picked.bytes.isEmpty) {
      throw AppException(
        'O arquivo de ${picked.type.label} está vazio.',
        code: 'validation',
      );
    }
    if (picked.sizeBytes > 2 * 1024 * 1024) {
      throw AppException(
        'O arquivo de ${picked.type.label} excede 2 MB.',
        code: 'validation',
      );
    }
  }

  void _storeDocument({
    required String ownerId,
    required PickedDocument picked,
    required DateTime now,
  }) {
    final id = _newId('doc');
    data.documents.add(
      StudentDocument(
        id: id,
        ownerId: ownerId,
        type: picked.type,
        fileName: picked.fileName,
        mimeType: picked.mimeType,
        sizeBytes: picked.sizeBytes,
        uploadedAtUtc: now,
      ),
    );
    _report(documentStore.put(id, picked.bytes));
  }

  /// Reenvio de cadastro após rejeição ou correção enquanto pendente.
  void updateStudentRegistration({
    required String studentId,
    required String name,
    required String phone,
    required String collegeId,
    List<PickedDocument> documents = const [],
  }) {
    final student = _userById(studentId);
    if (student.role != UserRole.student) {
      throw const AppException(
        'Apenas estudantes podem atualizar o cadastro.',
        code: 'forbidden',
      );
    }
    if (student.status == AccountStatus.approved) {
      throw const AppException(
        'Cadastro aprovado: altere apenas os dados de contato no perfil.',
        code: 'forbidden',
      );
    }
    if (name.trim().length < 3) {
      throw const AppException('Informe o nome completo.', code: 'validation');
    }
    if (phone.replaceAll(RegExp(r'\D'), '').length < 10) {
      throw const AppException(
        'Informe um telefone com DDD.',
        code: 'validation',
      );
    }
    _college(collegeId);

    // Valida tudo antes de alterar qualquer dado.
    documents.forEach(_validateDocument);
    final available = {
      ...data.documents
          .where((doc) => doc.ownerId == studentId)
          .map((doc) => doc.type),
      ...documents.map((doc) => doc.type),
    };
    for (final type in DocumentType.values) {
      if (!available.contains(type)) {
        throw AppException(
          'Envie o documento: ${type.label}.',
          code: 'missing-document',
        );
      }
    }

    final now = clock.nowUtc();
    for (final picked in documents) {
      final replaced = data.documents
          .where((doc) => doc.ownerId == studentId && doc.type == picked.type)
          .toList();
      for (final old in replaced) {
        data.documents.remove(old);
        ignoreFuture(documentStore.delete(old.id));
      }
      _storeDocument(ownerId: studentId, picked: picked, now: now);
    }

    _replaceUser(
      student.copyWith(
        name: name.trim(),
        phone: phone.trim(),
        collegeId: collegeId,
        status: student.status == AccountStatus.rejected
            ? AccountStatus.pending
            : student.status,
        clearRejectionReason: student.status == AccountStatus.rejected,
        clearReview: student.status == AccountStatus.rejected,
        updatedAtUtc: now,
      ),
    );
    _log(_userById(studentId), 'Reenviar cadastro', 'usuario', studentId);
    _persist();
  }

  void updateContact({
    required String userId,
    required String name,
    required String phone,
  }) {
    final user = _userById(userId);
    if (name.trim().length < 3) {
      throw const AppException('Informe o nome completo.', code: 'validation');
    }
    if (phone.replaceAll(RegExp(r'\D'), '').length < 10) {
      throw const AppException(
        'Informe um telefone com DDD.',
        code: 'validation',
      );
    }
    _replaceUser(
      user.copyWith(
        name: name.trim(),
        phone: phone.trim(),
        updatedAtUtc: clock.nowUtc(),
      ),
    );
    _log(user, 'Atualizar contato', 'usuario', user.id);
    _persist();
  }

  /// Pedido do titular para excluir os próprios dados (LGPD, art. 18). A
  /// administração vê o pedido e conclui a exclusão, preservando apenas o
  /// que a lei obriga a manter.
  void requestDataDeletion(String userId) {
    final user = _userById(userId);
    if (user.deletionRequestedAtUtc != null) return;
    _replaceUser(
      user.copyWith(
        deletionRequestedAtUtc: clock.nowUtc(),
        updatedAtUtc: clock.nowUtc(),
      ),
    );
    _log(user, 'Pedir exclusão dos dados', 'usuario', user.id);
    _persist();
  }

  /// Contas com pedido de exclusão de dados ainda não atendido.
  List<UserAccount> deletionRequests(String adminId) {
    requireAdmin(adminId);
    return data.users
        .where(
          (user) =>
              user.deletionRequestedAtUtc != null &&
              user.anonymizedAtUtc == null,
        )
        .toList();
  }

  /// Atende o pedido de exclusão (LGPD, art. 18, VI): apaga nome, e-mail,
  /// telefone, comprovantes e o vínculo com a conta de acesso. Confirmações
  /// e presenças continuam, ligadas a um cadastro anônimo, para não
  /// distorcer o histórico das viagens. A conta no provedor de identidade
  /// (Firebase Auth) é excluída à parte, no console.
  UserAccount completeDataDeletion({
    required String adminId,
    required String userId,
  }) {
    final admin = requireAdmin(adminId);
    if (userId == admin.id) {
      throw const AppException(
        'A administração não pode excluir o próprio cadastro por aqui.',
        code: 'forbidden',
      );
    }
    final anonymous = _anonymize(
      _userById(userId),
      reviewer: admin,
      reason: 'Dados pessoais excluídos a pedido do titular.',
    );
    _audit(
      actor: admin,
      action: 'Excluir dados pessoais',
      entity: 'usuario',
      entityId: userId,
      details: 'Pedido do titular atendido (LGPD). Histórico mantido anônimo.',
    );
    _persist();
    return anonymous;
  }

  /// O próprio estudante exclui a conta e os dados pessoais, o que também
  /// revoga o consentimento (LGPD, art. 8º, § 5º, e art. 18, VI e IX).
  UserAccount deleteOwnAccount(String userId) {
    final user = _userById(userId);
    if (user.role != UserRole.student) {
      throw const AppException(
        'Motoristas e administração pedem a exclusão à equipe do projeto.',
        code: 'forbidden',
      );
    }
    // Registrado antes de anonimizar, enquanto a conta ainda tem acesso.
    _log(
      user,
      'Excluir a própria conta',
      'usuario',
      user.id,
      'Consentimento revogado; dados pessoais apagados pelo titular.',
    );
    final anonymous = _anonymize(
      user,
      reviewer: user,
      reason: 'Conta excluída pelo titular.',
    );
    _persist();
    return anonymous;
  }

  /// Apaga nome, e-mail, telefone, consentimento, comprovantes e o vínculo
  /// com a conta de acesso. Confirmações e presenças continuam, ligadas ao
  /// cadastro anônimo.
  UserAccount _anonymize(
    UserAccount user, {
    required UserAccount reviewer,
    required String reason,
  }) {
    if (user.anonymizedAtUtc != null) {
      throw const AppException(
        'Os dados deste cadastro já foram excluídos.',
        code: 'invalid-state',
      );
    }
    final now = clock.nowUtc();
    final anonymous = UserAccount(
      id: user.id,
      name: 'Titular excluído',
      email: 'excluido-${user.id}@removido.invalid',
      phone: '',
      passwordSalt: '',
      passwordHash: '',
      role: user.role,
      status: AccountStatus.rejected,
      collegeId: user.collegeId,
      driverId: user.driverId,
      rejectionReason: reason,
      reviewedBy: reviewer.id,
      reviewedAtUtc: now,
      createdAtUtc: user.createdAtUtc,
      updatedAtUtc: now,
      deletionRequestedAtUtc: user.deletionRequestedAtUtc ?? now,
      anonymizedAtUtc: now,
    );
    _replaceUser(anonymous);
    final documents = data.documents
        .where((doc) => doc.ownerId == user.id)
        .toList();
    for (final doc in documents) {
      data.documents.remove(doc);
      _report(documentStore.delete(doc.id));
    }
    final driverId = user.driverId;
    if (driverId != null) {
      final index = data.drivers.indexWhere((item) => item.id == driverId);
      if (index >= 0) {
        data.drivers[index] = data.drivers[index].copyWith(
          name: 'Motorista excluído',
          phone: '',
          license: '',
          active: false,
        );
      }
    }
    return anonymous;
  }

  List<StudentDocument> documentsFor({
    required String requesterId,
    required String studentId,
  }) {
    final requester = _userById(requesterId);
    final isOwner = requesterId == studentId;
    if (!isOwner && requester.role != UserRole.admin) {
      throw const AppException(
        'Documentos disponíveis apenas para o titular e a revisão.',
        code: 'forbidden',
      );
    }
    return data.documents.where((doc) => doc.ownerId == studentId).toList()
      ..sort((a, b) => a.type.index.compareTo(b.type.index));
  }

  Future<List<int>> documentContent({
    required String requesterId,
    required String documentId,
  }) async {
    final doc = data.documents.firstWhere(
      (item) => item.id == documentId,
      orElse: () => throw const AppException(
        'Documento não encontrado.',
        code: 'not-found',
      ),
    );
    documentsFor(requesterId: requesterId, studentId: doc.ownerId);
    final bytes = await documentStore.get(documentId);
    if (bytes == null) {
      throw const AppException(
        'Arquivo do documento indisponível neste dispositivo.',
        code: 'not-found',
      );
    }
    return bytes;
  }

  List<UserAccount> pendingStudents(String adminId) {
    requireAdmin(adminId);
    return data.users
        .where(
          (user) =>
              user.role == UserRole.student &&
              user.status == AccountStatus.pending,
        )
        .toList()
      ..sort((a, b) => a.createdAtUtc.compareTo(b.createdAtUtc));
  }

  List<UserAccount> reviewedStudents(String adminId) {
    requireAdmin(adminId);
    return data.users
        .where(
          (user) =>
              user.role == UserRole.student &&
              user.status != AccountStatus.pending,
        )
        .toList()
      ..sort(
        (a, b) => (b.reviewedAtUtc ?? b.updatedAtUtc).compareTo(
          a.reviewedAtUtc ?? a.updatedAtUtc,
        ),
      );
  }

  UserAccount reviewStudent({
    required String adminId,
    required String studentId,
    required bool approve,
    String? reason,
    Map<String, DocumentStatus> documentDecisions = const {},
    Map<String, String> documentNotes = const {},
  }) {
    final admin = requireAdmin(adminId);
    final student = _userById(studentId);
    if (student.role != UserRole.student) {
      throw const AppException(
        'Somente cadastros de estudantes podem ser revisados.',
        code: 'validation',
      );
    }
    if (student.status != AccountStatus.pending) {
      throw const AppException(
        'Este cadastro não está aguardando análise.',
        code: 'invalid-state',
      );
    }
    if (!approve && (reason == null || reason.trim().length < 5)) {
      throw const AppException(
        'Informe o motivo da rejeição (mínimo 5 caracteres).',
        code: 'validation',
      );
    }

    final now = clock.nowUtc();
    for (final entry in documentDecisions.entries) {
      final index = data.documents.indexWhere(
        (doc) => doc.id == entry.key && doc.ownerId == studentId,
      );
      if (index < 0) {
        throw const AppException(
          'Documento não pertence a este cadastro.',
          code: 'validation',
        );
      }
      data.documents[index] = data.documents[index].copyWith(
        status: entry.value,
        reviewNote: documentNotes[entry.key],
      );
    }
    if (approve) {
      for (var i = 0; i < data.documents.length; i++) {
        final doc = data.documents[i];
        if (doc.ownerId == studentId && doc.status == DocumentStatus.pending) {
          data.documents[i] = doc.copyWith(status: DocumentStatus.approved);
        }
      }
    }

    _replaceUser(
      student.copyWith(
        status: approve ? AccountStatus.approved : AccountStatus.rejected,
        rejectionReason: approve ? null : reason!.trim(),
        clearRejectionReason: approve,
        reviewedBy: admin.id,
        reviewedAtUtc: now,
        updatedAtUtc: now,
      ),
    );
    _audit(
      actor: admin,
      action: approve ? 'Aprovar cadastro' : 'Rejeitar cadastro',
      entity: 'usuario',
      entityId: studentId,
      details: approve
          ? 'Cadastro de ${student.name} aprovado.'
          : 'Motivo: ${reason!.trim()}',
    );
    _persist();
    return _userById(studentId);
  }

  // ---------------------------------------------------------------------------
  // Viagens e confirmações do estudante
  // ---------------------------------------------------------------------------

  List<Trip> eligibleTrips(String studentId) {
    final student = requireApprovedStudent(studentId);
    final now = clock.nowUtc();
    final today = isoDate(toBahia(now));
    final trips =
        data.trips
            .where(
              (trip) =>
                  trip.collegeId == student.collegeId &&
                  trip.status == TripStatus.scheduled &&
                  trip.serviceDate.compareTo(today) >= 0 &&
                  // Ônibus que já partiu sai da lista e fica no histórico.
                  serviceDateTimeToUtc(
                    trip.serviceDate,
                    trip.departureTime,
                  ).isAfter(now),
            )
            .toList()
          ..sort((a, b) {
            final byDate = a.serviceDate.compareTo(b.serviceDate);
            if (byDate != 0) return byDate;
            return a.boardingDeadlineUtc.compareTo(b.boardingDeadlineUtc);
          });
    return trips;
  }

  Confirmation? _confirmationFor(String tripId, String studentId) {
    for (final confirmation in data.confirmations) {
      if (confirmation.tripId == tripId &&
          confirmation.studentId == studentId) {
        return confirmation;
      }
    }
    return null;
  }

  Attendance? _attendanceFor(String tripId, String studentId) {
    for (final attendance in data.attendances) {
      if (attendance.tripId == tripId && attendance.studentId == studentId) {
        return attendance;
      }
    }
    return null;
  }

  RollCall? _rollCallFor(String tripId) {
    for (final rollCall in data.rollCalls) {
      if (rollCall.tripId == tripId) return rollCall;
    }
    return null;
  }

  /// Confirmados na viagem. No Firebase o estudante só lê as próprias
  /// confirmações: o total vem do contador mantido pelo servidor.
  int _confirmedCount(String tripId) {
    final local = data.confirmations
        .where(
          (item) =>
              item.tripId == tripId &&
              item.status == ConfirmationStatus.confirmed,
        )
        .length;
    Trip? trip;
    for (final item in data.trips) {
      if (item.id == tripId) trip = item;
    }
    final server = trip?.serverConfirmed ?? 0;
    return server > local ? server : local;
  }

  /// Situação de um estudante numa viagem (confirmação + presença). Libera
  /// o próprio estudante, o motorista atribuído à viagem e a administração.
  StudentTripStatus studentTripStatus({
    required String requesterId,
    required String tripId,
    required String studentId,
  }) {
    final requester = _userById(requesterId);
    final trip = _trip(tripId);
    final allowed =
        requesterId == studentId ||
        _isActiveAdmin(requester) ||
        (requester.role == UserRole.driver &&
            requester.status == AccountStatus.approved &&
            requester.driverId == trip.driverId);
    if (!allowed) {
      throw const AppException(
        'Situação disponível apenas para o titular, o motorista da viagem e '
        'a administração.',
        code: 'forbidden',
      );
    }
    return StudentTripStatus(
      confirmation: _confirmationFor(tripId, studentId),
      attendance: _attendanceFor(tripId, studentId),
    );
  }

  Confirmation confirmTrip({
    required String studentId,
    required String tripId,
  }) {
    final student = requireApprovedStudent(studentId);
    final trip = _trip(tripId);
    _requireScheduled(trip, rollCall: false);
    _requireBoardingNotStarted(trip);
    if (trip.collegeId != student.collegeId) {
      throw const AppException(
        'Esta viagem não atende à sua faculdade.',
        code: 'forbidden',
      );
    }
    final now = clock.nowUtc();
    if (!now.isBefore(trip.boardingDeadlineUtc)) {
      throw const AppException(
        'O prazo de confirmação deste trecho foi encerrado.',
        code: 'deadline',
      );
    }

    final existing = _confirmationFor(tripId, studentId);
    if (existing != null && existing.status == ConfirmationStatus.confirmed) {
      return existing;
    }
    if (_confirmedCount(tripId) >= trip.seatLimit) {
      throw const AppException(
        'Limite de confirmações deste trecho foi atingido.',
        code: 'capacity',
      );
    }
    if (existing != null) {
      final updated = existing.copyWith(
        status: ConfirmationStatus.confirmed,
        updatedAtUtc: now,
        cancelledAtUtc: null,
      );
      _replaceConfirmation(updated);
      _log(
        student,
        'Confirmar trecho',
        'viagem',
        trip.id,
        '${trip.direction.label} ${formatServiceDate(trip.serviceDate)} ${trip.departureTime}',
      );
      _persist();
      return updated;
    }
    final confirmation = Confirmation(
      id: _newId('conf'),
      tripId: tripId,
      studentId: studentId,
      status: ConfirmationStatus.confirmed,
      createdAtUtc: now,
      updatedAtUtc: now,
    );
    data.confirmations.add(confirmation);
    _log(
      student,
      'Confirmar trecho',
      'viagem',
      trip.id,
      '${trip.direction.label} ${formatServiceDate(trip.serviceDate)} ${trip.departureTime}',
    );
    _persist();
    return confirmation;
  }

  Confirmation? cancelConfirmation({
    required String studentId,
    required String tripId,
  }) {
    final student = requireApprovedStudent(studentId);
    final trip = _trip(tripId);
    _requireScheduled(trip, rollCall: false);
    _requireBoardingNotStarted(trip);
    final now = clock.nowUtc();
    if (!now.isBefore(trip.boardingDeadlineUtc)) {
      throw const AppException(
        'O prazo para cancelar este trecho foi encerrado.',
        code: 'deadline',
      );
    }
    final existing = _confirmationFor(tripId, studentId);
    if (existing == null || existing.status == ConfirmationStatus.cancelled) {
      return existing;
    }
    final updated = existing.copyWith(
      status: ConfirmationStatus.cancelled,
      updatedAtUtc: now,
      cancelledAtUtc: now,
    );
    _replaceConfirmation(updated);
    _log(
      student,
      'Cancelar trecho',
      'viagem',
      trip.id,
      '${trip.direction.label} ${formatServiceDate(trip.serviceDate)} ${trip.departureTime}',
    );
    _persist();
    return updated;
  }

  List<StudentHistoryEntry> studentHistory({
    required String requesterId,
    required String studentId,
  }) {
    final requester = _userById(requesterId);
    if (requesterId != studentId && !_isActiveAdmin(requester)) {
      throw const AppException(
        'Histórico disponível apenas para o titular e a administração.',
        code: 'forbidden',
      );
    }
    final student = _userById(studentId);
    if (student.role != UserRole.student) {
      throw const AppException(
        'Histórico disponível apenas para estudantes.',
        code: 'forbidden',
      );
    }
    final entries = <StudentHistoryEntry>[];
    for (final confirmation in data.confirmations) {
      if (confirmation.studentId != studentId) continue;
      final trip = data.trips.firstWhere(
        (item) => item.id == confirmation.tripId,
        orElse: () => throw const AppException(
          'Viagem do histórico não encontrada.',
          code: 'not-found',
        ),
      );
      entries.add(
        StudentHistoryEntry(
          trip: trip,
          confirmation: confirmation,
          attendance: _attendanceFor(trip.id, studentId),
          routeName: _routeName(trip.routeId),
        ),
      );
    }
    entries.sort((a, b) {
      final byDate = b.trip.serviceDate.compareTo(a.trip.serviceDate);
      if (byDate != 0) return byDate;
      return b.trip.boardingDeadlineUtc.compareTo(a.trip.boardingDeadlineUtc);
    });
    return entries;
  }

  // ---------------------------------------------------------------------------
  // Motorista e chamada
  // ---------------------------------------------------------------------------

  Driver _driverForUser(String userId) {
    final user = _userById(userId);
    if (user.role != UserRole.driver || user.status != AccountStatus.approved) {
      throw const AppException(
        'Acesso restrito a motoristas ativos.',
        code: 'forbidden',
      );
    }
    final driverId = user.driverId;
    if (driverId == null) {
      throw const AppException(
        'Motorista sem vínculo operacional.',
        code: 'forbidden',
      );
    }
    final driver = data.drivers.firstWhere(
      (item) => item.id == driverId,
      orElse: () => throw const AppException(
        'Motorista não encontrado.',
        code: 'not-found',
      ),
    );
    if (!driver.active) {
      throw const AppException('Motorista inativo.', code: 'forbidden');
    }
    return driver;
  }

  List<Trip> driverTrips(String driverUserId) {
    final driver = _driverForUser(driverUserId);
    final today = isoDate(toBahia(clock.nowUtc()));
    return data.trips
        .where(
          (trip) =>
              trip.driverId == driver.id &&
              trip.serviceDate.compareTo(today) >= 0,
        )
        .toList()
      ..sort((a, b) {
        final byDate = a.serviceDate.compareTo(b.serviceDate);
        if (byDate != 0) return byDate;
        return a.boardingDeadlineUtc.compareTo(b.boardingDeadlineUtc);
      });
  }

  Trip tripForDriver({required String driverUserId, required String tripId}) {
    final driver = _driverForUser(driverUserId);
    final trip = _trip(tripId);
    if (trip.driverId != driver.id) {
      throw const AppException(
        'Viagem não atribuída a este motorista.',
        code: 'forbidden',
      );
    }
    return trip;
  }

  /// Contato do motorista com finalidade operacional: liberado ao estudante
  /// aprovado atendido pela viagem, ao próprio motorista e à administração.
  Driver tripDriverContact({
    required String requesterId,
    required String tripId,
  }) {
    final trip = _requireTripParticipant(requesterId, tripId);
    return data.drivers.firstWhere(
      (item) => item.id == trip.driverId,
      orElse: () => throw const AppException(
        'Motorista não encontrado.',
        code: 'not-found',
      ),
    );
  }

  List<BoardingEntry> boardingList({
    required String driverUserId,
    required String tripId,
  }) {
    tripForDriver(driverUserId: driverUserId, tripId: tripId);
    final entries = <BoardingEntry>[];
    for (final confirmation in data.confirmations) {
      if (confirmation.tripId != tripId ||
          confirmation.status != ConfirmationStatus.confirmed) {
        continue;
      }
      final student = _userById(confirmation.studentId);
      final attendance = _attendanceFor(tripId, confirmation.studentId);
      entries.add(
        BoardingEntry(
          studentId: student.id,
          name: student.name,
          confirmedAtUtc: confirmation.createdAtUtc,
          attendanceStatus: attendance?.status ?? AttendanceStatus.notChecked,
          attendanceUpdatedAtUtc: attendance?.updatedAtUtc,
          attendanceNote: attendance?.note,
          walkIn: confirmation.walkIn,
        ),
      );
    }
    entries.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return entries;
  }

  /// Estudantes aprovados da faculdade da viagem que ainda não estão na
  /// lista: candidatos a embarcar sem confirmação. Só nome e id, para o
  /// motorista atribuído e com a chamada aberta.
  List<({String id, String name})> walkInCandidates({
    required String driverUserId,
    required String tripId,
  }) {
    final trip = tripForDriver(driverUserId: driverUserId, tripId: tripId);
    _requireOpenRollCall(tripId);
    final listed = {
      for (final item in data.confirmations)
        if (item.tripId == tripId &&
            item.status == ConfirmationStatus.confirmed)
          item.studentId,
    };
    final candidates = [
      for (final user in data.users)
        if (user.role == UserRole.student &&
            user.status == AccountStatus.approved &&
            user.collegeId == trip.collegeId &&
            !listed.contains(user.id))
          (id: user.id, name: user.name),
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return candidates;
  }

  /// Registra o embarque de um estudante que não confirmou. Fica marcado
  /// como presente e identificado como "sem confirmação" no histórico.
  void addWalkIn({
    required String driverUserId,
    required String tripId,
    required String studentId,
  }) {
    final trip = tripForDriver(driverUserId: driverUserId, tripId: tripId);
    _requireScheduled(trip, rollCall: true);
    _requireOpenRollCall(tripId);
    final student = _userById(studentId);
    if (student.role != UserRole.student ||
        student.status != AccountStatus.approved ||
        student.collegeId != trip.collegeId) {
      throw const AppException(
        'Só estudantes aprovados da faculdade desta viagem podem embarcar.',
        code: 'forbidden',
      );
    }
    final existing = _confirmationFor(tripId, studentId);
    if (existing != null && existing.status == ConfirmationStatus.confirmed) {
      throw const AppException(
        'Estudante já está na lista desta viagem.',
        code: 'invalid-state',
      );
    }
    if (_confirmedCount(tripId) >= trip.seatLimit) {
      throw const AppException('Lotação da viagem atingida.', code: 'capacity');
    }
    final now = clock.nowUtc();
    final confirmation = Confirmation(
      id: existing?.id ?? _newId('conf'),
      tripId: tripId,
      studentId: studentId,
      status: ConfirmationStatus.confirmed,
      createdAtUtc: existing?.createdAtUtc ?? now,
      updatedAtUtc: now,
      walkIn: true,
    );
    if (existing == null) {
      data.confirmations.add(confirmation);
    } else {
      _replaceConfirmation(confirmation);
    }
    _upsertAttendance(
      tripId: tripId,
      studentId: studentId,
      status: AttendanceStatus.present,
      updatedBy: driverUserId,
      note: 'Embarcou sem confirmação.',
    );
    _log(
      _userById(driverUserId),
      'Incluir embarque sem confirmação',
      'presenca',
      tripId,
      student.name,
    );
    _persist();
  }

  /// Desfaz uma inclusão sem confirmação feita por engano, com a chamada
  /// ainda aberta.
  void removeWalkIn({
    required String driverUserId,
    required String tripId,
    required String studentId,
  }) {
    final trip = tripForDriver(driverUserId: driverUserId, tripId: tripId);
    _requireScheduled(trip, rollCall: true);
    _requireOpenRollCall(tripId);
    final existing = _confirmationFor(tripId, studentId);
    if (existing == null || !existing.walkIn) {
      throw const AppException(
        'Só é possível remover quem foi incluído sem confirmação.',
        code: 'invalid-state',
      );
    }
    data.confirmations.remove(existing);
    data.attendances.removeWhere(
      (item) => item.tripId == tripId && item.studentId == studentId,
    );
    _log(
      _userById(driverUserId),
      'Remover embarque sem confirmação',
      'presenca',
      tripId,
      _userById(studentId).name,
    );
    _persist();
  }

  void _requireOpenRollCall(String tripId) {
    final rollCall = _rollCallFor(tripId);
    if (rollCall == null || rollCall.status != RollCallStatus.open) {
      throw const AppException(
        'Abra a chamada antes de registrar presença.',
        code: 'roll-call-closed',
      );
    }
  }

  /// Com a chamada aberta, a lista está em conferência: o estudante não
  /// confirma nem cancela mais pelo app.
  void _requireBoardingNotStarted(Trip trip) {
    final rollCall = _rollCallFor(trip.id);
    if (rollCall != null && rollCall.status != RollCallStatus.notStarted) {
      throw const AppException(
        'A chamada desta viagem já começou: procure o motorista.',
        code: 'roll-call-open',
      );
    }
  }

  RollCall openRollCall({
    required String driverUserId,
    required String tripId,
  }) {
    final driver = _driverForUser(driverUserId);
    final trip = _trip(tripId);
    if (trip.driverId != driver.id) {
      throw const AppException(
        'Viagem não atribuída a este motorista.',
        code: 'forbidden',
      );
    }
    _requireScheduled(trip, rollCall: true);
    final today = isoDate(toBahia(clock.nowUtc()));
    if (trip.serviceDate != today) {
      throw AppException(
        trip.serviceDate.compareTo(today) > 0
            ? 'A chamada abre no dia da viagem '
                  '(${formatServiceDate(trip.serviceDate)}).'
            : 'Viagem de outro dia: a correção é feita pela administração.',
        code: 'roll-call-window',
      );
    }
    final existing = _rollCallFor(tripId);
    if (existing != null) {
      if (existing.status == RollCallStatus.closed) {
        throw const AppException(
          'A chamada desta viagem já foi encerrada.',
          code: 'roll-call-closed',
        );
      }
      if (existing.status == RollCallStatus.open) return existing;
    }
    final now = clock.nowUtc();
    final rollCall = RollCall(
      id: existing?.id ?? _newId('call'),
      tripId: tripId,
      status: RollCallStatus.open,
      openedAtUtc: now,
      openedBy: driverUserId,
    );
    if (existing == null) {
      data.rollCalls.add(rollCall);
    } else {
      _replaceRollCall(rollCall);
    }
    _log(
      _userById(driverUserId),
      'Abrir chamada',
      'viagem',
      trip.id,
      '${trip.direction.label} ${formatServiceDate(trip.serviceDate)} ${trip.departureTime}',
    );
    _persist();
    return rollCall;
  }

  void markAttendance({
    required String driverUserId,
    required String tripId,
    required String studentId,
    required AttendanceStatus status,
  }) {
    if (status == AttendanceStatus.notChecked) {
      throw const AppException(
        'Escolha presente ou falta.',
        code: 'validation',
      );
    }
    final driver = _driverForUser(driverUserId);
    final trip = _trip(tripId);
    if (trip.driverId != driver.id) {
      throw const AppException(
        'Viagem não atribuída a este motorista.',
        code: 'forbidden',
      );
    }
    _requireScheduled(trip, rollCall: true);
    final rollCall = _rollCallFor(tripId);
    if (rollCall == null || rollCall.status != RollCallStatus.open) {
      throw const AppException(
        'Abra a chamada antes de registrar presença.',
        code: 'roll-call-closed',
      );
    }
    final confirmation = _confirmationFor(tripId, studentId);
    if (confirmation == null ||
        confirmation.status != ConfirmationStatus.confirmed) {
      throw const AppException(
        'Estudante não está confirmado nesta viagem.',
        code: 'not-confirmed',
      );
    }
    _upsertAttendance(
      tripId: tripId,
      studentId: studentId,
      status: status,
      updatedBy: driverUserId,
      note: null,
    );
    _log(
      _userById(driverUserId),
      'Registrar ${status.label.toLowerCase()}',
      'presenca',
      tripId,
      _userById(studentId).name,
    );
    _persist();
  }

  void closeRollCall({required String driverUserId, required String tripId}) {
    final driver = _driverForUser(driverUserId);
    final trip = _trip(tripId);
    if (trip.driverId != driver.id) {
      throw const AppException(
        'Viagem não atribuída a este motorista.',
        code: 'forbidden',
      );
    }
    _requireScheduled(trip, rollCall: true);
    final rollCall = _rollCallFor(tripId);
    if (rollCall == null || rollCall.status != RollCallStatus.open) {
      throw const AppException(
        'A chamada não está aberta.',
        code: 'invalid-state',
      );
    }
    final pending = boardingList(
      driverUserId: driverUserId,
      tripId: tripId,
    ).where((entry) => entry.attendanceStatus == AttendanceStatus.notChecked);
    if (pending.isNotEmpty) {
      throw AppException(
        'Resolva ${pending.length} participante(s) sem conferência antes de '
        'encerrar a chamada: ${pending.map((item) => item.name).join(', ')}.',
        code: 'pending-attendance',
      );
    }
    _replaceRollCall(
      rollCall.copyWith(
        status: RollCallStatus.closed,
        closedAtUtc: clock.nowUtc(),
        closedBy: driverUserId,
      ),
    );
    // Chamada encerrada = ônibus partiu: a viagem fica concluída.
    data.trips[data.trips.indexOf(trip)] = trip.copyWith(
      status: TripStatus.completed,
    );
    _log(
      _userById(driverUserId),
      'Encerrar chamada',
      'viagem',
      trip.id,
      '${trip.direction.label} ${formatServiceDate(trip.serviceDate)} ${trip.departureTime}',
    );
    _persist();
  }

  /// Bloqueia o fluxo normal (confirmações e chamada) fora de viagens
  /// programadas. O histórico é preservado em qualquer caso.
  void _requireScheduled(Trip trip, {required bool rollCall}) {
    switch (trip.status) {
      case TripStatus.scheduled:
        return;
      case TripStatus.cancelled:
        throw AppException(
          rollCall
              ? 'Viagem cancelada: chamada indisponível.'
              : 'Viagem cancelada: alterações bloqueadas.',
          code: 'trip-cancelled',
        );
      case TripStatus.completed:
        throw AppException(
          rollCall
              ? 'A chamada desta viagem já foi encerrada.'
              : 'Viagem concluída: alterações bloqueadas.',
          code: rollCall ? 'roll-call-closed' : 'trip-completed',
        );
    }
  }

  void adminCorrectAttendance({
    required String adminId,
    required String tripId,
    required String studentId,
    required AttendanceStatus status,
    required String reason,
  }) {
    final admin = requireAdmin(adminId);
    if (status == AttendanceStatus.notChecked) {
      throw const AppException(
        'Escolha presente ou falta.',
        code: 'validation',
      );
    }
    if (reason.trim().length < 5) {
      throw const AppException(
        'Informe o motivo da correção (mínimo 5 caracteres).',
        code: 'validation',
      );
    }
    final trip = _trip(tripId);
    final confirmation = _confirmationFor(tripId, studentId);
    if (confirmation == null ||
        confirmation.status != ConfirmationStatus.confirmed) {
      throw const AppException(
        'Estudante não está confirmado nesta viagem.',
        code: 'not-confirmed',
      );
    }
    final previous = _attendanceFor(tripId, studentId)?.status;
    _upsertAttendance(
      tripId: tripId,
      studentId: studentId,
      status: status,
      updatedBy: adminId,
      note: reason.trim(),
    );
    _audit(
      actor: admin,
      action: 'Corrigir presença',
      entity: 'viagem',
      entityId: trip.id,
      details:
          '${_userById(studentId).name}: '
          '${previous?.label ?? 'sem registro'} → ${status.label}. '
          'Motivo: ${reason.trim()}',
    );
    _persist();
  }

  // ---------------------------------------------------------------------------
  // Administração
  // ---------------------------------------------------------------------------

  College _college(String id) => data.colleges.firstWhere(
    (item) => item.id == id,
    orElse: () => throw const AppException(
      'Faculdade não encontrada.',
      code: 'not-found',
    ),
  );

  Trip _trip(String id) => data.trips.firstWhere(
    (item) => item.id == id,
    orElse: () =>
        throw const AppException('Viagem não encontrada.', code: 'not-found'),
  );

  College saveCollege({
    required String adminId,
    String? id,
    required String name,
    required String city,
    bool active = true,
  }) {
    final admin = requireAdmin(adminId);
    if (name.trim().length < 3 || city.trim().length < 2) {
      throw const AppException(
        'Informe nome e cidade da faculdade.',
        code: 'validation',
      );
    }
    if (id == null) {
      final college = College(
        id: _newId('college'),
        name: name.trim(),
        city: city.trim(),
        active: active,
      );
      data.colleges.add(college);
      _audit(
        actor: admin,
        action: 'Criar faculdade',
        entity: 'faculdade',
        entityId: college.id,
        details: college.name,
      );
      _persist();
      return college;
    }
    final current = _college(id);
    final updated = current.copyWith(
      name: name.trim(),
      city: city.trim(),
      active: active,
    );
    data.colleges[data.colleges.indexOf(current)] = updated;
    _audit(
      actor: admin,
      action: 'Atualizar faculdade',
      entity: 'faculdade',
      entityId: id,
      details: updated.name,
    );
    _persist();
    return updated;
  }

  Bus saveBus({
    required String adminId,
    String? id,
    required String plate,
    required String model,
    required int capacity,
    bool active = true,
  }) {
    final admin = requireAdmin(adminId);
    if (plate.trim().length < 5 || model.trim().length < 2 || capacity <= 0) {
      throw const AppException(
        'Informe placa, modelo e capacidade válidos.',
        code: 'validation',
      );
    }
    if (id == null) {
      final bus = Bus(
        id: _newId('bus'),
        plate: plate.trim().toUpperCase(),
        model: model.trim(),
        capacity: capacity,
        active: active,
      );
      data.buses.add(bus);
      _audit(
        actor: admin,
        action: 'Criar ônibus',
        entity: 'onibus',
        entityId: bus.id,
        details: '${bus.plate} · ${bus.model}',
      );
      _persist();
      return bus;
    }
    final current = data.buses.firstWhere(
      (item) => item.id == id,
      orElse: () =>
          throw const AppException('Ônibus não encontrado.', code: 'not-found'),
    );
    final updated = current.copyWith(
      plate: plate.trim().toUpperCase(),
      model: model.trim(),
      capacity: capacity,
      active: active,
    );
    data.buses[data.buses.indexOf(current)] = updated;
    _audit(
      actor: admin,
      action: 'Atualizar ônibus',
      entity: 'onibus',
      entityId: id,
      details: '${updated.plate} · ${updated.model}',
    );
    _persist();
    return updated;
  }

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
  }) {
    final admin = requireAdmin(adminId);
    final cleanEmail = email.trim().toLowerCase();
    if (name.trim().length < 3 || license.trim().length < 3) {
      throw const AppException(
        'Informe nome e CNH do motorista.',
        code: 'validation',
      );
    }
    if (!_emailPattern.hasMatch(cleanEmail)) {
      throw const AppException('Informe um e-mail válido.', code: 'validation');
    }
    if (password.length < 6) {
      throw const AppException(
        'A senha deve ter pelo menos 6 caracteres.',
        code: 'validation',
      );
    }
    if (data.users.any((user) => user.email == cleanEmail)) {
      throw const AppException(
        'Já existe uma conta com este e-mail.',
        code: 'email-in-use',
      );
    }
    final now = clock.nowUtc();
    final salt = newSalt();
    final driver = Driver(
      id: _newId('driver'),
      name: name.trim(),
      phone: phone.trim(),
      license: license.trim(),
      active: active,
    );
    final user = UserAccount(
      id: _newId('user'),
      name: driver.name,
      email: cleanEmail,
      phone: driver.phone,
      passwordSalt: salt,
      passwordHash: hashPassword(password, salt),
      role: UserRole.driver,
      status: AccountStatus.approved,
      driverId: driver.id,
      createdAtUtc: now,
      updatedAtUtc: now,
      reviewedBy: admin.id,
      reviewedAtUtc: now,
      authUid: authUid,
      // A senha foi definida pela administração: o motorista troca no
      // primeiro acesso.
      mustChangePassword: true,
    );
    // `dryRun`: só valida (usado antes de criar a conta no Firebase Auth).
    if (dryRun) return driver;
    data.drivers.add(driver);
    data.users.add(user);
    data.drivers[data.drivers.length - 1] = driver.copyWith(userId: user.id);
    _audit(
      actor: admin,
      action: 'Criar motorista',
      entity: 'motorista',
      entityId: driver.id,
      details: '${driver.name} · $cleanEmail',
    );
    _persist();
    return data.drivers.last;
  }

  Driver saveDriver({
    required String adminId,
    required String driverId,
    required String name,
    required String phone,
    required String license,
    required bool active,
  }) {
    final admin = requireAdmin(adminId);
    if (name.trim().length < 3 || license.trim().length < 3) {
      throw const AppException(
        'Informe nome e CNH do motorista.',
        code: 'validation',
      );
    }
    final driver = data.drivers.firstWhere(
      (item) => item.id == driverId,
      orElse: () => throw const AppException(
        'Motorista não encontrado.',
        code: 'not-found',
      ),
    );
    final updated = driver.copyWith(
      name: name.trim(),
      phone: phone.trim(),
      license: license.trim(),
      active: active,
    );
    data.drivers[data.drivers.indexOf(driver)] = updated;
    final userIndex = data.users.indexWhere(
      (user) => user.driverId == driverId,
    );
    if (userIndex >= 0) {
      data.users[userIndex] = data.users[userIndex].copyWith(
        name: updated.name,
        phone: updated.phone,
        status: active ? AccountStatus.approved : AccountStatus.rejected,
        updatedAtUtc: clock.nowUtc(),
      );
    }
    _audit(
      actor: admin,
      action: 'Atualizar motorista',
      entity: 'motorista',
      entityId: driverId,
      details: updated.name,
    );
    _persist();
    return updated;
  }

  BusRoute saveRoute({
    required String adminId,
    String? id,
    required String name,
    required String origin,
    required String destination,
    required String collegeId,
    required List<Stop> stops,
    bool active = true,
  }) {
    final admin = requireAdmin(adminId);
    if (name.trim().length < 3 ||
        origin.trim().isEmpty ||
        destination.trim().isEmpty) {
      throw const AppException(
        'Informe nome, origem e destino da rota.',
        code: 'validation',
      );
    }
    _college(collegeId);
    if (stops.isEmpty) {
      throw const AppException(
        'Adicione pelo menos um ponto de embarque.',
        code: 'validation',
      );
    }
    final normalizedStops = <Stop>[];
    for (var i = 0; i < stops.length; i++) {
      if (stops[i].name.trim().isEmpty) {
        throw const AppException(
          'Todos os pontos precisam de nome.',
          code: 'validation',
        );
      }
      normalizedStops.add(
        Stop(
          id: stops[i].id,
          name: stops[i].name.trim(),
          order: i + 1,
          time: stops[i].time,
        ),
      );
    }
    if (id == null) {
      final route = BusRoute(
        id: _newId('route'),
        name: name.trim(),
        origin: origin.trim(),
        destination: destination.trim(),
        collegeId: collegeId,
        stops: normalizedStops,
        active: active,
      );
      data.routes.add(route);
      _audit(
        actor: admin,
        action: 'Criar rota',
        entity: 'rota',
        entityId: route.id,
        details: route.name,
      );
      _persist();
      return route;
    }
    final current = data.routes.firstWhere(
      (item) => item.id == id,
      orElse: () =>
          throw const AppException('Rota não encontrada.', code: 'not-found'),
    );
    final updated = current.copyWith(
      name: name.trim(),
      origin: origin.trim(),
      destination: destination.trim(),
      collegeId: collegeId,
      stops: normalizedStops,
      active: active,
    );
    data.routes[data.routes.indexOf(current)] = updated;
    _audit(
      actor: admin,
      action: 'Atualizar rota',
      entity: 'rota',
      entityId: id,
      details: updated.name,
    );
    _persist();
    return updated;
  }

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
  }) {
    final admin = requireAdmin(adminId);
    final route = data.routes.firstWhere(
      (item) => item.id == routeId,
      orElse: () =>
          throw const AppException('Rota não encontrada.', code: 'not-found'),
    );
    final bus = data.buses.firstWhere(
      (item) => item.id == busId,
      orElse: () =>
          throw const AppException('Ônibus não encontrado.', code: 'not-found'),
    );
    final driver = data.drivers.firstWhere(
      (item) => item.id == driverId,
      orElse: () => throw const AppException(
        'Motorista não encontrado.',
        code: 'not-found',
      ),
    );
    if (!bus.active || !driver.active) {
      throw const AppException(
        'Ônibus e motorista precisam estar ativos.',
        code: 'validation',
      );
    }
    if (seatLimit <= 0 || seatLimit > bus.capacity) {
      throw AppException(
        'O limite deve ficar entre 1 e ${bus.capacity} lugares.',
        code: 'validation',
      );
    }
    final deadlineUtc = serviceDateTimeToUtc(serviceDate, deadlineTime);
    final departureUtc = serviceDateTimeToUtc(serviceDate, departureTime);
    if (!deadlineUtc.isBefore(departureUtc)) {
      throw const AppException(
        'O limite de confirmação deve ser anterior à saída.',
        code: 'validation',
      );
    }
    final current = id == null ? null : _trip(id);
    _validateTripSchedule(
      current: current,
      serviceDate: serviceDate,
      departureTime: departureTime,
      deadlineUtc: deadlineUtc,
      busId: busId,
      driverId: driverId,
      seatLimit: seatLimit,
    );

    if (current == null) {
      final trip = Trip(
        id: _newId('trip'),
        serviceDate: serviceDate,
        direction: direction,
        routeId: routeId,
        collegeId: route.collegeId,
        departureTime: departureTime,
        boardingDeadlineUtc: deadlineUtc,
        busId: busId,
        driverId: driverId,
        seatLimit: seatLimit,
        notes: notes?.trim().isEmpty ?? true ? null : notes!.trim(),
        createdAtUtc: clock.nowUtc(),
      );
      data.trips.add(trip);
      _audit(
        actor: admin,
        action: 'Criar viagem',
        entity: 'viagem',
        entityId: trip.id,
        details:
            '${direction.label} ${formatServiceDate(serviceDate)} '
            '$departureTime · ${route.name}',
      );
      _persist();
      return trip;
    }

    if (current.status != TripStatus.scheduled) {
      throw const AppException(
        'Viagens canceladas preservam o histórico e não podem ser editadas.',
        code: 'invalid-state',
      );
    }
    final updated = current.copyWith(
      serviceDate: serviceDate,
      direction: direction,
      routeId: routeId,
      collegeId: route.collegeId,
      departureTime: departureTime,
      boardingDeadlineUtc: deadlineUtc,
      busId: busId,
      driverId: driverId,
      seatLimit: seatLimit,
      notes: notes?.trim().isEmpty ?? true ? null : notes!.trim(),
    );
    data.trips[data.trips.indexOf(current)] = updated;
    _audit(
      actor: admin,
      action: 'Atualizar viagem',
      entity: 'viagem',
      entityId: current.id,
      details:
          '${direction.label} ${formatServiceDate(serviceDate)} $departureTime',
    );
    final scheduleChanged =
        current.serviceDate != serviceDate ||
        current.departureTime != departureTime ||
        current.routeId != routeId;
    if (scheduleChanged && _confirmedCount(current.id) > 0) {
      _autoNotice(
        admin: admin,
        collegeId: route.collegeId,
        title:
            '${direction.label} de ${formatServiceDate(serviceDate)} alterada',
        body:
            'A ${direction.label.toLowerCase()} de '
            '${formatServiceDate(current.serviceDate)} '
            '(${current.departureTime}) passou para '
            '${formatServiceDate(serviceDate)}, saída às $departureTime, '
            'rota ${route.name}. Sua confirmação foi mantida.',
      );
    }
    _persist();
    return updated;
  }

  /// Regras de agenda de uma viagem nova ou editada: sem datas passadas,
  /// sem prazo já vencido, sem motorista ou ônibus em duas viagens no mesmo
  /// horário e sem limite abaixo do número de confirmados.
  void _validateTripSchedule({
    required Trip? current,
    required String serviceDate,
    required String departureTime,
    required DateTime deadlineUtc,
    required String busId,
    required String driverId,
    required int seatLimit,
  }) {
    final now = clock.nowUtc();
    final today = isoDate(toBahia(now));
    final dateChanged = current == null || current.serviceDate != serviceDate;
    if (dateChanged && serviceDate.compareTo(today) < 0) {
      throw const AppException(
        'A data da viagem já passou.',
        code: 'validation',
      );
    }
    final deadlineChanged =
        current == null || current.boardingDeadlineUtc != deadlineUtc;
    if (deadlineChanged && !now.isBefore(deadlineUtc)) {
      throw const AppException(
        'O limite de confirmação informado já passou.',
        code: 'validation',
      );
    }
    if (current != null) {
      final confirmed = _confirmedCount(current.id);
      if (seatLimit < confirmed) {
        throw AppException(
          'Já há $confirmed confirmados: o limite não pode ser menor.',
          code: 'validation',
        );
      }
    }
    final departure = _minutesOf(departureTime);
    for (final other in data.trips) {
      if (other.id == current?.id ||
          other.status != TripStatus.scheduled ||
          other.serviceDate != serviceDate) {
        continue;
      }
      final gap = (_minutesOf(other.departureTime) - departure).abs();
      if (gap >= tripConflictWindowMinutes) continue;
      if (other.driverId == driverId) {
        throw AppException(
          'O motorista já tem a viagem das ${other.departureTime} neste dia '
          '(${_routeName(other.routeId) ?? other.id}).',
          code: 'conflict',
        );
      }
      if (other.busId == busId) {
        throw AppException(
          'O ônibus já está na viagem das ${other.departureTime} neste dia '
          '(${_routeName(other.routeId) ?? other.id}).',
          code: 'conflict',
        );
      }
    }
  }

  /// Intervalo mínimo entre duas saídas do mesmo motorista ou ônibus.
  static const tripConflictWindowMinutes = 90;

  static int _minutesOf(String time) {
    final parts = time.split(':');
    return int.parse(parts[0]) * 60 + int.parse(parts[1]);
  }

  /// Repete uma viagem nas datas do período, nos dias da semana escolhidos
  /// (1 = segunda ... 7 = domingo), com os mesmos horários, rota, ônibus,
  /// motorista e limite. Datas com conflito ou já atendidas são puladas.
  TripRepeatResult repeatTrip({
    required String adminId,
    required String tripId,
    required String fromDate,
    required String toDate,
    required Set<int> weekdays,
  }) {
    final admin = requireAdmin(adminId);
    final source = _trip(tripId);
    if (weekdays.isEmpty || weekdays.any((day) => day < 1 || day > 7)) {
      throw const AppException(
        'Escolha ao menos um dia da semana.',
        code: 'validation',
      );
    }
    final startLocal = parseIsoDate(fromDate);
    final endLocal = parseIsoDate(toDate);
    final start = DateTime.utc(
      startLocal.year,
      startLocal.month,
      startLocal.day,
    );
    final end = DateTime.utc(endLocal.year, endLocal.month, endLocal.day);
    if (end.isBefore(start)) {
      throw const AppException(
        'A data final deve ser depois da inicial.',
        code: 'validation',
      );
    }
    if (end.difference(start).inDays > 120) {
      throw const AppException(
        'Repita por no máximo 120 dias de cada vez.',
        code: 'validation',
      );
    }
    final sourceDeparture = serviceDateTimeToUtc(
      source.serviceDate,
      source.departureTime,
    );
    final deadlineBefore = sourceDeparture.difference(
      source.boardingDeadlineUtc,
    );
    final created = <Trip>[];
    final skipped = <String>[];
    for (
      var day = start;
      !day.isAfter(end);
      day = DateTime.utc(day.year, day.month, day.day + 1)
    ) {
      if (!weekdays.contains(day.weekday)) continue;
      final date = isoDate(day);
      if (date == source.serviceDate) continue;
      final duplicate = data.trips.any(
        (trip) =>
            trip.status == TripStatus.scheduled &&
            trip.serviceDate == date &&
            trip.routeId == source.routeId &&
            trip.direction == source.direction,
      );
      if (duplicate) {
        skipped.add('${formatServiceDate(date)}: já existe');
        continue;
      }
      final deadlineUtc = serviceDateTimeToUtc(
        date,
        source.departureTime,
      ).subtract(deadlineBefore);
      try {
        _validateTripSchedule(
          current: null,
          serviceDate: date,
          departureTime: source.departureTime,
          deadlineUtc: deadlineUtc,
          busId: source.busId,
          driverId: source.driverId,
          seatLimit: source.seatLimit,
        );
      } on AppException catch (error) {
        skipped.add('${formatServiceDate(date)}: ${error.message}');
        continue;
      }
      final trip = Trip(
        id: _newId('trip'),
        serviceDate: date,
        direction: source.direction,
        routeId: source.routeId,
        collegeId: source.collegeId,
        departureTime: source.departureTime,
        boardingDeadlineUtc: deadlineUtc,
        busId: source.busId,
        driverId: source.driverId,
        seatLimit: source.seatLimit,
        notes: source.notes,
        createdAtUtc: clock.nowUtc(),
      );
      data.trips.add(trip);
      created.add(trip);
    }
    if (created.isNotEmpty) {
      _audit(
        actor: admin,
        action: 'Repetir viagem',
        entity: 'viagem',
        entityId: source.id,
        details:
            '${created.length} viagem(ns) criada(s) de '
            '${formatServiceDate(created.first.serviceDate)} a '
            '${formatServiceDate(created.last.serviceDate)}'
            '${skipped.isEmpty ? '' : ', ${skipped.length} data(s) pulada(s)'}.',
      );
      _persist();
    }
    return TripRepeatResult(created: created, skipped: skipped);
  }

  /// Aviso automático aos estudantes da faculdade (mudança ou cancelamento
  /// de viagem). A ação que o gerou já está na auditoria.
  void _autoNotice({
    required UserAccount admin,
    required String collegeId,
    required String title,
    required String body,
  }) {
    data.notices.add(
      Notice(
        id: _newId('notice'),
        title: title,
        body: body,
        authorId: admin.id,
        publishedAtUtc: clock.nowUtc(),
        audience: NoticeAudience.students,
        collegeId: collegeId,
      ),
    );
  }

  Trip cancelTrip({
    required String adminId,
    required String tripId,
    required String reason,
  }) {
    final admin = requireAdmin(adminId);
    if (reason.trim().length < 5) {
      throw const AppException(
        'Informe o motivo do cancelamento (mínimo 5 caracteres).',
        code: 'validation',
      );
    }
    final trip = _trip(tripId);
    if (trip.status != TripStatus.scheduled) {
      throw const AppException(
        'Apenas viagens programadas podem ser canceladas.',
        code: 'invalid-state',
      );
    }
    final updated = trip.copyWith(status: TripStatus.cancelled);
    data.trips[data.trips.indexOf(trip)] = updated;
    _audit(
      actor: admin,
      action: 'Cancelar viagem',
      entity: 'viagem',
      entityId: tripId,
      details:
          '${trip.direction.label} ${formatServiceDate(trip.serviceDate)}: '
          '${reason.trim()}',
    );
    if (_confirmedCount(tripId) > 0) {
      _autoNotice(
        admin: admin,
        collegeId: trip.collegeId,
        title:
            '${trip.direction.label} de ${formatServiceDate(trip.serviceDate)} '
            'cancelada',
        body:
            'A ${trip.direction.label.toLowerCase()} de '
            '${formatServiceDate(trip.serviceDate)} '
            '(${trip.departureTime}) foi cancelada. Motivo: ${reason.trim()}',
      );
    }
    _persist();
    return updated;
  }

  Notice publishNotice({
    required String adminId,
    required String title,
    required String body,
    required NoticeAudience audience,
    String? collegeId,
  }) {
    final admin = requireAdmin(adminId);
    if (title.trim().length < 3 || body.trim().length < 5) {
      throw const AppException(
        'Informe título e mensagem do aviso.',
        code: 'validation',
      );
    }
    final notice = Notice(
      id: _newId('notice'),
      title: title.trim(),
      body: body.trim(),
      authorId: adminId,
      publishedAtUtc: clock.nowUtc(),
      audience: audience,
      collegeId: collegeId,
    );
    data.notices.add(notice);
    _audit(
      actor: admin,
      action: 'Publicar aviso',
      entity: 'aviso',
      entityId: notice.id,
      details: notice.title,
    );
    _persist();
    return notice;
  }

  Notice updateNotice({
    required String adminId,
    required String noticeId,
    required String title,
    required String body,
    required NoticeAudience audience,
    String? collegeId,
    bool active = true,
  }) {
    final admin = requireAdmin(adminId);
    final notice = data.notices.firstWhere(
      (item) => item.id == noticeId,
      orElse: () =>
          throw const AppException('Aviso não encontrado.', code: 'not-found'),
    );
    if (title.trim().length < 3 || body.trim().length < 5) {
      throw const AppException(
        'Informe título e mensagem do aviso.',
        code: 'validation',
      );
    }
    final updated = notice.copyWith(
      title: title.trim(),
      body: body.trim(),
      audience: audience,
      collegeId: collegeId,
      active: active,
    );
    data.notices[data.notices.indexOf(notice)] = updated;
    _audit(
      actor: admin,
      action: 'Atualizar aviso',
      entity: 'aviso',
      entityId: noticeId,
      details: updated.title,
    );
    _persist();
    return updated;
  }

  List<Notice> noticesFor(UserAccount user) {
    final notices = data.notices.where((notice) {
      if (!notice.active) return false;
      if (notice.collegeId != null && notice.collegeId != user.collegeId) {
        return false;
      }
      return switch (notice.audience) {
        NoticeAudience.all => true,
        NoticeAudience.students => user.role == UserRole.student,
        NoticeAudience.drivers => user.role == UserRole.driver,
      };
    }).toList()..sort((a, b) => b.publishedAtUtc.compareTo(a.publishedAtUtc));
    return notices;
  }

  List<AuditEntry> auditEntries(String adminId) {
    requireAdmin(adminId);
    return data.audit.toList()..sort((a, b) => b.atUtc.compareTo(a.atUtc));
  }

  DashboardStats dashboardStats(String adminId) {
    requireAdmin(adminId);
    final today = isoDate(toBahia(clock.nowUtc()));
    final students = data.users.where((u) => u.role == UserRole.student);
    final todaysTrips = data.trips.where(
      (trip) =>
          trip.serviceDate == today && trip.status == TripStatus.scheduled,
    );
    var confirmedOutbound = 0;
    var confirmedInbound = 0;
    var present = 0;
    var absent = 0;
    for (final trip in todaysTrips) {
      final count = _confirmedCount(trip.id);
      if (trip.direction == TripDirection.outbound) {
        confirmedOutbound += count;
      } else {
        confirmedInbound += count;
      }
      for (final attendance in data.attendances.where(
        (item) => item.tripId == trip.id,
      )) {
        if (attendance.status == AttendanceStatus.present) present++;
        if (attendance.status == AttendanceStatus.absent) absent++;
      }
    }
    return DashboardStats(
      totalStudents: students.length,
      pendingStudents: students
          .where((u) => u.status == AccountStatus.pending)
          .length,
      approvedStudents: students
          .where((u) => u.status == AccountStatus.approved)
          .length,
      confirmedOutbound: confirmedOutbound,
      confirmedInbound: confirmedInbound,
      presentToday: present,
      absentToday: absent,
    );
  }

  List<StudentHistoryEntry> tripReport({
    required String adminId,
    required String tripId,
  }) {
    requireAdmin(adminId);
    final trip = _trip(tripId);
    final entries = <StudentHistoryEntry>[];
    for (final confirmation in data.confirmations) {
      if (confirmation.tripId != tripId) continue;
      entries.add(
        StudentHistoryEntry(
          trip: trip,
          confirmation: confirmation,
          attendance: _attendanceFor(tripId, confirmation.studentId),
          routeName: _routeName(trip.routeId),
        ),
      );
    }
    entries.sort((a, b) {
      final nameA = _userById(a.confirmation.studentId).name;
      final nameB = _userById(b.confirmation.studentId).name;
      return nameA.toLowerCase().compareTo(nameB.toLowerCase());
    });
    return entries;
  }

  // ---------------------------------------------------------------------------
  // Internos
  // ---------------------------------------------------------------------------

  // ---------------------------------------------------------------------------
  // Leituras com permissão (a interface não acessa [data] diretamente)
  // ---------------------------------------------------------------------------

  /// Libera a viagem para o admin, o motorista atribuído e o estudante
  /// aprovado da faculdade atendida.
  Trip _requireTripParticipant(String requesterId, String tripId) {
    final requester = _userById(requesterId);
    final trip = _trip(tripId);
    final allowed = switch (requester.role) {
      UserRole.admin => _isActiveAdmin(requester),
      UserRole.driver =>
        requester.status == AccountStatus.approved &&
            requester.driverId == trip.driverId,
      UserRole.student =>
        requester.status == AccountStatus.approved &&
            requester.collegeId == trip.collegeId,
    };
    if (!allowed) {
      throw const AppException(
        'Viagem disponível apenas para quem participa dela.',
        code: 'forbidden',
      );
    }
    return trip;
  }

  /// Dados de uma viagem com as referências resolvidas (rota, ônibus,
  /// faculdade e contato do motorista), para quem participa dela.
  TripInfo tripInfo({required String requesterId, required String tripId}) {
    final trip = _requireTripParticipant(requesterId, tripId);
    T? find<T>(List<T> items, bool Function(T) test) {
      for (final item in items) {
        if (test(item)) return item;
      }
      return null;
    }

    return TripInfo(
      trip: trip,
      route: find(data.routes, (item) => item.id == trip.routeId),
      bus: find(data.buses, (item) => item.id == trip.busId),
      college: find(data.colleges, (item) => item.id == trip.collegeId),
      driver: find(data.drivers, (item) => item.id == trip.driverId),
      confirmedCount: _confirmedCount(trip.id),
      rollCall: _rollCallFor(trip.id),
    );
  }

  /// Cadastros completos para as telas administrativas.
  AdminCatalog adminCatalog(String adminId) {
    requireAdmin(adminId);
    return AdminCatalog(
      colleges: List.unmodifiable(data.colleges),
      buses: List.unmodifiable(data.buses),
      drivers: List.unmodifiable(data.drivers),
      routes: List.unmodifiable(data.routes),
      trips: List.unmodifiable(data.trips),
      users: List.unmodifiable(data.users),
      notices: List.unmodifiable(data.notices),
    );
  }

  /// Faculdades ativas, para o cadastro público.
  List<College> publicColleges() =>
      List.unmodifiable(data.colleges.where((college) => college.active));

  /// Faculdade vinculada ao próprio usuário (qualquer status).
  College? ownCollege(String userId) {
    final user = _userById(userId);
    for (final college in data.colleges) {
      if (college.id == user.collegeId) return college;
    }
    return null;
  }

  /// Ficha operacional do próprio motorista.
  Driver? ownDriverProfile(String userId) {
    final user = _userById(userId);
    for (final driver in data.drivers) {
      if (driver.id == user.driverId) return driver;
    }
    return null;
  }

  /// Nomes dos autores dos avisos visíveis ao usuário — e nada além disso.
  Map<String, String> noticeAuthorNames(UserAccount user) {
    final authorIds = noticesFor(user).map((notice) => notice.authorId).toSet();
    return {
      for (final account in data.users)
        if (authorIds.contains(account.id)) account.id: account.name,
    };
  }

  /// Contas fictícias exibidas na tela de login. Só existe em builds de
  /// desenvolvimento; em release devolve lista vazia.
  List<UserAccount> demoAccounts() {
    if (!demoMode) return const [];
    return List.unmodifiable(
      data.users.where((user) => user.email.endsWith('@unitransporte.demo')),
    );
  }

  String? _routeName(String routeId) {
    for (final route in data.routes) {
      if (route.id == routeId) return route.name;
    }
    return null;
  }

  void _replaceUser(UserAccount user) {
    final index = data.users.indexWhere((item) => item.id == user.id);
    if (index < 0) {
      throw const AppException('Usuário não encontrado.', code: 'not-found');
    }
    data.users[index] = user;
  }

  void _replaceConfirmation(Confirmation confirmation) {
    final index = data.confirmations.indexWhere(
      (item) => item.id == confirmation.id,
    );
    data.confirmations[index] = confirmation;
  }

  void _replaceRollCall(RollCall rollCall) {
    final index = data.rollCalls.indexWhere((item) => item.id == rollCall.id);
    if (index < 0) {
      data.rollCalls.add(rollCall);
    } else {
      data.rollCalls[index] = rollCall;
    }
  }

  void _upsertAttendance({
    required String tripId,
    required String studentId,
    required AttendanceStatus status,
    required String updatedBy,
    String? note,
  }) {
    final now = clock.nowUtc();
    final index = data.attendances.indexWhere(
      (item) => item.tripId == tripId && item.studentId == studentId,
    );
    if (index < 0) {
      data.attendances.add(
        Attendance(
          id: _newId('att'),
          tripId: tripId,
          studentId: studentId,
          status: status,
          updatedAtUtc: now,
          updatedBy: updatedBy,
          note: note,
        ),
      );
    } else {
      data.attendances[index] = data.attendances[index].copyWith(
        status: status,
        updatedAtUtc: now,
        updatedBy: updatedBy,
        note: note,
      );
    }
  }

  /// Registro de atividade de qualquer perfil (estudante e motorista
  /// também). Mesmo formato da auditoria administrativa.
  void _log(
    UserAccount actor,
    String action,
    String entity,
    String entityId, [
    String? details,
  ]) => _audit(
    actor: actor,
    action: action,
    entity: entity,
    entityId: entityId,
    details: details,
  );

  /// Entrada e saída do app, registradas para a auditoria.
  void recordSession(String userId, {required bool signIn}) {
    final user = _userById(userId);
    _log(
      user,
      signIn ? 'Entrar no app' : 'Sair do app',
      'sessao',
      user.id,
      user.role.label,
    );
    _persist();
  }

  void _audit({
    required UserAccount actor,
    required String action,
    required String entity,
    required String entityId,
    String? details,
  }) {
    data.audit.add(
      AuditEntry(
        id: _newId('audit'),
        actorId: actor.id,
        actorName: actor.name,
        action: action,
        entity: entity,
        entityId: entityId,
        atUtc: clock.nowUtc(),
        details: details,
      ),
    );
  }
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
