/// Configuração de execução, definida com `--dart-define` na compilação.
///
/// - `BACKEND=firebase`: usa Firebase Auth, Cloud Firestore (tempo real) e
///   Cloud Storage. Sem ele, o app roda com o armazenamento local.
/// - `FIREBASE_HOST=<ip>`: endereço do Firebase Emulator Suite. Padrão:
///   `localhost` no navegador e `10.0.2.2` no emulador Android. Para um
///   celular na mesma rede Wi-Fi, use o IP do computador.
/// - `DEMO_MODE=true`: mostra as contas fictícias no login e libera
///   "Restaurar dados de demonstração" mesmo em build de release.
/// - `RESET_DEMO=true`: recria os dados fictícios ao abrir o app.
library;

const String backendMode = String.fromEnvironment(
  'BACKEND',
  defaultValue: 'local',
);

bool get useFirebase => backendMode == 'firebase';

const String firebaseHostOverride = String.fromEnvironment('FIREBASE_HOST');

const bool demoModeFlag = bool.fromEnvironment('DEMO_MODE');

const bool resetDemoFlag = bool.fromEnvironment('RESET_DEMO');

/// Projeto com prefixo `demo-`: o Emulator Suite aceita sem conta Google e
/// sem credenciais, e nada é enviado para a nuvem.
const String firebaseProjectId = String.fromEnvironment(
  'FIREBASE_PROJECT',
  defaultValue: 'demo-unitransporte',
);

/// Modo demonstração: builds de debug ou `DEMO_MODE=true`.
bool get demoMode {
  var debug = false;
  assert(debug = true);
  return debug || demoModeFlag;
}
