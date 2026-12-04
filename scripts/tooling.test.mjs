import test from 'node:test';
import assert from 'node:assert/strict';
import { summarizeLcov } from './coverage-summary.mjs';
import { validateRelease } from './prepare-release.mjs';

test('cobertura combina linhas repetidas sem duplicar o denominador', () => {
  const result = summarizeLcov('SF:lib/a.dart\nDA:1,0\nDA:2,3\nend_of_record\nSF:lib/a.dart\nDA:1,1\nDA:2,0\nSF:lib/b.dart\nDA:4,0');
  assert.equal(result.found, 3);
  assert.equal(result.hit, 2);
  assert.equal(result.percent, 200 / 3);
});

test('relatório recusa LCOV vazio ou inválido, sem inventar cobertura', () => {
  assert.throws(() => summarizeLcov('SF:lib/a.dart\nLF:5\nLH:5'), /sem linhas/);
  assert.throws(() => summarizeLcov('SF:a\nDA:bad,1'), /inválida/);
});

const signing = {
  RELEASE_VERSION: '1.2.0', RELEASE_BUILD_NUMBER: '3', RELEASE_BACKEND: 'demo',
  ANDROID_KEYSTORE_BASE64: Buffer.alloc(128).toString('base64'),
  ANDROID_KEYSTORE_PATH: '/tmp/task.jks', ANDROID_KEYSTORE_PASSWORD: 'example',
  ANDROID_KEY_ALIAS: 'example', ANDROID_KEY_PASSWORD: 'example', RUNNER_TEMP: '/tmp',
};

test('release não aceita assinatura ausente nem entradas de shell como versão', () => {
  assert.throws(() => validateRelease({ ...signing, ANDROID_KEYSTORE_PASSWORD: '' }), /Configure/);
  assert.throws(() => validateRelease({ ...signing, ANDROID_KEY_ALIAS: 'androiddebugkey' }), /debug/);
  assert.throws(() => validateRelease({ ...signing, RELEASE_VERSION: '1.2.0;echo secret' }), /versão/);
  assert.throws(() => validateRelease({ ...signing, RELEASE_BUILD_NUMBER: '2100000001' }), /inteiro/);
  assert.deepEqual(validateRelease(signing).config, { BACKEND: 'local', DEMO_MODE: true });
});

test('release cloud impede produção com seed/reset e credenciais privadas', () => {
  const cloud = { FIREBASE_API_KEY: 'public-id', FIREBASE_ANDROID_APP_ID: 'app-id', FIREBASE_PROJECT: 'project', FIREBASE_SENDER_ID: '123' };
  const env = { ...signing, RELEASE_BACKEND: 'cloud', FIREBASE_CLOUD_CONFIG: JSON.stringify(cloud), GOOGLE_SERVICES_JSON: JSON.stringify({ project_info: { project_id: 'project' } }) };
  assert.equal(validateRelease(env).config.DEMO_MODE, false);
  assert.throws(() => validateRelease({ ...env, FIREBASE_CLOUD_CONFIG: JSON.stringify({ ...cloud, RESET_DEMO: true }) }), /RESET_DEMO/);
  assert.throws(() => validateRelease({ ...env, FIREBASE_CLOUD_CONFIG: JSON.stringify({ ...cloud, private_key: 'secret' }) }), /privada/);
  assert.throws(() => validateRelease({ ...env, GOOGLE_SERVICES_JSON: '{"project_info":{"project_id":"other"}}' }), /diferentes/);
});
