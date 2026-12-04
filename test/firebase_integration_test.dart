// Integração opcional do adaptador Dart real com Auth/Firestore/Storage.
// Inicie uma Emulator Suite exclusiva com --project demo-unitransporte-adapter:
// flutter test --platform chrome --dart-define=FIREBASE_INTEGRATION=true \
//   --dart-define=BACKEND=firebase --dart-define=DEMO_MODE=true \
//   --dart-define=FIREBASE_PROJECT=demo-unitransporte-adapter \
//   test/firebase_integration_test.dart
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unitransporte/core/config.dart';
import 'package:unitransporte/data/firebase/firestore_store.dart';
import 'package:unitransporte/data/firebase/storage_document_store.dart';
import 'package:unitransporte/data/models.dart';
import 'package:unitransporte/main.dart' as application;

const _enabled = bool.fromEnvironment('FIREBASE_INTEGRATION');
const _project = 'demo-unitransporte-adapter';
const _password = 'integracao123';

class _Client {
  _Client(this.app, this.auth, this.db, this.files)
    : store = FirestoreStore(db, auth);

  final FirebaseApp app;
  final FirebaseAuth auth;
  final FirebaseFirestore db;
  final StorageDocumentStore files;
  final FirestoreStore store;

  static Future<_Client> connect(String name) async {
    final app = await Firebase.initializeApp(
      name: name,
      options: const FirebaseOptions(
        apiKey: 'demo-api-key',
        appId: '1:000000000000:web:0000000000000000',
        messagingSenderId: '000000000000',
        projectId: _project,
        storageBucket: '$_project.appspot.com',
      ),
    );
    final auth = FirebaseAuth.instanceFor(app: app);
    await auth.setPersistence(Persistence.NONE);
    await auth.useAuthEmulator('127.0.0.1', 9099);
    final db = FirebaseFirestore.instanceFor(app: app);
    db.useFirestoreEmulator('127.0.0.1', 8080);
    final storage = FirebaseStorage.instanceFor(app: app);
    await storage.useStorageEmulator('127.0.0.1', 9199);
    return _Client(app, auth, db, StorageDocumentStore(storage));
  }
}

