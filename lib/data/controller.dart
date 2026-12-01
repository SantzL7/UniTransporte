import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import 'backend.dart';
import 'models.dart';
import 'store.dart';

/// Injetado no `main` com os dados já carregados do armazenamento local.
final backendProvider = Provider<LocalBackend>(
  (ref) => throw UnimplementedError('backendProvider não foi inicializado.'),
);

/// Mantém a sessão em memória e notifica a interface após cada mutação.
/// O `ChangeNotifierProvider` garante que todas as telas leiam o mesmo
/// controlador e sejam reconstruídas quando o backend muda.
class AppController extends ChangeNotifier {
  AppController(this.backend);

  final LocalBackend backend;
  String? _sessionUserId;
  int _revision = 0;

  int get revision => _revision;

  UserAccount? get currentUser {
    final id = _sessionUserId;
    if (id == null) return null;
    for (final user in backend.data.users) {
      if (user.id == id) return user;
    }
    return null;
  }

  void signIn(String email, String password) {
    final user = backend.authenticate(email, password);
    _sessionUserId = user.id;
    _revision++;
    notifyListeners();
  }

  void signOut() {
    _sessionUserId = null;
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
  (ref) => AppController(ref.watch(backendProvider)),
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
