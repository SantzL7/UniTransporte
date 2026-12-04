import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app.dart';
import 'bootstrap.dart';
import 'core/config.dart';
import 'core/telemetry.dart';
import 'data/auth_gateway.dart';
import 'data/backend.dart';
import 'data/controller.dart';
import 'data/document_store.dart';
import 'data/firebase/firebase_setup.dart';
import 'data/firebase/firebase_telemetry.dart';
import 'data/models.dart';
import 'data/seed.dart';
import 'data/store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(BootstrapApp(load: createApplication));
}

Future<Widget>? _initializing;

Future<Widget> createApplication() => _initializing ??= _createApplication()
    .whenComplete(() => _initializing = null);

Future<Widget> _createApplication() async {
  await initializeDateFormatting('pt_BR');

  const clock = SystemClock();
  final LocalStore store;
  final DocumentStore documents;
  AuthGateway? auth;
  TelemetryService telemetry = const NoopTelemetry();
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
      final resumeFiles = await firebase.store.hasPendingDemoFiles();
      final seed = buildSeed(clock.nowUtc());
      // Credenciais das contas fictícias no Firebase Auth (as que já existem
      // são mantidas), com o uid de cada uma para o vínculo com o cadastro.
      final uids = await firebase.auth.ensureDemoAccounts({
        for (final user in seed.users)
          if (user.email.endsWith('@unitransporte.demo'))
            user.email: demoPasswordFor(user.role),
      });
      if (firstUse || resumeFiles) {
        // Primeiro uso do banco: grava o seed autenticado como o primeiro
        // administrador (as regras liberam só para ele e só com o banco
        // vazio).
        await firebase.auth.signIn(
          demoAdminEmail,
          demoPasswordFor(UserRole.admin),
        );
        if (!firstUse || existing != null) await store.load();
        for (var i = 0; i < seed.users.length; i++) {
          final uid = uids[seed.users[i].email];
          if (uid != null) {
            seed.users[i] = seed.users[i].copyWith(authUid: uid);
          }
        }
        if (firstUse) {
          store.assumeAdministrator();
          firebase.store.markDemoFilesPending();
          // Restauração preserva a auditoria imutável e remove os vínculos
          // de contas que saíram dos dados fictícios.
          final previous = existing == null ? null : await store.load();
          if (previous != null) {
            final oldAudit = AppData.decode(previous).audit;
            seed.audit.insertAll(
              0,
              oldAudit.where(
                (entry) => !seed.audit.any((current) => current.id == entry.id),
              ),
            );
          }
          await store.save(seed.encode());
          await storeSeedDocuments(seed, documents);
        } else {
          final saved = AppData.decode((await store.load())!);
          await storeSeedDocuments(
            seed,
            documents,
            existingDocumentIds: saved.documents.map((doc) => doc.id).toSet(),
            missingOnly: true,
          );
        }
        await firebase.store.completeDemoFiles();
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

  if (useFirebase && firebaseCloud && telemetryConfigured) {
    final candidate = FirebaseTelemetry();
    try {
      // Coleta desativada até restaurar a preferência afirmativa do titular.
      await candidate.setConsent(false);
      candidate.installErrorHandlers();
      telemetry = candidate;
    } on Object {
      // Diagnóstico opcional não impede o funcionamento do transporte.
      debugPrint('Diagnóstico opcional indisponível nesta configuração.');
    }
  }

  return ProviderScope(
    overrides: [
      backendProvider.overrideWithValue(backend),
      if (auth != null) authGatewayProvider.overrideWithValue(auth),
      telemetryProvider.overrideWithValue(telemetry),
    ],
    child: const UniTransporteApp(),
  );
}
