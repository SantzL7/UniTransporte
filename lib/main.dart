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
    if (demoMode && !firebaseCloud) {
      // Demonstração no Emulator Suite: contas e dados fictícios.
      final existing = await store.load();
      final firstUse = existing == null || resetDemoFlag;
      final seed = buildSeed(clock.nowUtc());
      // Credenciais das contas fictícias no Firebase Auth (as que já existem
      // são mantidas), com o uid de cada uma para o vínculo com o cadastro.
      final uids = await firebase.auth.ensureDemoAccounts({
        for (final user in seed.users)
          if (user.email.endsWith('@unitransporte.demo'))
            user.email: demoPasswordFor(user.role),
      });
      if (firstUse) {
        // Primeiro uso do banco: grava o seed autenticado como o primeiro
        // administrador (as regras liberam só para ele e só com o banco
        // vazio).
        await firebase.auth.signIn(
          demoAdminEmail,
          demoPasswordFor(UserRole.admin),
        );
        if (resetDemoFlag) await store.clear();
        for (var i = 0; i < seed.users.length; i++) {
          final uid = uids[seed.users[i].email];
          if (uid != null) {
            seed.users[i] = seed.users[i].copyWith(authUid: uid);
          }
        }
        await storeSeedDocuments(seed, documents);
        store.assumeAdministrator();
        await store.save(seed.encode());
        await firebase.auth.signOut();
        // Sem login, a memória guarda só o catálogo público.
        data = AppData.decode(await store.load() ?? AppData.empty().encode());
      } else {
        data = AppData.decode(existing);
      }
    } else {
      // Projeto real: nenhum dado fictício. O banco começa vazio e o
      // primeiro administrador o inicia ao entrar (veja o README).
      data = AppData.decode(await store.load() ?? AppData.empty().encode());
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
    requireDocuments: documentsEnabled,
    requirePrivacyConsent: true,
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
