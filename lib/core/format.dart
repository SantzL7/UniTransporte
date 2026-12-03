import 'package:intl/intl.dart';

/// America/Bahia não observa horário de verão desde 2019: UTC-3 fixo.
const Duration bahiaOffset = Duration(hours: -3);

DateTime toBahia(DateTime instant) =>
    instant.toUtc().subtract(const Duration(hours: 3));

/// Recebe um "relógio de parede" da Bahia (campos ano…minuto) e devolve o
/// instante UTC correspondente, independentemente do fuso do dispositivo.
DateTime bahiaToUtc(DateTime local) => DateTime.utc(
  local.year,
  local.month,
  local.day,
  local.hour,
  local.minute,
  local.second,
  local.millisecond,
).add(const Duration(hours: 3));

/// Corrige um instante gravado pela versão 1 do app, que convertia o horário
/// da Bahia usando o fuso do aparelho. Em aparelhos UTC o valor não muda.
DateTime fixLegacyBahiaInstant(DateTime wrongUtc) =>
    bahiaToUtc(wrongUtc.toLocal().subtract(const Duration(hours: 3)));

DateTime dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

String isoDate(DateTime value) => DateFormat('yyyy-MM-dd').format(value);

DateTime parseIsoDate(String value) => DateFormat('yyyy-MM-dd').parse(value);

/// Converte data de serviço + horário local (Bahia) em instante UTC.
DateTime serviceDateTimeToUtc(String serviceDate, String time) {
  final parts = time.split(':');
  final date = parseIsoDate(serviceDate);
  final local = DateTime.utc(
    date.year,
    date.month,
    date.day,
    int.parse(parts[0]),
    int.parse(parts[1]),
  );
  return bahiaToUtc(local);
}

String formatDate(DateTime instant) =>
    DateFormat('dd/MM/yyyy', 'pt_BR').format(toBahia(instant));

String formatDateLong(DateTime instant) =>
    DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(toBahia(instant));

String formatDateTime(DateTime instant) =>
    DateFormat('dd/MM/yyyy HH:mm', 'pt_BR').format(toBahia(instant));

String formatTime(DateTime instant) =>
    DateFormat('HH:mm', 'pt_BR').format(toBahia(instant));

String formatServiceDate(String serviceDate) =>
    DateFormat('dd/MM/yyyy', 'pt_BR').format(parseIsoDate(serviceDate));

String formatServiceDateLong(String serviceDate) =>
    DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(parseIsoDate(serviceDate));

/// Texto curto de contagem regressiva até o limite de confirmação.
String deadlineLabel(DateTime deadlineUtc, DateTime nowUtc) {
  final remaining = deadlineUtc.difference(nowUtc);
  if (remaining <= Duration.zero) return 'Prazo encerrado';
  if (remaining.inMinutes < 60) {
    return 'Encerra em ${remaining.inMinutes} min';
  }
  final hours = remaining.inHours;
  final minutes = remaining.inMinutes % 60;
  if (hours < 24) {
    return 'Encerra em ${hours}h${minutes.toString().padLeft(2, '0')}';
  }
  return 'Encerra em ${remaining.inDays} dia(s)';
}

/// Horário do ponto nesta viagem: os horários da rota são a referência e são
/// deslocados para que o primeiro ponto coincida com a partida da viagem.
String? stopTimeForTrip({
  required String? stopTime,
  required String? firstStopTime,
  required String departureTime,
}) {
  int? minutes(String? value) {
    if (value == null) return null;
    final parts = value.split(':');
    if (parts.length != 2) return null;
    final hours = int.tryParse(parts[0]);
    final mins = int.tryParse(parts[1]);
    if (hours == null || mins == null) return null;
    return hours * 60 + mins;
  }

  final stop = minutes(stopTime);
  final first = minutes(firstStopTime);
  final departure = minutes(departureTime);
  if (stop == null) return null;
  if (first == null || departure == null) return stopTime;
  final shifted = (stop - first + departure) % (24 * 60);
  return '${(shifted ~/ 60).toString().padLeft(2, '0')}:'
      '${(shifted % 60).toString().padLeft(2, '0')}';
}
