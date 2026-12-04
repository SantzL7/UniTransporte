import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_performance/firebase_performance.dart';
import 'package:flutter/foundation.dart';

import '../../core/telemetry.dart';

/// Só é construído no projeto cloud com TELEMETRY=true. Sem nomes, e-mails,
/// documentos, mensagens de erro livres ou identificadores de estudantes.
class FirebaseTelemetry extends TelemetryService {
  FirebaseTelemetry();

  bool _enabled = false;
  int _consentGeneration = 0;
  bool get _nativeCrashlytics =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  bool get available => true;
  @override
  bool get enabled => _enabled;

  @override
  Future<void> setConsent(bool allowed) async {
    _enabled = false;
    _consentGeneration++;
    await FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(allowed);
    await FirebasePerformance.instance.setPerformanceCollectionEnabled(allowed);
    if (_nativeCrashlytics) {
      await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(
        allowed,
      );
      if (!allowed) await FirebaseCrashlytics.instance.deleteUnsentReports();
    }
    if (!allowed) await FirebaseAnalytics.instance.resetAnalyticsData();
    _enabled = allowed;
  }

  void installErrorHandlers() {
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      previous?.call(details);
      unawaited(
        reportFailure(
          'flutter_error',
          details.exception,
          details.stack ?? StackTrace.current,
        ),
      );
    };
    final previousAsync = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      unawaited(reportFailure('unhandled_async', error, stack));
      return previousAsync?.call(error, stack) ?? false;
    };
  }

  @override
  Future<T> trace<T>(String name, Future<T> Function() operation) async {
    if (!_enabled) return operation();
    final generation = _consentGeneration;
    Trace? trace;
    // Uma falha da ferramenta de métricas nunca impede uma operação do app.
    try {
      trace = FirebasePerformance.instance.newTrace(name);
      await trace.start();
    } on Object {
      trace = null;
      /* coleta opcional */
    }
    try {
      final result = await operation();
      if (_enabled && generation == _consentGeneration) {
        try {
          await FirebaseAnalytics.instance.logEvent(
            name: 'operation_completed',
            parameters: {'operation': name},
          );
        } on Object {
          /* coleta opcional */
        }
      }
      return result;
    } catch (error, stack) {
      if (_enabled && generation == _consentGeneration) {
        await reportFailure(name, error, stack);
      }
      rethrow;
    } finally {
      try {
        await trace?.stop();
      } on Object {
        /* coleta opcional */
      }
    }
  }

  @override
  Future<void> reportFailure(
    String operation,
    Object error,
    StackTrace stack,
  ) async {
    if (!_enabled || !_nativeCrashlytics) return;
    try {
      // Não envia error.toString(): respostas do servidor podem conter PII.
      await FirebaseCrashlytics.instance.recordError(
        StateError('Falha em $operation (${error.runtimeType})'),
        stack,
        reason: operation,
        fatal: false,
      );
    } on Object {
      /* o diagnóstico não pode causar uma segunda falha */
    }
  }
}
