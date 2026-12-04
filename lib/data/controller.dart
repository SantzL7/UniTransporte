import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../core/config.dart';
import '../core/telemetry.dart';
import 'auth_gateway.dart';
import 'transport_repository.dart';
import 'models.dart';
import 'store.dart';

/// Injetado no `main` com os dados já carregados do armazenamento local.
final backendProvider = Provider<TransportRepository>(
  (ref) => throw UnimplementedError('backendProvider não foi inicializado.'),
);

/// Provedor de identidade: local por padrão; o `main` troca pelo Firebase Auth
/// quando o app roda com `--dart-define=BACKEND=firebase`.
final authGatewayProvider = Provider<AuthGateway>(
  (ref) => LocalAuthGateway(ref.watch(backendProvider)),
);

final telemetryProvider = Provider<TelemetryService>(
  (ref) => const NoopTelemetry(),
);

/// Mantém a sessão em memória e notifica a interface após cada mutação.
/// O `ChangeNotifierProvider` garante que todas as telas leiam o mesmo
/// controlador e sejam reconstruídas quando o backend muda.
class AppController extends ChangeNotifier {
  AppController(
    this.backend,
    this.auth, [
    this.telemetry = const NoopTelemetry(),
  ]) {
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
      _notify();
    });
    _sync = backend.store.syncChanges.listen((_) => notifyListeners());
    _errors = backend.persistErrors.listen((error) {
      lastPersistenceError = error;
      _notify();
    });
    unawaited(_restoreTelemetry());
  }

  final TransportRepository backend;
  final AuthGateway auth;
  final TelemetryService telemetry;
  String? _sessionUserId;
  int _revision = 0;
  StreamSubscription<void>? _remote;
  StreamSubscription<SyncState>? _sync;
  StreamSubscription<Object>? _errors;
  int _writes = 0;
  bool _disposed = false;
  bool isRefreshing = false;
  Object? lastLoadError;
  Object? lastPersistenceError;
  _PendingMutation? _unconfirmed;
  final Map<Object, Object?> _recovered = {};
  final Map<Object, Future<dynamic>> _inFlightCommands = {};
  String? _deletionAuthorizedFor;

  bool get pendingWrites => _writes > 0;
  bool get isFromCache => backend.store.syncState.isFromCache;
  bool get hasPendingSync =>
      backend.store.syncState.hasPendingWrites ||
      backend.hasPendingFiles ||
      _unconfirmed != null;
  bool get telemetryAvailable => telemetry.available;
  bool get telemetryEnabled => telemetry.enabled;
  bool get supportsGoogleSignIn => auth.supportsGoogleSignIn;
  bool get usesGoogleIdentity => auth.usesGoogleIdentity;
  bool hasRecoveredResultFor(Object key) => _recovered.containsKey(key);
  bool get hasUnconfirmedChanges => _unconfirmed != null;
  bool get canDeleteOwnAccount =>
      currentUser != null &&
      (currentUser!.role != UserRole.admin ||
          backend.data.users.any(
            (user) =>
                user.id != currentUser!.id &&
                user.role == UserRole.admin &&
                user.status == AccountStatus.approved,
          ));

  void _notify() {
    if (!_disposed) super.notifyListeners();
  }

  int get revision => _revision;

  /// Falhas de gravação (sem conexão, permissão negada, sem espaço).
  Stream<Object> get persistErrors => backend.persistErrors;

  @override
  void dispose() {
    _disposed = true;
    _remote?.cancel();
    _sync?.cancel();
    _errors?.cancel();
    super.dispose();
  }

  Future<void> _restoreTelemetry() async {
    try {
      await telemetry.setConsent(currentUser?.telemetryAllowed ?? false);
    } on Object {
      // Falha no diagnóstico opcional não impede a sessão.
    }
  }

  Future<void> setTelemetryConsent(bool allowed) async {
    final user = currentUser;
    if (user == null) {
      throw const AppException('Sessão encerrada.', code: 'unauthenticated');
    }
    // Revogar interrompe a coleta imediatamente, mesmo sem conexão.
    if (!allowed) await telemetry.setConsent(false);
    await mutateAndPersist(
      () => backend.setTelemetryConsent(user.id, allowed),
      operationKey: 'telemetry-consent:${user.id}:$allowed',
    );
    await telemetry.setConsent(allowed);
    _notify();
  }

  Future<void> refreshData() async {
    if (isRefreshing) return;
    if (_unconfirmed != null || pendingWrites) {
      throw const AppException(
        'Confirme as alterações pendentes antes de atualizar.',
      );
    }
    isRefreshing = true;
    lastLoadError = null;
    _notify();
    try {
      await telemetry
          .trace('refresh_data', () => backend.reloadFromStore())
          .timeout(const Duration(seconds: 20));
    } catch (error) {
      lastLoadError = error;
      rethrow;
    } finally {
      isRefreshing = false;
      _notify();
    }
  }

  Future<T> _saving<T>(Future<T> Function() operation) async {
    _writes++;
    _notify();
    try {
      return await operation();
    } finally {
      _writes--;
      _notify();
    }
  }

  /// O mesmo formulário compartilha a operação em andamento, inclusive antes
  /// de chegar à persistência (por exemplo, durante a criação no Auth).
  Future<T> _singleFlight<T>(Object key, Future<T> Function() operation) {
    final existing = _inFlightCommands[key];
    if (existing != null) return existing.then((value) => value as T);
    if (_inFlightCommands.isNotEmpty) {
      return Future.error(
        const AppException(
          'Aguarde a operação em andamento antes de iniciar outra.',
          code: 'operation-in-progress',
        ),
      );
    }
    final completion = Completer<T>();
    _inFlightCommands[key] = completion.future;
    Future<T>.sync(operation).then(
      (value) {
        _inFlightCommands.remove(key);
        completion.complete(value);
      },
      onError: (Object error, StackTrace stack) {
        _inFlightCommands.remove(key);
        completion.completeError(error, stack);
      },
    );
    return completion.future;
  }

  Future<void> _flush() => backend
      .flush(throwOnError: true)
      .timeout(
        const Duration(seconds: 20),
        onTimeout: () => throw const AppException(
          'A gravação ainda não foi confirmada. Verifique a conexão e tente novamente.',
          code: 'pending-sync',
        ),
      );

  /// Mantém o resultado do comando enquanto o servidor não confirma a gravação.
  /// Repetir Salvar com a mesma chave nunca cria uma segunda entidade.
  Future<T> mutateAndPersist<T>(
    T Function() action, {
    Object? operationKey,
  }) async {
    if (operationKey != null && _recovered.containsKey(operationKey)) {
      return _recovered.remove(operationKey) as T;
    }
    final previous = _unconfirmed;
    if (previous != null) {
      if (operationKey == null || previous.key != operationKey) {
        throw const AppException(
          'Há uma gravação pendente. Use Tentar novamente antes de outra alteração.',
          code: 'pending-sync',
        );
      }
      await retryPersistence(rememberResult: false);
      return previous.result as T;
    }
    return _saving(() async {
      // Validações síncronas não viram falhas globais de persistência.
      final result = action();
      _revision++;
      _unconfirmed = _PendingMutation(operationKey, result);
      _notify();
      try {
        await telemetry.trace('persist_changes', _flush);
        _unconfirmed = null;
        lastPersistenceError = null;
        return result;
      } catch (error) {
        lastPersistenceError = error;
        rethrow;
      }
    });
  }

  Future<void> retryPersistence({bool rememberResult = true}) =>
      _saving(() async {
        final previous = _unconfirmed;
        try {
          await backend.retryPersistence().timeout(const Duration(seconds: 20));
          if (rememberResult &&
              previous?.key != null &&
              previous!.key is! String) {
            _recovered[previous.key!] = previous.result;
          }
          _unconfirmed = null;
          lastPersistenceError = null;
          _revision++;
        } catch (error) {
          lastPersistenceError = error;
          rethrow;
        }
      });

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
    _notify();
    return auth.emailVerified;
  }

  Future<void> signIn(String email, String password) => _saving(() async {
    _requireConfirmedIdentity();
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
    await _restoreTelemetry();
    _revision++;
    _notify();
  });

  Future<void> signInWithGoogle() => _saving(() async {
    _requireConfirmedIdentity();
    await auth.signInWithGoogle();
    try {
      await backend.reloadFromStore();
      final email = auth.currentEmail;
      if (email == null) {
        throw const AppException('A conta Google não informou e-mail.');
      }
      final user = backend.accountForEmail(email);
      _sessionUserId = user.id;
      if (user.mustChangePassword) {
        await mutateAndPersist(() => backend.markPasswordChanged(user.id));
      }
      backend.recordSession(user.id, signIn: true);
      await _flush();
      await _restoreTelemetry();
      _revision++;
      _notify();
    } catch (_) {
      await auth.signOut();
      _sessionUserId = null;
      try {
        await backend.reloadFromStore();
      } catch (_) {
        backend.data.replaceWith(AppData.empty());
      }
      rethrow;
    }
  });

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
    await backend.flush(throwOnError: true);
    await backend.reloadFromStore();
    return backend.accountForEmail(admin.email);
  }

  void _requireConfirmedIdentity() {
    if (_unconfirmed != null) {
      throw const AppException(
        'Confirme as alterações pendentes antes de trocar de conta.',
        code: 'pending-sync',
      );
    }
  }

  Future<void> signOut() async {
    if (_unconfirmed != null) {
      throw const AppException(
        'Confirme ou recupere as alterações pendentes antes de sair.',
        code: 'pending-sync',
      );
    }
    try {
      await telemetry.setConsent(false);
    } on Object {
      /* opcional */
    }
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
    _deletionAuthorizedFor = null;
    _recovered.clear();
    _revision++;
    _notify();
    await auth.signOut();
    if (!auth.isLocal) {
      try {
        await backend.reloadFromStore();
      } catch (_) {
        backend.data.replaceWith(AppData.empty());
      }
    }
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
    Object? operationKey,
  }) => _singleFlight(
    operationKey ?? 'register:${email.trim().toLowerCase()}',
    () => _saving(() async {
      final key = operationKey ?? 'register:${email.trim().toLowerCase()}';
      if (_unconfirmed?.key == key || _recovered.containsKey(key)) {
        final student = await mutateAndPersist<UserAccount>(
          () => throw StateError('Comando já executado.'),
          operationKey: key,
        );
        _sessionUserId = student.id;
        if (!auth.isLocal) await backend.reloadFromStore();
        try {
          await auth.sendEmailVerification();
        } on Object {
          /* pode reenviar no Perfil */
        }
        _notify();
        return student;
      }
      if (_unconfirmed != null) {
        throw const AppException(
          'Confirme a gravação pendente antes de criar outra conta.',
        );
      }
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
        final student = await mutateAndPersist(register, operationKey: key);
        await signIn(student.email, password);
        return student;
      }
      final draft = register(dryRun: true);
      final uid = await auth.createAccount(draft.email, password);
      await auth.signIn(draft.email, password);
      var committed = false;
      try {
        // Com a conta criada, carrega o que ela pode ler e valida de novo.
        await backend.reloadFromStore();
        final student = await mutateAndPersist(
          () => register(authUid: uid),
          operationKey: key,
        );
        committed = true;
        _recovered[key] = student;
        _sessionUserId = student.id;
        // Grava o cadastro e recarrega já com o perfil de estudante.
        await backend.flush(throwOnError: true);
        await backend.reloadFromStore();
        _sessionUserId = student.id;
        _revision++;
        _notify();
        // Melhor esforço: o cadastro vale mesmo se o envio do link falhar.
        try {
          await auth.sendEmailVerification();
        } on Object {
          // O Perfil permite reenviar depois.
        }
        _recovered.remove(key);
        return student;
      } on Object {
        // Não apaga uma credencial se a gravação pode estar na fila offline.
        if (!committed && _unconfirmed == null) {
          await signOut();
          await auth.discardAccount(draft.email, password);
        }
        rethrow;
      }
    }),
  );

  /// Motorista criado pelo administrador: a credencial vai para o provedor
  /// sem trocar a sessão do admin.
  Future<Driver> createDriver({
    required String name,
    required String phone,
    required String license,
    required String email,
    required String password,
    required bool active,
    Object? operationKey,
  }) => _singleFlight(
    operationKey ?? 'create-driver:${email.trim().toLowerCase()}',
    () => _saving(() async {
      final key = operationKey ?? 'create-driver:${email.trim().toLowerCase()}';
      if (_unconfirmed?.key == key || _recovered.containsKey(key)) {
        return mutateAndPersist<Driver>(
          () => throw StateError('Comando já executado.'),
          operationKey: key,
        );
      }
      if (_unconfirmed != null) {
        throw const AppException(
          'Confirme a gravação pendente antes de cadastrar outro motorista.',
        );
      }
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

      if (auth.isLocal) {
        return mutateAndPersist<Driver>(create, operationKey: key);
      }
      create(dryRun: true);
      final uid = await auth.createAccount(email, password);
      try {
        final driver = await mutateAndPersist<Driver>(
          () => create(authUid: uid),
          operationKey: key,
        );
        return driver;
      } on Object {
        if (_unconfirmed == null) await auth.discardAccount(email, password);
        rethrow;
      }
    }),
  );

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    Object? operationKey,
  }) => _singleFlight(
    operationKey ?? 'password-change:${currentUser?.id}',
    () => _saving(() async {
      final user = currentUser;
      if (user == null) {
        throw const AppException('Sessão encerrada.', code: 'unauthenticated');
      }
      final key = operationKey ?? 'password:${user.id}';
      if (_unconfirmed?.key == key || _recovered.containsKey(key)) {
        await mutateAndPersist<void>(() {}, operationKey: key);
        return;
      }
      PasswordPolicy.validateNewPassword(newPassword);
      if (auth.isLocal) {
        await mutateAndPersist(
          () => backend.changePassword(
            userId: user.id,
            currentPassword: currentPassword,
            newPassword: newPassword,
          ),
          operationKey: key,
        );
        return;
      }
      await auth.changePassword(
        email: user.email,
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
      await mutateAndPersist(
        () => backend.markPasswordChanged(user.id),
        operationKey: key,
      );
    }),
  );

  /// Administração atende o pedido de exclusão de dados (LGPD).
  Future<void> completeDataDeletion(String userId) async {
    final adminId = currentUser?.id;
    if (adminId == null) {
      throw const AppException('Sessão encerrada.', code: 'unauthenticated');
    }
    await mutateAndPersist(
      () => backend.completeDataDeletion(adminId: adminId, userId: userId),
      operationKey: 'delete-data:$userId',
    );
  }

  Future<void> sendPasswordReset(String email) => auth.sendPasswordReset(email);

  /// O estudante exclui a própria conta (revoga o consentimento): confirma a
  /// senha, apaga os dados pessoais e, por último, a conta de acesso.
  Future<void> deleteOwnAccount(String password) => _saving(() async {
    final user = currentUser;
    if (user == null) {
      throw const AppException('Sessão encerrada.', code: 'unauthenticated');
    }
    if (_deletionAuthorizedFor != user.id) {
      if (usesGoogleIdentity) {
        await auth.reauthenticateGoogle();
      } else {
        await auth.verifyPassword(auth.currentEmail ?? user.email, password);
      }
      _deletionAuthorizedFor = user.id;
    }
    try {
      await telemetry.setConsent(false);
    } on Object {
      /* opcional */
    }
    if (user.anonymizedAtUtc == null) {
      await mutateAndPersist(
        () => backend.deleteOwnAccount(user.id),
        operationKey: 'delete-own:${user.id}',
      );
    } else if (_unconfirmed != null) {
      await retryPersistence(rememberResult: false);
    }
    // Só remove a conta de acesso depois de os dados saírem do servidor.
    await backend.flush(throwOnError: true);
    await auth.deleteCurrentAccount();
    _deletionAuthorizedFor = null;
    _sessionUserId = null;
    _revision++;
    _notify();
    await auth.signOut();
    if (!auth.isLocal) await backend.reloadFromStore();
  });

  /// Pedido do titular para excluir os próprios dados (LGPD).
  Future<void> requestDataDeletion() async {
    final user = currentUser;
    if (user == null) {
      throw const AppException('Sessão encerrada.', code: 'unauthenticated');
    }
    await mutateAndPersist(
      () => backend.requestDataDeletion(user.id),
      operationKey: 'request-deletion:${user.id}',
    );
  }

  /// Restaura os dados fictícios (modo demonstração).
  Future<void> resetDemo() => _saving(() async {
    final adminId = currentUser?.id;
    if (adminId == null) {
      throw const AppException('Sessão encerrada.', code: 'unauthenticated');
    }
    await backend.resetDemo(adminId);
    _revision++;
    _notify();
  });

  /// Executa uma mutação do backend e notifica a interface uma única vez.
  T mutate<T>(T Function() action) {
    final result = action();
    _revision++;
    _notify();
    return result;
  }
}

final appControllerProvider = ChangeNotifierProvider<AppController>(
  (ref) => AppController(
    ref.watch(backendProvider),
    ref.watch(authGatewayProvider),
    ref.watch(telemetryProvider),
  ),
);

class _PendingMutation {
  const _PendingMutation(this.key, this.result);
  final Object? key;
  final Object? result;
}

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
