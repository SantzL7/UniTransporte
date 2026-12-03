import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../core/csv.dart';
import 'widgets.dart';

/// Salva uma planilha CSV pelo diálogo do sistema (no navegador, baixa o
/// arquivo).
Future<void> exportCsv(
  BuildContext context, {
  required String fileName,
  required List<List<Object?>> rows,
}) async {
  try {
    final saved = await FilePicker.saveFile(
      fileName: fileName,
      bytes: Uint8List.fromList(encodeCsv(rows)),
      mimeType: 'text/csv',
      dialogTitle: 'Salvar planilha',
    );
    // No navegador o arquivo é baixado direto e o plugin não devolve o
    // caminho; nos demais, `null` significa que o usuário cancelou.
    if ((saved != null || kIsWeb) && context.mounted) {
      showSuccessSnack(context, 'Planilha $fileName salva.');
    }
  } on Object catch (error) {
    if (context.mounted) showErrorSnack(context, error);
  }
}
