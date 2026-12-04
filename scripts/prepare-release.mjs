import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

function parseConfiguration(value, label) {
  try { return JSON.parse(value); } catch { throw new Error(`${label} não é JSON válido; o conteúdo não será exibido.`); }
}

export function validateRelease(env) {
  if (!/^\d+\.\d+\.\d+$/.test(env.RELEASE_VERSION ?? '')) {
    throw new Error('RELEASE_VERSION deve ser uma versão como 1.2.0.');
  }
  if (!/^[1-9]\d*$/.test(env.RELEASE_BUILD_NUMBER ?? '') || Number(env.RELEASE_BUILD_NUMBER) > 2100000000) {
    throw new Error('RELEASE_BUILD_NUMBER deve ser um inteiro entre 1 e 2100000000.');
  }
  if (!['demo', 'cloud'].includes(env.RELEASE_BACKEND)) throw new Error('Ambiente de release inválido.');
  for (const key of ['ANDROID_KEYSTORE_BASE64', 'ANDROID_KEYSTORE_PATH', 'ANDROID_KEYSTORE_PASSWORD', 'ANDROID_KEY_ALIAS', 'ANDROID_KEY_PASSWORD', 'RUNNER_TEMP']) {
    if (!env[key]?.trim()) throw new Error(`Configure o secret/ambiente ${key}; nenhuma chave debug será usada.`);
  }
  if (env.ANDROID_KEY_ALIAS.toLowerCase() === 'androiddebugkey') throw new Error('A chave Android de debug não pode assinar uma release de distribuição.');
  const base64 = env.ANDROID_KEYSTORE_BASE64.replace(/\s/g, '');
  if (!/^[A-Za-z0-9+/]+={0,2}$/.test(base64) || base64.length % 4 !== 0) throw new Error('Keystore base64 inválida.');
  const keystore = Buffer.from(base64, 'base64');
  if (keystore.length < 100) throw new Error('Keystore vazia ou inválida.');
  let config = { BACKEND: 'local', DEMO_MODE: true };
  let googleServices;
  if (env.RELEASE_BACKEND === 'cloud') {
    if (!env.FIREBASE_CLOUD_CONFIG || !env.GOOGLE_SERVICES_JSON) {
      throw new Error('Cloud exige FIREBASE_CLOUD_CONFIG e GOOGLE_SERVICES_JSON.');
    }
    config = parseConfiguration(env.FIREBASE_CLOUD_CONFIG, 'FIREBASE_CLOUD_CONFIG');
    if (!config || Array.isArray(config) || typeof config !== 'object') throw new Error('Configuração cloud inválida.');
    const serialized = JSON.stringify(config);
    if (/private_key|service_account|client_secret|refresh_token/i.test(serialized)) throw new Error('Configuração do app contém credencial privada proibida.');
    for (const key of ['FIREBASE_API_KEY', 'FIREBASE_ANDROID_APP_ID', 'FIREBASE_PROJECT', 'FIREBASE_SENDER_ID']) {
      if (!String(config[key] ?? '').trim()) throw new Error(`Configuração cloud sem ${key}.`);
    }
    if (String(config.FIREBASE_PROJECT).startsWith('demo-')) throw new Error('Cloud não pode apontar a projeto demo-.');
    if ([true, 'true'].includes(config.RESET_DEMO)) throw new Error('RESET_DEMO é proibido no build cloud.');
    config = { ...config, BACKEND: 'firebase', FIREBASE_ENV: 'cloud', DEMO_MODE: false, RESET_DEMO: false };
    googleServices = parseConfiguration(env.GOOGLE_SERVICES_JSON, 'GOOGLE_SERVICES_JSON');
    if (googleServices.project_info?.project_id !== config.FIREBASE_PROJECT) throw new Error('google-services.json e configuração apontam a projetos diferentes.');
  }
  return { keystore, config, googleServices };
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  const prepared = validateRelease(process.env);
  const output = resolve(process.env.RUNNER_TEMP, 'unitransporte-build.json');
  mkdirSync(dirname(process.env.ANDROID_KEYSTORE_PATH), { recursive: true });
  writeFileSync(process.env.ANDROID_KEYSTORE_PATH, prepared.keystore, { mode: 0o600 });
  writeFileSync(output, JSON.stringify(prepared.config), { mode: 0o600 });
  if (prepared.googleServices) writeFileSync('android/app/google-services.json', JSON.stringify(prepared.googleServices), { mode: 0o600 });
  console.log('Configuração validada. Valores de secrets não foram exibidos.');
}
