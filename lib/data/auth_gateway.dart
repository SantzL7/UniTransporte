import 'transport_repository.dart';
import 'store.dart';

/// Provedor de identidade. Valida credenciais e cria contas; o perfil, o
/// status e as permissões continuam no backend.
abstract class AuthGateway {
  bool get supportsGoogleSignIn => false;
  bool get usesGoogleIdentity => false;
  Future<void> signInWithGoogle() async => throw const AppException(
    'Login Google indisponível nesta configuração.',
    code: 'unavailable',
  );
  Future<void> reauthenticateGoogle() async => throw const AppException(
    'Reautenticação Google indisponível.',
    code: 'unavailable',
  );

  /// Valida e-mail e senha. Lança [AppException] (`auth`) se inválidos.
  Future<void> signIn(String email, String password);

  /// Cria a credencial de uma conta nova sem trocar a sessão atual (o admin
  /// continua logado ao criar um motorista). Devolve o uid no provedor.
  Future<String?> createAccount(String email, String password);

  /// Conta logada no provedor (nulo no modo local).
  String? get currentUid;
  String? get currentEmail;

  /// Remove uma credencial criada por [createAccount] quando o cadastro no
  /// backend não pôde ser concluído.
  Future<void> discardAccount(String email, String password);

  Future<void> signOut();

  /// Troca a senha da conta logada, conferindo a senha atual.
  Future<void> changePassword({
    required String email,
    required String currentPassword,
    required String newPassword,
  });

  /// Envia o link de redefinição de senha para o e-mail.
  Future<void> sendPasswordReset(String email);

  /// Indica se o e-mail da conta logada já foi verificado. No modo local,
  /// sempre verdadeiro.
  bool get emailVerified;

  /// Envia (ou reenvia) o e-mail de verificação da conta logada.
  Future<void> sendEmailVerification();

  /// Recarrega a conta do provedor para conferir se o e-mail foi verificado.
  Future<void> reloadAccount();

  /// Confirma a senha da conta logada (antes de uma ação irreversível).
  Future<void> verifyPassword(String email, String password);

  /// Exclui a conta logada no provedor de identidade.
  Future<void> deleteCurrentAccount();

  /// E-mail da sessão salva pelo provedor (o app reabre já logado).
  String? get restoredEmail;

  /// Indica se a senha é conferida pelo próprio backend local.
  bool get isLocal;
}

/// Sem provedor externo: a senha é conferida pelo [TransportRepository].
class LocalAuthGateway extends AuthGateway {
  LocalAuthGateway(this.backend);

  final TransportRepository backend;

  @override
  bool get isLocal => true;

  @override
  Future<void> signIn(String email, String password) async =>
      backend.authenticate(email, password);

  @override
  Future<String?> createAccount(String email, String password) async => null;

  @override
  String? get currentUid => null;

  @override
  String? get currentEmail => null;

  @override
  Future<void> discardAccount(String email, String password) async {}

  @override
  Future<void> signOut() async {}

  /// No modo local a troca é feita pelo [TransportRepository.changePassword].
  @override
  Future<void> changePassword({
    required String email,
    required String currentPassword,
    required String newPassword,
  }) async {}

  @override
  Future<void> sendPasswordReset(String email) async {
    throw const AppException(
      'Sem envio de e-mail no modo local. Procure a administração do '
      'transporte para redefinir a senha.',
      code: 'unavailable',
    );
  }

  @override
  Future<void> verifyPassword(String email, String password) async =>
      backend.authenticate(email, password);

  @override
  bool get emailVerified => true;

  @override
  Future<void> sendEmailVerification() async {}

  @override
  Future<void> reloadAccount() async {}

  @override
  Future<void> deleteCurrentAccount() async {}

  @override
  String? get restoredEmail => null;
}
