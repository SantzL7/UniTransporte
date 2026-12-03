import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models.dart';
import '../store.dart';

/// Persistência no Cloud Firestore, com sincronização em tempo real.
///
/// Cada entidade do [AppData] vira um documento na coleção de mesmo nome
/// (`trips/{id}`, `confirmations/{id}`, `users/{id}`...). Assim o banco pode
/// ser consultado no Emulator UI ou no console, entidade por entidade.
///
/// - [save] grava só o que mudou desde a última leitura ou gravação, em lotes.
/// - [remoteChanges] escuta todas as coleções e emite o estado completo
///   quando outro aparelho grava algo. As telas são reconstruídas na hora.
/// - Senhas não vão para o Firestore: quem valida o login é o Firebase Auth.
class FirestoreStore extends LocalStore {
  FirestoreStore(this._db) : clientId = _randomId();

  final FirebaseFirestore _db;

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

  DocumentReference<Map<String, Object?>> get _meta =>
      _db.collection('meta').doc('estado');

  /// Último conteúdo conhecido de cada documento (forma canônica), para
  /// gravar só as diferenças.
  final Map<String, Map<String, String>> _known = {
    for (final name in collections) name: {},
  };

  /// Espelho local de cada coleção recebida pelos listeners.
  final Map<String, Map<String, Map<String, Object?>>> _mirror = {
    for (final name in collections) name: {},
  };

  StreamController<String>? _remote;

  @override
  Future<String?> load() async {
    final meta = await _meta.get();
    if (!meta.exists) return null;
    final results = await Future.wait(
      collections.map((name) => _db.collection(name).get()),
    );
    for (var i = 0; i < collections.length; i++) {
      final name = collections[i];
      _mirror[name]!.clear();
      _known[name]!.clear();
      for (final doc in results[i].docs) {
        _mirror[name]![doc.id] = doc.data();
        _known[name]![doc.id] = _canonical(_strip(doc.data()));
      }
    }
    return _assemble(meta.data()?['version'] as int?);
  }

  @override
  Future<void> save(String value) async {
    final json = jsonDecode(value) as Map<String, Object?>;
    final writes = <void Function(WriteBatch)>[];
    for (final name in collections) {
      final items = (json[name] as List<Object?>? ?? const [])
          .cast<Map<String, Object?>>();
      final known = _known[name]!;
      final present = <String>{};
      for (var index = 0; index < items.length; index++) {
        final item = _sanitize(name, items[index]);
        final id = item['id']! as String;
        present.add(id);
        final canonical = _canonical(item);
        if (known[id] == canonical) continue;
        known[id] = canonical;
        final ref = _db.collection(name).doc(id);
        final payload = {
          ...item,
          _orderField: index,
          _writerField: clientId,
          _updatedField: FieldValue.serverTimestamp(),
        };
        writes.add((batch) => batch.set(ref, payload));
      }
      for (final id in known.keys.toList()) {
        if (present.contains(id)) continue;
        known.remove(id);
        final ref = _db.collection(name).doc(id);
        writes.add((batch) => batch.delete(ref));
      }
    }
    if (writes.isEmpty) return;
    writes.add(
      (batch) => batch.set(_meta, {
        'version': json['version'] ?? AppData.schemaVersion,
        _writerField: clientId,
        _updatedField: FieldValue.serverTimestamp(),
      }),
    );
    // Limite do Firestore: 500 operações por lote.
    for (var start = 0; start < writes.length; start += 450) {
      final batch = _db.batch();
      for (final write in writes.skip(start).take(450)) {
        write(batch);
      }
      await batch.commit();
    }
  }

  @override
  Future<void> clear() async {
    for (final name in collections) {
      final snapshot = await _db.collection(name).get();
      for (var start = 0; start < snapshot.docs.length; start += 450) {
        final batch = _db.batch();
        for (final doc in snapshot.docs.skip(start).take(450)) {
          batch.delete(doc.reference);
        }
        await batch.commit();
      }
      _known[name]!.clear();
      _mirror[name]!.clear();
    }
    await _meta.delete();
  }

  @override
  Stream<String> get remoteChanges {
    final existing = _remote;
    if (existing != null) return existing.stream;
    final controller = StreamController<String>.broadcast();
    _remote = controller;
    final subscriptions = <StreamSubscription<Object?>>[];
    controller.onListen = () {
      for (final name in collections) {
        subscriptions.add(
          _db.collection(name).snapshots().listen((snapshot) {
            var fromOtherDevice = false;
            for (final change in snapshot.docChanges) {
              final doc = change.doc;
              if (change.type == DocumentChangeType.removed) {
                _mirror[name]!.remove(doc.id);
                _known[name]!.remove(doc.id);
                if (!doc.metadata.hasPendingWrites) fromOtherDevice = true;
                continue;
              }
              final docData = doc.data();
              if (docData == null) continue;
              _mirror[name]![doc.id] = docData;
              if (docData[_writerField] != clientId &&
                  !doc.metadata.hasPendingWrites) {
                _known[name]![doc.id] = _canonical(_strip(docData));
                fromOtherDevice = true;
              }
            }
            if (fromOtherDevice) controller.add(_assemble(null));
          }, onError: controller.addError),
        );
      }
    };
    controller.onCancel = () async {
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }
      subscriptions.clear();
      _remote = null;
    };
    return controller.stream;
  }

  /// Monta o JSON do [AppData] a partir do espelho das coleções.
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
      json[name] = docs.map(_strip).toList();
    }
    return jsonEncode(json);
  }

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
      final keys = value.keys.map((key) => key.toString()).toList()..sort();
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
