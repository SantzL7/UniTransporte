/// Métricas opcionais. O domínio depende deste contrato, não dos SDKs Firebase.
abstract class TelemetryService {
  const TelemetryService();
  bool get available;
  bool get enabled;
  Future<void> setConsent(bool allowed);
  Future<T> trace<T>(String name, Future<T> Function() operation);
  Future<void> reportFailure(String operation, Object error, StackTrace stack);
}

class NoopTelemetry extends TelemetryService {
  const NoopTelemetry();
  @override
  bool get available => false;
  @override
  bool get enabled => false;
  @override
  Future<void> setConsent(bool allowed) async {}
  @override
  Future<T> trace<T>(String name, Future<T> Function() operation) =>
      operation();
  @override
  Future<void> reportFailure(
    String operation,
    Object error,
    StackTrace stack,
  ) async {}
}
