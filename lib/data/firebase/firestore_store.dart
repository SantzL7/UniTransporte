import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models.dart';
import '../store.dart';
import '../../core/retry.dart';

/// O que a conta logada pode ler, segundo `accounts/{uid}`. As mesmas regras
/// estão em firestore.rules: o app só pede ao servidor o que ele entrega.
class AccessScope {
  const AccessScope({
    required this.uid,
    required this.userId,
    required this.role,
    required this.status,
    this.collegeId,
    this.driverId,
  });

  factory AccessScope.fromAccount(String uid, Map<String, Object?> data) =>
      AccessScope(
        uid: uid,
        userId: data['userId']! as String,
        role: data['role']! as String,
        status: data['status']! as String,
        collegeId: data['collegeId'] as String?,
        driverId: data['driverId'] as String?,
      );

  final String uid;
  final String userId;
  final String role;
  final String status;
  final String? collegeId;
  final String? driverId;

  bool get approved => status == 'approved';
  bool get isAdmin => role == 'admin' && approved;
  bool get isDriver => role == 'driver' && approved && driverId != null;
  bool get isApprovedStudent =>
      role == 'student' && approved && collegeId != null;
}

/// Persistência no Cloud Firestore, com sincronização em tempo real e
/// leitura restrita por perfil.
///
/// - Cada entidade é um documento na coleção de mesmo nome
///   (`trips/{id}`, `confirmations/{id}`...).
/// - `accounts/{uid}` liga a conta do Firebase Auth ao cadastro (perfil,
///   status, faculdade, motorista). As regras usam esse índice.
/// - `publicProfiles/{id}` guarda só nome, perfil, status e faculdade: o
///   motorista vê o nome dos passageiros e o estudante vê o nome de quem
///   publica avisos, sem acesso a e-mail ou telefone de ninguém.
/// - Confirmações, presenças e chamadas levam `_collegeId` e `_driverId`,
///   para o servidor filtrar o que cada perfil lê.
/// - `trips/{id}._confirmed` é o total de confirmados, mantido junto com
///   cada confirmação e conferido pelas regras (lotação e prazo).
/// - Sem login, só o catálogo público (`public/catalogo`) pode ser lido.
/// - Senhas nunca vão para o Firestore: quem valida é o Firebase Auth.
class FirestoreStore extends LocalStore {
  FirestoreStore(this._db, this._auth) : clientId = _randomId();

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;
  bool _markDemoFilesPending = false;

  /// Checkpoint público contém só um booleano, sem dados pessoais. É salvo
  /// no mesmo lote dos metadados para retomar um primeiro upload interrompido.
  @override
  void markDemoFilesPending() => _markDemoFilesPending = true;
  Future<bool> hasPendingDemoFiles() async =>
      (await _public.get()).data()?['demoFilesPending'] == true;
  @override
  Future<void> completeDemoFiles() async {
    await _public.update({'demoFilesPending': false});
    _markDemoFilesPending = false;
  }

  /// Identifica as gravações deste aparelho, para não reaplicá-las.
  final String clientId;

  static const collections = [
    'colleges',
    'buses',
    'drivers',
    'routes',
    'trips',
    'users',
    'documents',
    'confirmations',
    'attendances',
    'rollCalls',
    'notices',
    'audit',
  ];

  static const _writerField = '_writer';
  static const _orderField = '_order';
  static const _updatedField = '_updatedAt';
  static const _counterField = '_confirmed';

  AccessScope? _scope;

  /// Perfil carregado no momento (nulo sem login ou sem cadastro).
  AccessScope? get scope => _scope;

  /// Primeiro administrador gravando o banco vazio (veja
  /// [assumeAdministrator]).
  bool _bootstrapping = false;

  bool get _writesAsAdmin => _bootstrapping || (_scope?.isAdmin ?? false);

  DocumentReference<Map<String, Object?>> get _meta =>
      _db.collection('meta').doc('estado');

  DocumentReference<Map<String, Object?>> get _public =>
      _db.collection('public').doc('catalogo');

  String? _knownPublic;

  /// Último conteúdo conhecido de cada documento (forma canônica), para
  /// gravar só as diferenças.
  final Map<String, Map<String, String>> _known = {
    for (final name in collections) name: {},
  };

