import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'document_store_platform_stub.dart'
    if (dart.library.io) 'document_store_platform_io.dart';

/// Armazenamento privado do conteúdo dos comprovantes, separado do estado
/// principal: o JSON do app guarda apenas os metadados de cada documento.
///
/// - Android/Windows/Linux/macOS: um arquivo por documento na pasta de
///   suporte do app (fora do alcance de outros apps).
/// - Web: uma chave por documento no armazenamento do navegador, limitado a
///   cerca de 5 MB por origem — suficiente para demonstração, não para uso
///   real. O destino definitivo é um bucket privado (ver docs/CONTRATO.md).
abstract class DocumentStore {
  Future<void> put(String documentId, List<int> bytes);
  Future<List<int>?> get(String documentId);
  Future<void> delete(String documentId);

  /// Escolhe a implementação da plataforma atual.
  static Future<DocumentStore> open() async =>
      await openPlatformDocumentStore() ??
      PrefsDocumentStore(await SharedPreferences.getInstance());
}

class MemoryDocumentStore implements DocumentStore {
  final Map<String, List<int>> _items = {};

  @override
  Future<void> put(String documentId, List<int> bytes) async =>
      _items[documentId] = List.unmodifiable(bytes);

  @override
  Future<List<int>?> get(String documentId) async => _items[documentId];

  @override
  Future<void> delete(String documentId) async => _items.remove(documentId);
}

class PrefsDocumentStore implements DocumentStore {
  PrefsDocumentStore(this._prefs);

  static const _prefix = 'unitransporte.doc.';
  final SharedPreferences _prefs;

  @override
  Future<void> put(String documentId, List<int> bytes) async {
    final ok = await _prefs.setString(
      '$_prefix$documentId',
      base64Encode(bytes),
    );
    if (!ok) {
      throw StateError('Sem espaço para salvar o documento no navegador.');
    }
  }

  @override
  Future<List<int>?> get(String documentId) async {
    final value = _prefs.getString('$_prefix$documentId');
    return value == null ? null : base64Decode(value);
  }

  @override
  Future<void> delete(String documentId) =>
      _prefs.remove('$_prefix$documentId');
}
