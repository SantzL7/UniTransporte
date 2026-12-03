import 'backend.dart';
import 'store.dart';

/// Provedor de identidade. Valida credenciais e cria contas; o perfil, o
/// status e as permissões continuam no backend.
abstract class AuthGateway {
  /// Valida e-mail e senha. Lança [AppException] (`auth`) se inválidos.
  Future<void> signIn(String email, String password);

  /// Cria a credencial de uma conta nova sem trocar a sessão atual (o admin
  /// continua logado ao criar um motorista).
  Future<void> createAccount(String email, String password);

  /// Remove uma credencial criada por [createAccount] quando o cadastro no
  /// backend não pôde ser concluído.
  Future<void> discardAccount(String email, String password);

  Future<void> signOut();

  /// E-mail da sessão salva pelo provedor (o app reabre já logado).
  String? get restoredEmail;

  /// Indica se a senha é conferida pelo próprio backend local.
  bool get isLocal;
}

/// Sem provedor externo: a senha é conferida pelo [LocalBackend].
class LocalAuthGateway implements AuthGateway {
  LocalAuthGateway(this.backend);

  final LocalBackend backend;

  @override
  bool get isLocal => true;

  @override
  Future<void> signIn(String email, String password) async =>
      backend.authenticate(email, password);

  @override
  Future<void> createAccount(String email, String password) async {}

  @override
  Future<void> discardAccount(String email, String password) async {}

  @override
  Future<void> signOut() async {}

  @override
  String? get restoredEmail => null;
}