  /// Espelho local do que o servidor entregou, por coleção.
  final Map<String, Map<String, Map<String, Object?>>> _mirror = {
    for (final name in collections) name: {},
  };

  /// Perfis mínimos de outras pessoas (só leitura, nunca regravados).
  final Map<String, Map<String, Object?>> _profiles = {};

  /// Total de confirmados conhecido por viagem (`trips/{id}._confirmed`).
  final Map<String, int> _knownCounters = {};

  StreamController<String>? _remote;
  final List<StreamSubscription<Object?>> _listeners = [];
  Timer? _emitTimer;
  bool _reloadingScope = false;
  final Map<String, SyncState> _querySync = {};
  final StreamController<SyncState> _sync = StreamController.broadcast();

  @override
  SyncState get syncState => SyncState(
    isFromCache: _querySync.values.any((value) => value.isFromCache),
    hasPendingWrites: _querySync.values.any((value) => value.hasPendingWrites),
  );
  @override
  Stream<SyncState> get syncChanges => _sync.stream;

  void _metadata(String key, SnapshotMetadata metadata) {
    _querySync[key] = SyncState(
      isFromCache: metadata.isFromCache,
      hasPendingWrites: metadata.hasPendingWrites,
    );
    _sync.add(syncState);
  }

  /// Uma gravação mexe em várias coleções (confirmação e total da viagem,
  /// por exemplo) e cada coleção avisa separadamente. Junta os avisos que
  /// chegam em sequência e remonta o estado uma vez, já completo.
  void _scheduleEmit() {
    _emitTimer?.cancel();
    _emitTimer = Timer(const Duration(milliseconds: 60), () {
      final controller = _remote;
      if (controller != null && _scope != null) {
        controller.add(_assemble(null));
      }
    });
  }

  @override
  Future<String?> load() => RetryPolicy().read(
    _load,
    isTransient: (error) =>
        error is FirebaseException &&
        const {
          'unavailable',
          'deadline-exceeded',
          'resource-exhausted',
        }.contains(error.code),
  );

  Future<String?> _load() async {
    final user = _auth.currentUser;
    if (user == null || user.isAnonymous) return _loadPublic();
    final account = await _db.collection('accounts').doc(user.uid).get();
    final accountData = account.data();
    if (accountData == null) {
      // Conta do Auth ainda sem cadastro (cadastro em andamento ou primeiro
      // administrador): só o catálogo público.
      return _loadPublic(keepSession: true);
    }
    final scope = AccessScope.fromAccount(user.uid, accountData);
    _detachListeners();
    _scope = scope;
    _clearState();

    final plan = _planFor(scope);
    final results = await Future.wait([
      for (final query in plan.values) query.get(),
    ]);
    var index = 0;
    for (final name in plan.keys) {
      _apply(name, results[index++].docs);
    }
    if (!scope.isAdmin) {
      final own = await _db.collection('users').doc(scope.userId).get();
      final ownData = own.data();
      if (ownData != null) {
        _mirror['users']![own.id] = ownData;
        _known['users']![own.id] = _canonical(_strip(ownData));
      }
      final profiles = await _profilesQuery(scope).get();
      for (final doc in profiles.docs) {
        if (doc.id != scope.userId) _profiles[doc.id] = doc.data();
      }
    }
    final meta = (await _meta.get()).data();
    final result = _assemble(meta?['version'] as int?);
    if ((meta?['version'] as int? ?? 2) < AppData.schemaVersion) {
      if (!scope.isAdmin) {
        throw const AppException(
          'A administração precisa atualizar o banco antes de continuar.',
          code: 'migration-required',
        );
      }
      // Só a administração pode trocar IDs legados pelas chaves canônicas.
      // Registros de auditoria existentes nunca são alterados na migração.
      await save(AppData.decode(result).encode());
    }
    _attachListeners();
    return AppData.decode(result).encode();
  }

