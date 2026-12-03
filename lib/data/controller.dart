import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../core/config.dart';
import 'auth_gateway.dart';
import 'backend.dart';
import 'models.dart';
import 'store.dart';

/// Injetado no `main` com os dados já carregados do armazenamento local.
final backendProvider = Provider<LocalBackend>(
  (ref) => throw UnimplementedError('backendProvider não foi inicializado.'),
);

/// Provedor de identidade: local por padrão; o `main` troca pelo Firebase Auth
/// quando o app roda com `--dart-define=BACKEND=firebase`.
final authGatewayProvider = Provider<AuthGateway>(
  (ref) => LocalAuthGateway(ref.watch(backendProvider)),
);

/// Mantém a sessão em memória e notifica a interface após cada mutação.
/// O `ChangeNotifierProvider` garante que todas as telas leiam o mesmo
/// controlador e sejam reconstruídas quando o backend muda.
class AppController extends ChangeNotifier {
  AppController(this.backend, this.auth) {
    // Sessão salva pelo provedor (Firebase Auth): reabre já logado.
    final restored = auth.restoredEmail;
    if (restored != null) {
      try {
        _sessionUserId = backend.accountForEmail(restored).id;
      } on AppException {
        _sessionUserId = null;
      }
    }
    // Alteração feita em outro aparelho: reconstrói as telas.
    _remote = backend.changes.listen((_) {
      _revision++;
      notifyListeners();
    });
  }

  final LocalBackend backend;
  final AuthGateway auth;
  String? _sessionUserId;
  int _revision = 0;
  StreamSubscription<void>? _remote;

  int get revision => _revision;

  /// Falhas de gravação (sem conexão, permissão negada, sem espaço).
  Stream<Object> get persistErrors => backend.persistErrors;

  @override
  void dispose() {
    _remote?.cancel();
    super.dispose();
  }

  UserAccount? get currentUser {
    final id = _sessionUserId;
    if (id == null) return null;
    for (final user in backend.data.users) {
      if (user.id == id) return user;
    }
    return null;
  }

  /// E-mail confirmado no provedor de identidade (sempre no modo local).
  bool get emailVerified => auth.emailVerified;

  /// Reenvia o link de verificação do e-mail da conta logada.
  Future<void> resendEmailVerification() => auth.sendEmailVerification();

  /// Recarrega a conta para conferir se o link de verificação já foi usado.
  Future<bool> refreshEmailVerification() async {
    await auth.reloadAccount();
    _revision++;
    notifyListeners();
    return auth.emailVerified;
  }

  Future<void> signIn(String email, String password) async {
    final UserAccount user;
    if (auth.isLocal) {
      user = backend.authenticate(email, password);
    } else {
      await auth.signIn(email, password);
      try {
        await backend.reloadFromStore();
        user = _accountOrBootstrap(email) ?? await _bootstrapAdmin(email);
      } on Object {
        await signOut();
        rethrow;
      }
    }
    _sessionUserId = user.id;
    backend.recordSession(user.id, signIn: true);
    _revision++;
    notifyListeners();
  }

  UserAccount? _accountOrBootstrap(String email) {
    try {
      return backend.accountForEmail(email);
    } on AppException {
      final normalized = email.trim().toLowerCase();
      final hash = sha256.convert(utf8.encode(normalized)).toString();
      if (firstAdminEmailSha256.isNotEmpty &&
          hash == firstAdminEmailSha256.trim().toLowerCase()) {
        return null;
      }
      rethrow;
    }
  }

  /// Primeiro acesso do administrador configurado num banco vazio: cria o
  /// cadastro de administração (as regras só permitem isso a ele e enquanto
  /// o banco não foi iniciado).
  Future<UserAccount> _bootstrapAdmin(String email) async {
    final uid = auth.currentUid;
    if (uid == null) {
      throw const AppException('Sessão encerrada.', code: 'unauthenticated');
    }
    backend.store.assumeAdministrator();
    final admin = backend.bootstrapFirstAdmin(email: email, authUid: uid);
    await backend.flush();
    await backend.reloadFromStore();
    return backend.accountForEmail(admin.email);
  }

  Future<void> signOut() async {
    final leaving = _sessionUserId;
    if (leaving != null) {
      try {
        backend.recordSession(leaving, signIn: false);
        await backend.flush();
      } on Object {
        // Sair nunca falha por causa do registro.
      }
    }
    _sessionUserId = null;
    _revision++;
    notifyListeners();
    await auth.signOut();
    if (!auth.isLocal) await backend.reloadFromStore();
  }

  /// Cadastro público de estudante: valida no backend, cria a credencial no
  /// provedor, entra com ela e só então grava o cadastro (gravar exige conta).
  Future<UserAccount> registerStudent({
    required String name,
    required String email,
    required String phone,
    required String password,
    required String collegeId,
    required List<PickedDocument> documents,
    bool privacyConsent = false,
  }) async {
    UserAccount register({bool dryRun = false, String? authUid}) =>
        backend.registerStudent(
          name: name,
          email: email,
          phone: phone,
          password: password,
          collegeId: collegeId,
          documents: documents,
          dryRun: dryRun,
          privacyConsent: privacyConsent,
          authUid: authUid,
        );

    if (auth.isLocal) {
      final student = mutate(register);
      await signIn(student.email, password);
      return student;
    }
    final draft = register(dryRun: true);
    final uid = await auth.createAccount(draft.email, password);
    await auth.signIn(draft.email, password);
    try {
      // Com a conta criada, carrega o que ela pode ler e valida de novo.
      await backend.reloadFromStore();
      final student = mutate(() => register(authUid: uid));
      // Grava o cadastro e recarrega já com o perfil de estudante.
      await backend.flush();
      await backend.reloadFromStore();
      _sessionUserId = student.id;
      _revision++;
      notifyListeners();
      // Melhor esforço: o cadastro vale mesmo se o envio do link falhar.
      try {
        await auth.sendEmailVerification();
      } on Object {
        // O Perfil permite reenviar depois.
      }
      return student;
    } on Object {
      await signOut();
      await auth.discardAccount(draft.email, password);
      rethrow;
    }
  }

