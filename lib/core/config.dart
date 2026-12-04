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

/// Modo demonstração: builds de debug ou `DEMO_MODE=true`. Nunca no projeto
/// real da nuvem, a menos que `DEMO_MODE=true` seja passado de propósito.
bool get demoMode {
  var debug = false;
  assert(debug = true);
  return (debug && !firebaseCloud) || demoModeFlag;
}

/// `FIREBASE_ENV=cloud`: usa um projeto real do Firebase na nuvem, em vez do
/// Emulator Suite. As opções do projeto vêm de `--dart-define-from-file`
/// (arquivo fora do Git, veja o README).
bool get firebaseCloud =>
    const String.fromEnvironment('FIREBASE_ENV') == 'cloud';

const String firebaseApiKey = String.fromEnvironment('FIREBASE_API_KEY');
const String firebaseAndroidAppId = String.fromEnvironment(
  'FIREBASE_ANDROID_APP_ID',
);
const String firebaseWebAppId = String.fromEnvironment('FIREBASE_WEB_APP_ID');
const String firebaseSenderId = String.fromEnvironment('FIREBASE_SENDER_ID');
const String firebaseAuthDomain = String.fromEnvironment(
  'FIREBASE_AUTH_DOMAIN',
);

/// SHA-256 do e-mail do primeiro administrador do piloto (minúsculo, sem
/// espaços). Só ele pode criar o primeiro cadastro de administração, e só
/// enquanto o banco está vazio (veja firestore.rules). O app guarda só o
/// hash, para o e-mail não ficar exposto no app distribuído.
const String firstAdminEmailSha256 = String.fromEnvironment(
  'FIRST_ADMIN_EMAIL_SHA256',
);

/// `DOCUMENTS=false`: o cadastro não pede comprovantes (piloto com alunos
/// reais, sem guardar documentos pessoais).
const bool documentsEnabled = bool.fromEnvironment(
  'DOCUMENTS',
  defaultValue: true,
);

/// Responsável pelos dados (controlador, LGPD) citado no termo de uso.
const String privacyController = String.fromEnvironment(
  'PRIVACY_CONTROLLER',
  defaultValue: 'equipe do projeto acadêmico UniTransporte',
);

/// Contato do encarregado de dados citado no termo. Vem da configuração do
/// piloto (fora do Git), para o e-mail pessoal não ficar no repositório.
const String privacyContactEmail = String.fromEnvironment('PRIVACY_CONTACT');

/// Ative somente depois de configurar e testar os serviços no Firebase cloud.
const bool telemetryConfigured = bool.fromEnvironment('TELEMETRY');
const bool googleSignInConfigured = bool.fromEnvironment('GOOGLE_SIGN_IN');
const String googleServerClientId = String.fromEnvironment(
  'GOOGLE_SERVER_CLIENT_ID',
);
