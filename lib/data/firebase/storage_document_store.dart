import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';

import '../document_store.dart';

/// Comprovantes no Cloud Storage, em `documentos/{id}`. As regras do bucket
/// (storage.rules) exigem conta autenticada; o backend só entrega o conteúdo
/// ao titular e ao administrador.
class StorageDocumentStore implements DocumentStore {
  StorageDocumentStore(this._storage);

  final FirebaseStorage _storage;

  static const _maxBytes = 3 * 1024 * 1024;

  Reference _ref(String documentId) {
    final safe = documentId.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');
    return _storage.ref('documentos/$safe');
  }

  @override
  Future<void> put(String documentId, List<int> bytes) async {
    await _ref(documentId).putData(Uint8List.fromList(bytes));
  }

  @override
  Future<List<int>?> get(String documentId) async {
    try {
      return await _ref(documentId).getData(_maxBytes);
    } on FirebaseException catch (error) {
      if (error.code == 'object-not-found') return null;
      rethrow;
    }
  }

  @override
  Future<void> delete(String documentId) async {
    try {
      await _ref(documentId).delete();
    } on FirebaseException catch (error) {
      if (error.code != 'object-not-found') rethrow;
    }
  }
}
