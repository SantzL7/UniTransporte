import 'dart:math';

/// Retenta somente leituras/operações que o chamador declara idempotentes.
/// Gravações de confirmação nunca são reexecutadas automaticamente aqui.
class RetryPolicy {
  RetryPolicy({
    this.attempts = 3,
    this.baseDelay = const Duration(milliseconds: 250),
    this.maxDelay = const Duration(seconds: 2),
    Future<void> Function(Duration)? wait,
    double Function()? random,
  }) : _wait = wait ?? Future<void>.delayed,
       _random = random ?? Random.secure().nextDouble;

  final int attempts;
  final Duration baseDelay;
  final Duration maxDelay;
  final Future<void> Function(Duration) _wait;
  final double Function() _random;

  Future<T> read<T>(
    Future<T> Function() operation, {
    required bool Function(Object) isTransient,
  }) async {
    for (var attempt = 0; ; attempt++) {
      try {
        return await operation();
      } catch (error) {
        if (attempt + 1 >= attempts || !isTransient(error)) rethrow;
        final exponential = baseDelay.inMilliseconds * (1 << attempt);
        final jittered = (exponential * (0.5 + _random())).round();
        await _wait(
          Duration(milliseconds: jittered.clamp(0, maxDelay.inMilliseconds)),
        );
      }
    }
  }
}