  /// O que cada perfil lê, coleção por coleção. Coleções fora do plano não
  /// são pedidas ao servidor.
  Map<String, Query<Map<String, Object?>>> _planFor(AccessScope scope) {
    CollectionReference<Map<String, Object?>> c(String name) =>
        _db.collection(name);
    if (scope.isAdmin) {
      return {for (final name in collections) name: c(name)};
    }
    final plan = <String, Query<Map<String, Object?>>>{
      'colleges': c('colleges'),
      'notices': c('notices'),
      'documents': c('documents').where('ownerId', isEqualTo: scope.userId),
    };
    if (scope.isDriver) {
      final driverId = scope.driverId!;
      plan.addAll({
        'buses': c('buses'),
        'drivers': c('drivers'),
        'routes': c('routes'),
        'trips': c('trips').where('driverId', isEqualTo: driverId),
        'confirmations': c('confirmations')
            .where('_driverId', isEqualTo: driverId),
        'attendances': c('attendances').where('_driverId', isEqualTo: driverId),
        'rollCalls': c('rollCalls').where('_driverId', isEqualTo: driverId),
      });
    } else if (scope.isApprovedStudent) {
      final collegeId = scope.collegeId!;
      plan.addAll({
        'buses': c('buses'),
        'drivers': c('drivers'),
        'routes': c('routes'),
        'trips': c('trips').where('collegeId', isEqualTo: collegeId),
        'confirmations': c('confirmations')
            .where('studentId', isEqualTo: scope.userId),
        'attendances': c('attendances')
            .where('studentId', isEqualTo: scope.userId),
        'rollCalls': c('rollCalls').where('_collegeId', isEqualTo: collegeId),
      });
    }
    return plan;
  }

  /// Motorista: nome de todos (passageiros). Estudante: só equipe
  /// (administração e motoristas), nunca outros estudantes.
  Query<Map<String, Object?>> _profilesQuery(AccessScope scope) {
    final profiles = _db.collection('publicProfiles');
    if (scope.isDriver) return profiles;
    return profiles.where('role', whereIn: ['admin', 'driver']);
  }

  void _apply(
    String name,
    List<QueryDocumentSnapshot<Map<String, Object?>>> docs,
  ) {
    for (final doc in docs) {
      final data = doc.data();
      _mirror[name]![doc.id] = data;
      _known[name]![doc.id] = _canonical(_strip(data));
      if (name == 'trips') {
        _knownCounters[doc.id] = (data[_counterField] as num?)?.toInt() ?? 0;
      }
    }
  }

  void _clearState() {
    for (final name in collections) {
      _known[name]!.clear();
      _mirror[name]!.clear();
    }
    _profiles.clear();
    _knownCounters.clear();
  }

  /// Estado mínimo antes do login: faculdades (para o cadastro) e contas
  /// fictícias (para o login da demonstração).
  Future<String?> _loadPublic({bool keepSession = false}) async {
    _detachListeners();
    _scope = null;
    _clearState();
    final snapshot = await _public.get();
    final catalog = snapshot.data();
    if (catalog == null) {
      return keepSession ? _assemble(null) : null;
    }
    final colleges = (catalog['colleges'] as List<Object?>? ?? const [])
        .cast<Map<String, Object?>>();
    for (final college in colleges) {
      final id = college['id']! as String;
      _mirror['colleges']![id] = college;
      _known['colleges']![id] = _canonical(college);
    }
    for (final user
        in (catalog['demoUsers'] as List<Object?>? ?? const [])
            .cast<Map<String, Object?>>()) {
      _profiles[user['id']! as String] = user;
    }
    return _assemble(AppData.schemaVersion);
  }

  /// Catálogo público: faculdades ativas e, na demonstração, as contas
  /// fictícias (sem telefone). Gravado só pela administração.
  static Map<String, Object?> _catalogFrom(Map<String, Object?> json) {
    final colleges = (json['colleges'] as List<Object?>? ?? const [])
        .cast<Map<String, Object?>>()
        .where((college) => college['active'] != false)
        .toList();
    final demoUsers = (json['users'] as List<Object?>? ?? const [])
        .cast<Map<String, Object?>>()
        .where(
          (user) =>
              (user['email'] as String? ?? '').endsWith('@unitransporte.demo'),
        )
        .map((user) => {..._profileStub(user), 'email': user['email']})
        .toList();
    return {'colleges': colleges, 'demoUsers': demoUsers};
  }

