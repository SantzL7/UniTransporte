import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app.dart';
import 'data/backend.dart';
import 'data/controller.dart';
import 'data/document_store.dart';
import 'data/seed.dart';
import 'data/store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR');

  final store = await PrefsStore.open();
  // `--dart-define=RESET_DEMO=true` recria os dados fictícios com viagens de
  // hoje e amanhã calculadas a partir do horário atual.
  if (const bool.fromEnvironment('RESET_DEMO')) await store.clear();
  final clock = const SystemClock();
  final documents = await DocumentStore.open();
  final data = await loadOrSeed(store, clock, documents: documents);
  final backend = LocalBackend(
    data: data,
    store: store,
    clock: clock,
    documentStore: documents,
  );

  runApp(
    ProviderScope(
      overrides: [backendProvider.overrideWithValue(backend)],
      child: const UniTransporteApp(),
    ),
  );
}
