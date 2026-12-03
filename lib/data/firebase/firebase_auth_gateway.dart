import 'package:firebase_auth/firebase_auth.dart';

import '../auth_gateway.dart';
import '../store.dart';

/// Login, cadastro e sessão pelo Firebase Auth.
///
/// - Sem ninguém logado, o app fica numa sessão anônima, que só pode ler
///   (veja firestore.rules). Gravar exige conta com e-mail e senha.
/// - Contas novas são criadas numa segunda instância do Firebase
///   ([_creator]), para o administrador não perder a própria sessão ao
///   cadastrar um motorista.
class FirebaseAuthGateway implements AuthGateway {
  FirebaseAuthGateway(this._auth, this._creator);

  final FirebaseAuth _auth;
  final FirebaseAuth _creator;

  @override
  bool get isLocal => false;

  @override
  String? get restoredEmail {
    final user = _auth.currentUser;
    if (user == null || user.isAnonymous) return null;
    return user.email;
  }

  /// Garante uma sessão (anônima, se ninguém estiver logado).
  Future<void> ensureSession() async {
    if (_auth.currentUser == null) {
      await _guard(() => _auth.signInAnonymously());
    }
  }

  @override
  Future<void> signIn(String email, String password) async {
    await _guard(
      () => _auth.signInWithEmailAndPassword(
        email: email.trim().toLowerCase(),
        password: password,
      ),
    );
  }

  @override
  Future<void> createAccount(String email, String password) async {
    final normalized = email.trim().toLowerCase();
    try {
      await _creator.createUserWithEmailAndPassword(
        email: normalized,
        password: password,
      );
    } on FirebaseAuthException catch (error) {
      if (error.code != 'email-already-in-use') throw _translate(error);
      // A credencial pode ter sobrado de uma demonstração restaurada: se a
      // senha confere, reaproveita.
      try {
        await _creator.signInWithEmailAndPassword(
          email: normalized,
          password: password,
        );
      } on FirebaseAuthException {
        throw const AppException(
          'Já existe uma conta com este e-mail.',
          code: 'email-in-use',
        );
      }
    } finally {
      await _creator.signOut();
    }
  }

  @override
  Future<void> discardAccount(String email, String password) async {
    try {
      final credential = await _creator.signInWithEmailAndPassword(
        email: email.trim().toLowerCase(),
        password: password,
      );
      await credential.user?.delete();
    } on Object {
      // Melhor esforço: a credencial sem perfil não dá acesso a nada.
    } finally {
      await _creator.signOut();
    }
  }

  @override
  Future<void> signOut() async {
    await _auth.signOut();
    await ensureSession();
  }

  /// Cria as credenciais das contas fictícias (ignora as que já existem).
  Future<void> ensureDemoAccounts(Map<String, String> credentials) async {
    for (final entry in credentials.entries) {
      try {
        await _creator.createUserWithEmailAndPassword(
          email: entry.key,
          password: entry.value,
        );
      } on FirebaseAuthException catch (error) {
        if (error.code != 'email-already-in-use') rethrow;
      }
    }
    await _creator.signOut();
  }

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FirebaseAuthException catch (error) {
      throw _translate(error);
    }
  }

  static AppException _translate(FirebaseAuthException error) =>
      switch (error.code) {
        'invalid-credential' ||
        'wrong-password' ||
        'user-not-found' ||
        'invalid-email' ||
        'user-disabled' => const AppException(
          'E-mail ou senha inválidos.',
          code: 'auth',
        ),
        'email-already-in-use' => const AppException(
          'Já existe uma conta com este e-mail.',
          code: 'email-in-use',
        ),
        'weak-password' => const AppException(
          'A senha deve ter pelo menos 6 caracteres.',
          code: 'validation',
        ),
        'network-request-failed' => const AppException(
          'Sem conexão com o servidor. Verifique a rede e tente de novo.',
          code: 'unavailable',
        ),
        'too-many-requests' => const AppException(
          'Muitas tentativas. Aguarde um pouco e tente de novo.',
          code: 'unavailable',
        ),
        _ => AppException(
          'Falha na autenticação (${error.code}).',
          code: 'auth',
        ),
      };
}
