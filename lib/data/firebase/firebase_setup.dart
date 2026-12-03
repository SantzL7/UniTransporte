import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

import '../../core/config.dart';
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
  final StorageDocumentStore documents;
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

Future<FirebaseServices> initFirebase() async {
  final app = await Firebase.initializeApp(options: _demoOptions);
  // Segunda instância só para criar contas sem trocar a sessão atual.
  final creatorApp = await Firebase.initializeApp(
    name: 'cadastro',
    options: _demoOptions,
  );
  final host = emulatorHost;

  final auth = FirebaseAuth.instanceFor(app: app);
  final creatorAuth = FirebaseAuth.instanceFor(app: creatorApp);
  await auth.useAuthEmulator(host, 9099);
  await creatorAuth.useAuthEmulator(host, 9099);

  final firestore = FirebaseFirestore.instanceFor(app: app);
  firestore.useFirestoreEmulator(host, 8080);

  final storage = FirebaseStorage.instanceFor(app: app);
  await storage.useStorageEmulator(host, 9199);

  final gateway = FirebaseAuthGateway(auth, creatorAuth);
  if (kIsWeb) {
    // No navegador a sessão salva é restaurada de forma assíncrona.
    await auth.authStateChanges().first;
  }
  await gateway.ensureSession();

  return FirebaseServices(
    auth: gateway,
    store: FirestoreStore(firestore),
    documents: StorageDocumentStore(storage),
  );
}