void main() {
  if (!_enabled || !kIsWeb) {
    test(
      'adaptador Firebase: integração opt-in no Chrome e emuladores',
      () {},
      skip: 'Use --platform chrome e --dart-define=FIREBASE_INTEGRATION=true.',
    );
    return;
  }
  TestWidgetsFlutterBinding.ensureInitialized();
  final clients = <_Client>[];
  _Client? administrator;

  Future<_Client> connect(String name) async {
    final client = await _Client.connect(name);
    clients.add(client);
    return client;
  }

  tearDownAll(() async {
    for (final client in clients.reversed) {
      await client.auth.signOut();
      await client.app.delete();
    }
  });

  test(
    'primeiro uso real persiste metadados antes de enviar comprovantes',
    () async {
      expect(
        firebaseProjectId,
        _project,
        reason: 'O teste deve usar o projeto isolado da Emulator Suite.',
      );
      expect(useFirebase, isTrue);
      expect(firebaseCloud, isFalse);
      expect(demoMode, isTrue);

      // Usa o bootstrap da aplicação, não uma reprodução da ordem de operações.
      // A regra real do Storage recusa o upload sem o metadado no Firestore.
      await application.createApplication();
      final admin = await connect('integration-verifier');
      administrator = admin;
      await admin.auth.signInWithEmailAndPassword(
        email: 'admin@unitransporte.demo',
        password: 'admin123',
      );
      final data = AppData.decode((await admin.store.load())!);
      expect(data.documents, isNotEmpty);
      expect(data.trips, isNotEmpty);
      expect(
        (await admin.db
                .doc('meta/estado')
                .get(const GetOptions(source: Source.server)))
            .data()?['version'],
        AppData.schemaVersion,
      );
      for (final document in data.documents) {
        final bytes = await admin.files.get(document.id);
        expect(
          bytes,
          isNotNull,
          reason: 'Arquivo ${document.id} não foi enviado.',
        );
        expect(bytes!.length, document.sizeBytes);
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'gravação negada não suja _known: retry do mesmo payload chega ao servidor',
    () async {
      final admin = administrator!;
      final writer = await connect('integration-retry');
      final credential = await writer.auth.createUserWithEmailAndPassword(
        email: 'retry@unitransporte.demo',
        password: _password,
      );
      const userId = 'integration-retry-admin';
      final now = DateTime.now().toUtc();
      final account = UserAccount(
        id: userId,
        name: 'Administração fictícia de teste',
        email: 'retry@unitransporte.demo',
        phone: '',
        passwordSalt: '',
        passwordHash: '',
        role: UserRole.admin,
        status: AccountStatus.approved,
        createdAtUtc: now,
        updatedAtUtc: now,
        authUid: credential.user!.uid,
      );
      final batch = admin.db.batch();
      batch.set(admin.db.doc('users/$userId'), account.toJson());
      batch.set(admin.db.doc('accounts/${credential.user!.uid}'), {
        'userId': userId,
        'role': 'admin',
        'status': 'approved',
        'collegeId': null,
        'driverId': null,
      });
      await batch.commit();
      final data = AppData.decode((await writer.store.load())!);
      final index = data.users.indexWhere((user) => user.id == userId);
      data.users[index] = data.users[index].copyWith(phone: '(75) 90000-1234');
      final payload = data.encode();

      // O store não tem listener conectado neste teste: conserva o mesmo
      // snapshot/escopo e precisa desfazer seu marcador otimista de escrita.
      final access = admin.db.doc('accounts/${credential.user!.uid}');
      await access.update({'role': 'student', 'status': 'pending'});
      await expectLater(
        writer.store.save(payload),
        throwsA(isA<FirebaseException>()),
      );
      expect(
        (await admin.db
                .doc('users/$userId')
                .get(const GetOptions(source: Source.server)))
            .data()?['phone'],
        '',
      );

      await access.update({'role': 'admin', 'status': 'approved'});
      await writer.store.save(payload);
      expect(
        (await admin.db
                .doc('users/$userId')
                .get(const GetOptions(source: Source.server)))
            .data()?['phone'],
        '(75) 90000-1234',
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'aprovação em outro cliente atualiza o plano de consultas sem relogar',
    () async {
      final admin = administrator!;
      final student = await connect('integration-student');
      final credential = await student.auth.signInWithEmailAndPassword(
        email: 'lucas@unitransporte.demo',
        password: 'estudante123',
      );
      final before = AppData.decode((await student.store.load())!);
      final user = before.users.singleWhere(
        (user) => user.authUid == credential.user!.uid,
      );
      expect(user.status, AccountStatus.pending);
      expect(before.trips, isEmpty);

      final approved = Completer<AppData>();
      final subscription = student.store.remoteChanges.listen(
        (value) {
          final next = AppData.decode(value);
          if (next.users.any(
                (item) =>
                    item.id == user.id && item.status == AccountStatus.approved,
              ) &&
              next.trips.isNotEmpty &&
              !approved.isCompleted) {
            approved.complete(next);
          }
        },
        onError: (Object error, StackTrace stack) {
          if (!approved.isCompleted) approved.completeError(error, stack);
        },
      );
      try {
        final batch = admin.db.batch();
        batch.update(admin.db.doc('accounts/${credential.user!.uid}'), {
          'status': 'approved',
        });
        batch.update(admin.db.doc('users/${user.id}'), {'status': 'approved'});
        batch.update(admin.db.doc('publicProfiles/${user.id}'), {
          'status': 'approved',
        });
        await batch.commit();
        final after = await approved.future.timeout(
          const Duration(seconds: 30),
        );
        expect(student.store.scope!.isApprovedStudent, isTrue);
        expect(
          after.trips.every((trip) => trip.collegeId == user.collegeId),
          isTrue,
        );
      } finally {
        await subscription.cancel();
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
