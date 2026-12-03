import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app.dart';
import 'core/config.dart';
import 'data/auth_gateway.dart';
import 'data/backend.dart';
import 'data/controller.dart';
import 'data/document_store.dart';
import 'data/firebase/firebase_setup.dart';
import 'data/models.dart';
import 'data/seed.dart';
import 'data/store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR');

  const clock = SystemClock();
  final LocalStore store;
  final DocumentStore documents;
  AuthGateway? auth;
  final AppData data;

  if (useFirebase) {
    final firebase = await initFirebase();
    store = firebase.store;
    documents = firebase.documents;
    auth = firebase.auth;
    final existing = await store.load();
    if (existing == null || resetDemoFlag) {
      // Primeiro uso do banco: cria as credenciais fictícias no Firebase Auth
      // e grava o seed autenticado como o primeiro administrador.
      final seed = buildSeed(clock.nowUtc());
      await firebase.auth.ensureDemoAccounts({
        for (final user in seed.users)
          if (user.email.endsWith('@unitransporte.demo'))
            user.email: demoPasswordFor(user.role),
      });
      await firebase.auth.signIn(
        demoAdminEmail,
        demoPasswordFor(UserRole.admin),
      );
      if (resetDemoFlag) await store.clear();
      data = await seedInto(store, clock, documents: documents);
      await firebase.auth.signOut();
    } else {
      data = await loadOrSeed(store, clock, documents: documents);
    }
  } else {
    store = await PrefsStore.open();
    // `--dart-define=RESET_DEMO=true` recria os dados fictícios com viagens de
    // hoje e amanhã calculadas a partir do horário atual.
    if (resetDemoFlag) await store.clear();
    documents = await DocumentStore.open();
    data = await loadOrSeed(store, clock, documents: documents);
  }

  final backend = LocalBackend(
    data: data,
    store: store,
    clock: clock,
    documentStore: documents,
  );

  runApp(
    ProviderScope(
      overrides: [
        backendProvider.overrideWithValue(backend),
        if (auth != null) authGatewayProvider.overrideWithValue(auth),
      ],
      child: const UniTransporteApp(),
    ),
  );
}