  /// Motorista criado pelo administrador: a credencial vai para o provedor
  /// sem trocar a sessão do admin.
  Future<Driver> createDriver({
    required String name,
    required String phone,
    required String license,
    required String email,
    required String password,
    required bool active,
  }) async {
    final adminId = currentUser?.id;
    if (adminId == null) {
      throw const AppException('Sessão encerrada.', code: 'unauthenticated');
    }
    Driver create({bool dryRun = false, String? authUid}) =>
        backend.createDriver(
          adminId: adminId,
          name: name,
          phone: phone,
          license: license,
          email: email,
          password: password,
          active: active,
          dryRun: dryRun,
          authUid: authUid,
        );

    if (auth.isLocal) return mutate<Driver>(create);
    create(dryRun: true);
    final uid = await auth.createAccount(email, password);
    try {
      final driver = mutate<Driver>(() => create(authUid: uid));
      return driver;
    } on Object {
      await auth.discardAccount(email, password);
      rethrow;
    }
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = currentUser;
    if (user == null) {
      throw const AppException('Sessão encerrada.', code: 'unauthenticated');
    }
    LocalBackend.validateNewPassword(newPassword);
    if (auth.isLocal) {
      mutate(
        () => backend.changePassword(
          userId: user.id,
          currentPassword: currentPassword,
          newPassword: newPassword,
        ),
      );
      return;
    }
    await auth.changePassword(
      email: user.email,
      currentPassword: currentPassword,
      newPassword: newPassword,
    );
    mutate(() => backend.markPasswordChanged(user.id));
  }

  /// Administração atende o pedido de exclusão de dados (LGPD).
  void completeDataDeletion(String userId) {
    final adminId = currentUser?.id;
    if (adminId == null) {
      throw const AppException('Sessão encerrada.', code: 'unauthenticated');
    }
    mutate(
      () => backend.completeDataDeletion(adminId: adminId, userId: userId),
    );
  }

  Future<void> sendPasswordReset(String email) => auth.sendPasswordReset(email);

  /// O estudante exclui a própria conta (revoga o consentimento): confirma a
  /// senha, apaga os dados pessoais e, por último, a conta de acesso.
  Future<void> deleteOwnAccount(String password) async {
    final user = currentUser;
    if (user == null) {
      throw const AppException('Sessão encerrada.', code: 'unauthenticated');
    }
    await auth.verifyPassword(user.email, password);
    mutate(() => backend.deleteOwnAccount(user.id));
    // Só remove a conta de acesso depois de os dados saírem do servidor.
    await backend.flush(throwOnError: true);
    await auth.deleteCurrentAccount();
    _sessionUserId = null;
    _revision++;
    notifyListeners();
    await auth.signOut();
    if (!auth.isLocal) await backend.reloadFromStore();
  }

  /// Pedido do titular para excluir os próprios dados (LGPD).
  void requestDataDeletion() {
    final user = currentUser;
    if (user == null) {
      throw const AppException('Sessão encerrada.', code: 'unauthenticated');
    }
    mutate(() => backend.requestDataDeletion(user.id));
  }

  /// Restaura os dados fictícios (modo demonstração).
  Future<void> resetDemo() async {
    final adminId = currentUser?.id;
    if (adminId == null) {
      throw const AppException('Sessão encerrada.', code: 'unauthenticated');
    }
    await backend.resetDemo(adminId);
    _revision++;
    notifyListeners();
  }

  /// Executa uma mutação do backend e notifica a interface uma única vez.
  T mutate<T>(T Function() action) {
    final result = action();
    _revision++;
    notifyListeners();
    return result;
  }
}

final appControllerProvider = ChangeNotifierProvider<AppController>(
  (ref) =>
      AppController(ref.watch(backendProvider), ref.watch(authGatewayProvider)),
);

/// Catálogo administrativo do usuário logado, validado pelo backend.
/// Usa `read` para poder ser chamado também em callbacks; as telas já
/// observam [appControllerProvider] para reconstruir após mutações.
AdminCatalog adminCatalogOf(WidgetRef ref) {
  final controller = ref.read(appControllerProvider);
  final user = controller.currentUser;
  if (user == null) {
    throw const AppException('Sessão encerrada.', code: 'unauthenticated');
  }
  return controller.backend.adminCatalog(user.id);
}

/// Id do administrador logado (para operações que exigem quem pede).
String adminIdOf(WidgetRef ref) {
  final user = ref.read(appControllerProvider).currentUser;
  if (user == null) {
    throw const AppException('Sessão encerrada.', code: 'unauthenticated');
  }
  return user.id;
}