  /// Perfil mínimo de uma pessoa: o suficiente para mostrar o nome e
  /// validar a operação, sem e-mail nem telefone.
  static Map<String, Object?> _profileStub(Map<String, Object?> user) => {
    'id': user['id'],
    'name': user['name'],
    'role': user['role'],
    'status': user['status'],
    'collegeId': user['collegeId'],
    'driverId': user['driverId'],
    'createdAtUtc': user['createdAtUtc'],
    'updatedAtUtc': user['updatedAtUtc'],
  };

  /// Índice usado pelas regras para saber quem é a conta logada.
  static Map<String, Object?> _accountIndex(Map<String, Object?> user) => {
    'userId': user['id'],
    'role': user['role'],
    'status': user['status'],
    'collegeId': user['collegeId'],
    'driverId': user['driverId'],
  };

  /// O primeiro administrador grava o banco ainda vazio (as regras só
  /// permitem isso ao e-mail configurado e enquanto `meta/estado` não
  /// existe).
  @override
  void assumeAdministrator() => _bootstrapping = true;

  @override
  Future<void> save(String value) async {
    final knownBefore = {
      for (final entry in _known.entries)
        entry.key: Map<String, String>.of(entry.value),
    };
    final countersBefore = Map<String, int>.of(_knownCounters);
    final publicBefore = _knownPublic;
    try {
      await _save(value);
    } catch (_) {
      // Uma gravação recusada não vira falsamente "já sincronizada". A
      // próxima tentativa precisa reenviar os mesmos documentos e contadores.
      for (final entry in knownBefore.entries) {
        _known[entry.key]!
          ..clear()
          ..addAll(entry.value);
      }
      _knownCounters
        ..clear()
        ..addAll(countersBefore);
      _knownPublic = publicBefore;
      rethrow;
    }
  }

