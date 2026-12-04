import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../core/config.dart';
import '../auth_gateway.dart';
import '../store.dart';

/// Login, cadastro e sessão pelo Firebase Auth.
///
/// - Sem ninguém logado, o app lê só o catálogo público (faculdades e contas
///   fictícias). O restante do banco exige conta (veja firestore.rules).
/// - Contas novas são criadas numa segunda instância do Firebase
///   ([_creator]), para o administrador não perder a própria sessão ao
///   cadastrar um motorista.
class FirebaseAuthGateway extends AuthGateway {
  FirebaseAuthGateway(this._auth, this._creator);

  final FirebaseAuth _auth;
  final FirebaseAuth _creator;
  Future<void>? _googleInitialization;

  @override
  bool get supportsGoogleSignIn => firebaseCloud && googleSignInConfigured;
  @override
  bool get usesGoogleIdentity =>
      _auth.currentUser?.providerData.any(
        (provider) => provider.providerId == 'google.com',
      ) ??
      false;

  Future<OAuthCredential> _googleCredential() async {
    _googleInitialization ??= GoogleSignIn.instance.initialize(
      serverClientId: googleServerClientId.isEmpty
          ? null
          : googleServerClientId,
    );
    await _googleInitialization;
    final account = await GoogleSignIn.instance.authenticate();
    return GoogleAuthProvider.credential(
      idToken: account.authentication.idToken,
    );
  }

  @override
  Future<void> signInWithGoogle() async {
    if (!supportsGoogleSignIn) return super.signInWithGoogle();
    try {
      if (kIsWeb) {
        await _auth.signInWithPopup(GoogleAuthProvider());
      } else {
        await _auth.signInWithCredential(await _googleCredential());
      }
    } on FirebaseAuthException catch (error) {
      throw _translate(error);
    } on GoogleSignInException {
      throw const AppException(
        'Login Google cancelado ou indisponível. Tente novamente.',
        code: 'auth',
      );
    }
  }

  @override
  Future<void> reauthenticateGoogle() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AppException('Sessão encerrada.', code: 'unauthenticated');
    }
    await _guard(() async {
      if (kIsWeb) {
        await user.reauthenticateWithPopup(GoogleAuthProvider());
      } else {
        await user.reauthenticateWithCredential(await _googleCredential());
      }
    });
  }

  @override
  bool get isLocal => false;

  @override
  String? get currentUid => _auth.currentUser?.uid;

  @override
  String? get currentEmail => _auth.currentUser?.email;

  @override
  String? get restoredEmail {
    final user = _auth.currentUser;
    if (user == null || user.isAnonymous) return null;
    return user.email;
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
  Future<String?> createAccount(String email, String password) async {
    final normalized = email.trim().toLowerCase();
    try {
      final credential = await _creator.createUserWithEmailAndPassword(
        email: normalized,
        password: password,
      );
      return credential.user?.uid;
    } on FirebaseAuthException catch (error) {
      if (error.code != 'email-already-in-use') throw _translate(error);
      // A credencial pode ter sobrado de uma demonstração restaurada: se a
      // senha confere, reaproveita.
      try {
        final credential = await _creator.signInWithEmailAndPassword(
          email: normalized,
          password: password,
        );
        return credential.user?.uid;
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
  Future<void> signOut() => _auth.signOut();

  @override
  Future<void> changePassword({
    required String email,
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AppException('Sessão encerrada.', code: 'unauthenticated');
    }
    // O Firebase exige login recente para trocar a senha: confirma a atual.
    try {
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(
          email: email.trim().toLowerCase(),
          password: currentPassword,
        ),
      );
    } on FirebaseAuthException catch (error) {
      final translated = _translate(error);
      throw translated.code == 'auth'
          ? const AppException('Senha atual incorreta.', code: 'auth')
          : translated;
    }
    await _guard(() => user.updatePassword(newPassword));
  }

  @override
  Future<void> verifyPassword(String email, String password) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AppException('Sessão encerrada.', code: 'unauthenticated');
    }
    try {
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(
          email: email.trim().toLowerCase(),
          password: password,
        ),
      );
    } on FirebaseAuthException catch (error) {
      final translated = _translate(error);
      throw translated.code == 'auth'
          ? const AppException('Senha incorreta.', code: 'auth')
          : translated;
    }
  }

  @override
  bool get emailVerified => _auth.currentUser?.emailVerified ?? false;

  @override
  Future<void> sendEmailVerification() async {
    final user = _auth.currentUser;
    if (user == null || user.emailVerified) return;
    await _guard(user.sendEmailVerification);
  }

  @override
  Future<void> reloadAccount() async {
    final user = _auth.currentUser;
    if (user == null) return;
    await _guard(user.reload);
  }

  @override
  Future<void> deleteCurrentAccount() async {
    final user = _auth.currentUser;
    if (user == null) return;
    await _guard(user.delete);
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim().toLowerCase());
    } on FirebaseAuthException catch (error) {
      // Não revela se o e-mail tem conta: só falhas de rede viram erro.
      if (error.code == 'network-request-failed') throw _translate(error);
    }
  }

  /// Cria as credenciais das contas fictícias (mantém as que já existem) e
  /// devolve o uid de cada e-mail.
  Future<Map<String, String>> ensureDemoAccounts(
    Map<String, String> credentials,
  ) async {
    final uids = <String, String>{};
    for (final entry in credentials.entries) {
      UserCredential credential;
      try {
        credential = await _creator.createUserWithEmailAndPassword(
          email: entry.key,
          password: entry.value,
        );
      } on FirebaseAuthException catch (error) {
        if (error.code != 'email-already-in-use') rethrow;
        credential = await _creator.signInWithEmailAndPassword(
          email: entry.key,
          password: entry.value,
        );
      }
      final uid = credential.user?.uid;
      if (uid != null) uids[entry.key] = uid;
    }
    await _creator.signOut();
    return uids;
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
