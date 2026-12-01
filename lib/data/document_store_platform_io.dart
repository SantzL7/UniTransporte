import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'document_store.dart';

Future<DocumentStore?> openPlatformDocumentStore() async {
  final base = await getApplicationSupportDirectory();
  final folder = Directory('${base.path}${Platform.pathSeparator}documentos');
  await folder.create(recursive: true);
  return FileDocumentStore(folder);
}

class FileDocumentStore implements DocumentStore {
  FileDocumentStore(this.folder);

  final Directory folder;

  File _file(String documentId) {
    // Ids são gerados pelo backend, mas nunca confiamos em separadores.
    final safe = documentId.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');
    return File('${folder.path}${Platform.pathSeparator}$safe.bin');
  }

  @override
  Future<void> put(String documentId, List<int> bytes) async {
    await _file(documentId).writeAsBytes(bytes, flush: true);
  }

  @override
  Future<List<int>?> get(String documentId) async {
    final file = _file(documentId);
    return await file.exists() ? file.readAsBytes() : null;
  }

  @override
  Future<void> delete(String documentId) async {
    final file = _file(documentId);
    if (await file.exists()) await file.delete();
  }
}
