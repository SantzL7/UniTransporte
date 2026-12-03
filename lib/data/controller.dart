import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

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

  Future<void> signIn(String email, String password) async {
    final UserAccount user;
    if (auth.isLocal) {
      user = backend.authenticate(email, password);
    } else {
      await auth.signIn(email, password);
      try {
        await backend.reloadFromStore();
        user = backend.accountForEmail(email);
      } on AppException {
        await signOut();
        rethrow;
      }
    }
    _sessionUserId = user.id;
    _revision++;
    notifyListeners();
  }

  Future<void> signOut() async {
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
  }) async {
    UserAccount register({bool dryRun = false}) => backend.registerStudent(
      name: name,
      email: email,
      phone: phone,
      password: password,
      collegeId: collegeId,
      documents: documents,
      dryRun: dryRun,
    );

    if (auth.isLocal) {
      final student = mutate(register);
      await signIn(student.email, password);
      return student;
    }
    final draft = register(dryRun: true);
    await auth.createAccount(draft.email, password);
    await auth.signIn(draft.email, password);
    try {
      // Com a conta criada, carrega o banco completo e valida de novo.
      await backend.reloadFromStore();
      final student = mutate(register);
      _sessionUserId = student.id;
      _revision++;
      notifyListeners();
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
    Driver create({bool dryRun = false}) => backend.createDriver(
      adminId: adminId,
      name: name,
      phone: phone,
      license: license,
      email: email,
      password: password,
      active: active,
      dryRun: dryRun,
    );

    if (auth.isLocal) return mutate<Driver>(create);
    create(dryRun: true);
    await auth.createAccount(email, password);
    try {
      final driver = mutate<Driver>(create);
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
  }

  Future<void> sendPasswordReset(String email) => auth.sendPasswordReset(email);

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
