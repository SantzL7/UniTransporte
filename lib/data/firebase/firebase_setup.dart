import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

import '../../core/config.dart';
import '../document_store.dart';
import 'firebase_auth_gateway.dart';
import 'firestore_store.dart';
import 'storage_document_store.dart';

/// Serviços do Firebase já ligados ao Emulator Suite.
class FirebaseServices {
  const FirebaseServices({
    required this.auth,
    required this.store,
    required this.documents,
  });

  final FirebaseAuthGateway auth;
  final FirestoreStore store;
  final DocumentStore documents;
}

/// Opções de um projeto `demo-*`: o Emulator Suite não confere a chave nem o
/// app id, e nenhuma credencial real é necessária ou versionada.
FirebaseOptions get _demoOptions => FirebaseOptions(
  apiKey: 'demo-api-key',
  appId: kIsWeb
      ? '1:000000000000:web:0000000000000000'
      : '1:000000000000:android:0000000000000000',
  messagingSenderId: '000000000000',
  projectId: firebaseProjectId,
  storageBucket: '$firebaseProjectId.appspot.com',
);

String get emulatorHost {
  if (firebaseHostOverride.isNotEmpty) return firebaseHostOverride;
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return '10.0.2.2'; // o computador visto de dentro do emulador Android
  }
  return 'localhost';
}

/// Opções do projeto real, vindas de `--dart-define-from-file` (arquivo
/// fora do Git). A chave de API do Firebase identifica o projeto e não é
/// segredo; a proteção dos dados vem das regras de segurança.
FirebaseOptions get _cloudOptions {
  if (firebaseApiKey.isEmpty || firebaseProjectId.startsWith('demo-')) {
    throw StateError(
      'FIREBASE_ENV=cloud exige FIREBASE_PROJECT, FIREBASE_API_KEY e os '
      'ids dos apps (veja o README).',
    );
  }
  return FirebaseOptions(
    apiKey: firebaseApiKey,
    appId: kIsWeb ? firebaseWebAppId : firebaseAndroidAppId,
    messagingSenderId: firebaseSenderId,
    projectId: firebaseProjectId,
    authDomain: firebaseAuthDomain.isEmpty
        ? '$firebaseProjectId.firebaseapp.com'
        : firebaseAuthDomain,
    storageBucket: '$firebaseProjectId.firebasestorage.app',
  );
}

Future<FirebaseServices> initFirebase() async {
  final cloud = firebaseCloud;
  final options = cloud ? _cloudOptions : _demoOptions;
  final app = Firebase.apps.any((app) => app.name == '[DEFAULT]')
      ? Firebase.app()
      : await Firebase.initializeApp(options: options);
  // Segunda instância só para criar contas sem trocar a sessão atual.
  final creatorApp = Firebase.apps.any((app) => app.name == 'cadastro')
      ? Firebase.app('cadastro')
      : await Firebase.initializeApp(name: 'cadastro', options: options);

  final auth = FirebaseAuth.instanceFor(app: app);
  final creatorAuth = FirebaseAuth.instanceFor(app: creatorApp);
  final firestore = FirebaseFirestore.instanceFor(app: app);
  // Comprovantes só quando o cadastro pede documentos (no piloto, não).
  final DocumentStore documents;

  if (cloud) {
    documents = documentsEnabled
        ? StorageDocumentStore(FirebaseStorage.instanceFor(app: app))
        : MemoryDocumentStore();
  } else {
    final host = emulatorHost;
    // No navegador, uma sessão salva é restaurada antes da conexão com o
    // emulador e passaria a usar o servidor real do Google. Por isso, na
    // web e com o emulador a sessão fica só em memória.
    if (kIsWeb) {
      await auth.setPersistence(Persistence.NONE);
      await creatorAuth.setPersistence(Persistence.NONE);
    }
    await auth.useAuthEmulator(host, 9099);
    await creatorAuth.useAuthEmulator(host, 9099);
    firestore.useFirestoreEmulator(host, 8080);
    final storage = FirebaseStorage.instanceFor(app: app);
    await storage.useStorageEmulator(host, 9199);
    documents = StorageDocumentStore(storage);
  }

  final gateway = FirebaseAuthGateway(auth, creatorAuth);
  // Uma sessão salva de uma conta que não existe mais (banco do emulador
  // recriado, conta excluída) não pode travar a abertura do app.
  final restored = auth.currentUser;
  if (restored != null) {
    try {
      if (restored.isAnonymous) throw StateError('sessão anônima');
      await restored.reload().timeout(const Duration(seconds: 8));
    } on FirebaseAuthException catch (error) {
      if (error.code == 'user-not-found' ||
          error.code == 'user-disabled' ||
          error.code == 'invalid-user-token' ||
          error.code == 'user-token-expired') {
        await auth.signOut();
      }
    } on Object {
      // Sem rede, mantém a sessão e os dados sincronizados no cache.
    }
  }

  return FirebaseServices(
    auth: gateway,
    store: FirestoreStore(firestore, auth),
    documents: documents,
  );
}
