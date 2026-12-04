import { spawnSync } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';

if (!process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_STORAGE_EMULATOR_HOST) {
  throw new Error('Execute somente por firebase emulators:exec --only auth,firestore,storage.');
}
mkdirSync('reports', { recursive: true });
const rules = spawnSync(process.execPath, ['--test', '--test-concurrency=1'], {
  cwd: 'test/firestore_rules', encoding: 'utf8', env: process.env,
});
writeFileSync('reports/regras.tap', (rules.stdout ?? '') + (rules.stderr ?? ''));
process.stdout.write(rules.stdout ?? '');
process.stderr.write(rules.stderr ?? '');
if (rules.error || rules.status !== 0) process.exit(rules.status ?? 1);
const load = spawnSync(process.execPath, ['scripts/load-test.mjs', '--users=40', '--concurrency=5,20,40', '--cycles=2'], {
  stdio: 'inherit', env: process.env,
});
if (load.error) throw load.error;
process.exit(load.status ?? 1);
