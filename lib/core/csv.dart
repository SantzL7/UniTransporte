import 'dart:convert';

/// CSV no formato que o Excel em português abre direto: separador `;`,
/// UTF-8 com BOM (acentos corretos) e quebra de linha `\r\n`.
List<int> encodeCsv(List<List<Object?>> rows) {
  String cell(Object? value) {
    final text = value?.toString() ?? '';
    final needsQuotes =
        text.contains(';') ||
        text.contains('"') ||
        text.contains('\n') ||
        text.contains('\r');
    final escaped = text.replaceAll('"', '""');
    return needsQuotes ? '"$escaped"' : escaped;
  }

  final body = rows.map((row) => row.map(cell).join(';')).join('\r\n');
  return [0xEF, 0xBB, 0xBF, ...utf8.encode('$body\r\n')];
}