  Future<void> _save(String value) async {
    final user = _auth.currentUser;
    if (user == null || user.isAnonymous) {
      throw StateError('Entre com uma conta antes de gravar.');
    }
    final json = jsonDecode(value) as Map<String, Object?>;
    final asAdmin = _writesAsAdmin;
    final trips = {
      for (final trip
          in (json['trips'] as List<Object?>? ?? const [])
              .cast<Map<String, Object?>>())
        trip['id']! as String: trip,
    };

    // Índices e meta primeiro: no primeiro lote do primeiro administrador,
    // as regras ainda consultam o estado anterior a ele.
    final first = <void Function(WriteBatch)>[];
    final writes = <void Function(WriteBatch)>[];
    final counterDeltas = <String, int>{};
    final lastConfirmation = <String, String>{};

    for (final name in collections) {
      final items = (json[name] as List<Object?>? ?? const [])
          .cast<Map<String, Object?>>();
      final known = _known[name]!;
      final present = <String>{};
      for (var index = 0; index < items.length; index++) {
        final item = _sanitize(name, items[index]);
        final id = item['id']! as String;
        // Perfis de outras pessoas vieram de `publicProfiles`: não são
        // cadastros completos e nunca são regravados.
        if (name == 'users' && !asAdmin && _profiles.containsKey(id)) {
          continue;
        }
        present.add(id);
        final canonical = _canonical(item);
        if (known[id] == canonical) continue;
        final previous = known[id] == null
            ? null
            : jsonDecode(known[id]!) as Map<String, Object?>;
        known[id] = canonical;
        final payload = <String, Object?>{
          ...item,
          ..._scopeFields(name, item, trips),
          _orderField: index,
          _writerField: clientId,
          _updatedField: FieldValue.serverTimestamp(),
        };
        if (name == 'trips') payload.remove('serverConfirmed');
        // Gravação com merge: um campo que deixou de existir no modelo (o
        // vínculo de acesso ou o consentimento, ao excluir os dados) precisa
        // ser apagado explicitamente, senão o valor antigo continuaria lá.
        if (previous != null) {
          for (final key in previous.keys) {
            if (!item.containsKey(key)) payload[key] = FieldValue.delete();
          }
        }
        final ref = _db.collection(name).doc(id);
        writes.add((batch) => batch.set(ref, payload, SetOptions(merge: true)));

        if (name == 'users') {
          final profileRef = _db.collection('publicProfiles').doc(id);
          final profile = _profileStub(item);
          writes.add((batch) => batch.set(profileRef, profile));
          final authUid = item['authUid'] as String?;
          // Vínculo removido (dados excluídos) ou trocado: a conta antiga
          // perde o acesso.
          final previousUid = previous?['authUid'] as String?;
          if (previousUid != null && previousUid != authUid) {
            final oldRef = _db.collection('accounts').doc(previousUid);
            first.add((batch) => batch.delete(oldRef));
          }
          if (authUid != null) {
            final accountRef = _db.collection('accounts').doc(authUid);
            final account = _accountIndex(item);
            first.add((batch) => batch.set(accountRef, account));
          }
        }
        if (name == 'confirmations' && !asAdmin) {
          final delta = _confirmedDelta(previous, item);
          if (delta != 0) {
            final tripId = item['tripId']! as String;
            counterDeltas[tripId] = (counterDeltas[tripId] ?? 0) + delta;
            lastConfirmation[tripId] = id;
          }
        }
      }
      for (final id in known.keys.toList()) {
        if (present.contains(id)) continue;
        if (name == 'users' && _profiles.containsKey(id)) continue;
        final previous = jsonDecode(known.remove(id)!) as Map<String, Object?>;
        final ref = _db.collection(name).doc(id);
        writes.add((batch) => batch.delete(ref));
        if (name == 'users' && asAdmin) {
          final uid = previous['authUid'] as String?;
          if (uid != null) {
            first.add(
              (batch) => batch.delete(_db.collection('accounts').doc(uid)),
            );
          }
          writes.add(
            (batch) => batch.delete(_db.collection('publicProfiles').doc(id)),
          );
        }
        if (name == 'confirmations' &&
            !asAdmin &&
            previous['status'] == 'confirmed') {
          final tripId = previous['tripId']! as String;
          counterDeltas[tripId] = (counterDeltas[tripId] ?? 0) - 1;
          lastConfirmation[tripId] = id;
        }
      }
    }

    if (asAdmin) {
      // A administração vê todas as confirmações: grava o total exato.
      final counts = <String, int>{};
      for (final item
          in (json['confirmations'] as List<Object?>? ?? const [])
              .cast<Map<String, Object?>>()) {
        if (item['status'] == 'confirmed') {
          final tripId = item['tripId']! as String;
          counts[tripId] = (counts[tripId] ?? 0) + 1;
        }
      }
      for (final tripId in trips.keys) {
        final count = counts[tripId] ?? 0;
        if (_knownCounters[tripId] == count) continue;
        _knownCounters[tripId] = count;
        final ref = _db.collection('trips').doc(tripId);
        writes.add(
          (batch) =>
              batch.set(ref, {_counterField: count}, SetOptions(merge: true)),
        );
      }
    } else {
      // Estudante e motorista ajustam o total junto com a confirmação; as
      // regras conferem a variação, a lotação e o prazo.
      for (final entry in counterDeltas.entries) {
        if (entry.value == 0) continue;
        final ref = _db.collection('trips').doc(entry.key);
        final confirmationId = lastConfirmation[entry.key]!;
        writes.add(
          (batch) => batch.update(ref, {
            _counterField: FieldValue.increment(entry.value),
            '_lastConfirmation': confirmationId,
          }),
        );
      }
    }

    if (asAdmin) {
      final catalog = _catalogFrom(json);
      if (_markDemoFilesPending) catalog['demoFilesPending'] = true;
      final catalogCanonical = _canonical(catalog);
      if (catalogCanonical != _knownPublic) {
        _knownPublic = catalogCanonical;
        writes.add(
          (batch) => batch.set(_public, catalog, SetOptions(merge: true)),
        );
      }
    }
    if (first.isEmpty && writes.isEmpty) return;
    if (asAdmin) {
      first.add(
        (batch) => batch.set(_meta, {
          'version': json['version'] ?? AppData.schemaVersion,
          _writerField: clientId,
          _updatedField: FieldValue.serverTimestamp(),
        }),
      );
    }
    final all = [...first, ...writes];
    if (all.length > 450) {
      throw const AppException(
        'A operação excede o limite de gravação atômica. Divida o período em partes menores.',
        code: 'batch-too-large',
      );
    }
    // Limite do Firestore: 500 operações por lote. Uma confirmação e o
    // ajuste do total sempre caem no mesmo lote (são poucas por gravação).
    for (var start = 0; start < all.length; start += 450) {
      final batch = _db.batch();
      for (final write in all.skip(start).take(450)) {
        write(batch);
      }
      await batch.commit();
    }
    _bootstrapping = false;
  }

