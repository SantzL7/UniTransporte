import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

/// Metadados reais da persistência; o armazenamento local não tem fila remota.
class SyncState {
  const SyncState({this.isFromCache = false, this.hasPendingWrites = false});

  final bool isFromCache;
  final bool hasPendingWrites;
}

/// Abstração de persistência local. O app usa SharedPreferences; os testes
/// usam [MemoryStore] para rodar sem plugins de plataforma.
abstract class LocalStore {
  Future<String?> load();
  Future<void> save(String value);
  Future<void> clear();

  /// Estado completo gravado por outro aparelho (tempo real). Stores locais
  /// não têm outra fonte de escrita e nunca emitem.
  Stream<String> get remoteChanges => const Stream.empty();

  SyncState get syncState => const SyncState();
  Stream<SyncState> get syncChanges => const Stream.empty();

  /// Próximas gravações são do primeiro administrador num banco vazio. Só o
  /// Firestore precisa disso; os stores locais ignoram.
  void assumeAdministrator() {}
  void markDemoFilesPending() {}
  Future<void> completeDemoFiles() async {}
}

class MemoryStore extends LocalStore {
  String? _value;

  @override
  Future<String?> load() async => _value;

  @override
  Future<void> save(String value) async => _value = value;

  @override
  Future<void> clear() async => _value = null;
}

class PrefsStore extends LocalStore {
  PrefsStore(this._prefs);

  static const storageKey = 'unitransporte.local.v1';

  final SharedPreferences _prefs;

  static Future<PrefsStore> open() async =>
      PrefsStore(await SharedPreferences.getInstance());

  @override
  Future<String?> load() async => _prefs.getString(storageKey);

  @override
  Future<void> save(String value) => _prefs.setString(storageKey, value);

  @override
  Future<void> clear() => _prefs.remove(storageKey);
}

/// Fonte de tempo do "servidor". Toda regra de janela usa UTC e a interface
/// converte para America/Bahia (UTC-3, sem horário de verão).
abstract class Clock {
  DateTime nowUtc();
}

class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime nowUtc() => DateTime.now().toUtc();
}

class FixedClock implements Clock {
  FixedClock(this.instant);

  DateTime instant;

  @override
  DateTime nowUtc() => instant.toUtc();
}

class AppException implements Exception {
  const AppException(this.message, {this.code = 'erro'});

  final String message;
  final String code;

  @override
  String toString() => message;
}

void ignoreFuture(Future<void> future) {
  unawaited(future.catchError((Object _) {}));
}