  /// Variação do total de confirmados causada por esta gravação.
  static int _confirmedDelta(
    Map<String, Object?>? previous,
    Map<String, Object?> next,
  ) {
    final before = previous?['status'] == 'confirmed';
    final after = next['status'] == 'confirmed';
    if (before == after) return 0;
    return after ? 1 : -1;
  }

  /// Campos que dizem ao servidor a quem o registro pertence (faculdade e
  /// motorista da viagem), usados nas regras e nas consultas por perfil.
  static Map<String, Object?> _scopeFields(
    String collection,
    Map<String, Object?> item,
    Map<String, Map<String, Object?>> trips,
  ) {
    if (collection != 'confirmations' &&
        collection != 'attendances' &&
        collection != 'rollCalls') {
      return const {};
    }
    final trip = trips[item['tripId']];
    if (trip == null) return const {};
    return {'_collegeId': trip['collegeId'], '_driverId': trip['driverId']};
  }

  @override
  Future<void> clear() async {
    // A auditoria nunca é apagada (as regras também impedem).
    for (final name in [
      ...collections.where((name) => name != 'audit'),
      'publicProfiles',
      'accounts',
    ]) {
      final snapshot = await _db.collection(name).get();
      for (var start = 0; start < snapshot.docs.length; start += 450) {
        final batch = _db.batch();
        for (final doc in snapshot.docs.skip(start).take(450)) {
          batch.delete(doc.reference);
        }
        await batch.commit();
      }
    }
    _clearState();
    await _meta.delete();
    await _public.delete();
    _knownPublic = null;
  }

  @override
  Stream<String> get remoteChanges {
    final existing = _remote;
    if (existing != null) return existing.stream;
    final controller = StreamController<String>.broadcast();
    _remote = controller;
    controller.onListen = _attachListeners;
    controller.onCancel = () {
      _detachListeners();
      _remote = null;
    };
    return controller.stream;
  }

  void _attachListeners() {
    final controller = _remote;
    final scope = _scope;
    if (controller == null || !controller.hasListener || scope == null) return;
    _detachListeners();
    for (final entry in _planFor(scope).entries) {
      final name = entry.key;
      _listeners.add(
        entry.value.snapshots(includeMetadataChanges: true).listen((snapshot) {
          _metadata(name, snapshot.metadata);
          var changed = false;
          for (final change in snapshot.docChanges) {
            final doc = change.doc;
            if (change.type == DocumentChangeType.removed) {
              if (_mirror[name]!.remove(doc.id) != null) changed = true;
              if (!doc.metadata.hasPendingWrites) _known[name]!.remove(doc.id);
              continue;
            }
            final data = doc.data();
            if (data == null) continue;
            final before = _mirror[name]![doc.id];
            if (before == null || _signature(before) != _signature(data)) {
              changed = true;
            }
            if (name == 'trips') {
              _knownCounters[doc.id] =
                  (data[_counterField] as num?)?.toInt() ?? 0;
            }
            _mirror[name]![doc.id] = data;
            if (data[_writerField] != clientId &&
                !doc.metadata.hasPendingWrites) {
              _known[name]![doc.id] = _canonical(_strip(data));
            }
          }
          if (changed) _scheduleEmit();
        }, onError: controller.addError),
      );
    }
    if (!scope.isAdmin) {
      final ownRef = _db.collection('users').doc(scope.userId);
      _listeners.add(
        ownRef.snapshots().listen((doc) {
          final data = doc.data();
          if (data == null) return;
          final before = _mirror['users']![doc.id];
          _mirror['users']![doc.id] = data;
          if (data[_writerField] != clientId &&
              !doc.metadata.hasPendingWrites) {
            _known['users']![doc.id] = _canonical(_strip(data));
          }
          if (before == null || _signature(before) != _signature(data)) {
            _scheduleEmit();
          }
        }, onError: controller.addError),
      );
    }
    _listeners.add(
      _db
          .collection('accounts')
          .doc(scope.uid)
          .snapshots(includeMetadataChanges: true)
          .listen((snapshot) async {
            _metadata('account', snapshot.metadata);
            final account = snapshot.data();
            if (snapshot.metadata.hasPendingWrites || _reloadingScope) return;
            final next = account == null
                ? null
                : AccessScope.fromAccount(scope.uid, account);
            if (next != null &&
                next.userId == scope.userId &&
                next.role == scope.role &&
                next.status == scope.status &&
                next.collegeId == scope.collegeId &&
                next.driverId == scope.driverId) {
              return;
            }
            _reloadingScope = true;
            try {
              final refreshed = await load();
              final remote = _remote;
              if (refreshed != null && remote != null && !remote.isClosed) {
                remote.add(refreshed);
              }
            } catch (error, stack) {
              _remote?.addError(error, stack);
            } finally {
              _reloadingScope = false;
            }
          }, onError: controller.addError),
    );
  }

  void _detachListeners() {
    _emitTimer?.cancel();
    _querySync.clear();
    for (final listener in _listeners) {
      unawaited(listener.cancel());
    }
    _listeners.clear();
  }

  /// Monta o JSON do [AppData] a partir do que o servidor entregou.
  String _assemble(int? version) {
    final json = <String, Object?>{'version': version ?? AppData.schemaVersion};
    for (final name in collections) {
      final docs = _mirror[name]!.values.toList()
        ..sort((a, b) {
          final byOrder = ((a[_orderField] as num?) ?? 0).compareTo(
            (b[_orderField] as num?) ?? 0,
          );
          if (byOrder != 0) return byOrder;
          return (a['id'] as String).compareTo(b['id'] as String);
        });
      json[name] = docs.map((doc) {
        final clean = _strip(doc);
        if (name == 'trips') {
          clean['serverConfirmed'] = (doc[_counterField] as num?)?.toInt() ?? 0;
        }
        final serverTime = doc[_updatedField];
        if (name == 'audit' && serverTime is Timestamp) {
          clean['serverAtUtc'] = serverTime.toDate().toUtc().toIso8601String();
        }
        return clean;
      }).toList();
    }
    final users = (json['users']! as List<Object?>)
        .cast<Map<String, Object?>>();
    final present = {for (final user in users) user['id']};
    for (final profile in _profiles.values) {
      if (present.contains(profile['id'])) continue;
      users.add(_userFromProfile(profile));
    }
    return jsonEncode(json);
  }

  /// Cadastro mínimo de outra pessoa, montado a partir do perfil público.
  static Map<String, Object?> _userFromProfile(Map<String, Object?> profile) =>
      {
        ...profile,
        'email': profile['email'] ?? '',
        'phone': '',
        'passwordSalt': '',
        'passwordHash': '',
      };

  /// Conteúdo que importa para a tela: os campos do modelo e o total de
  /// confirmados (os demais campos de controle, como datas do servidor, não
  /// entram).
  static String _signature(Map<String, Object?> doc) =>
      '${_canonical(_strip(doc))}#${doc[_counterField]}';

  /// Remove os campos de controle da sincronização.
  static Map<String, Object?> _strip(Map<String, Object?> doc) => {
    for (final entry in doc.entries)
      if (!entry.key.startsWith('_')) entry.key: entry.value,
  };

  /// Senhas ficam só no Firebase Auth.
  static Map<String, Object?> _sanitize(
    String collection,
    Map<String, Object?> item,
  ) {
    if (collection != 'users') return item;
    return {...item, 'passwordSalt': '', 'passwordHash': ''};
  }

  /// JSON com chaves ordenadas, para comparar conteúdo independentemente da
  /// ordem em que o Firestore devolve os campos.
  static String _canonical(Object? value) => jsonEncode(_sorted(value));

  static Object? _sorted(Object? value) {
    if (value is Map) {
      final keys =
          value.keys
              .map((key) => key.toString())
              .where((key) => key != 'serverConfirmed' && key != 'serverAtUtc')
              .toList()
            ..sort();
      return {for (final key in keys) key: _sorted(value[key])};
    }
    if (value is List) return value.map(_sorted).toList();
    if (value is num && value == value.roundToDouble()) return value.toInt();
    return value;
  }

  static String _randomId() {
    final random = Random.secure();
    return List.generate(
      12,
      (_) => random.nextInt(36).toRadixString(36),
    ).join();
  }
}
