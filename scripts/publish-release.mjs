import { execFileSync, spawnSync } from 'node:child_process';
import { writeFileSync, existsSync, readFileSync } from 'node:fs';

const version = process.env.RELEASE_VERSION;
const backend = process.env.RELEASE_BACKEND;
const sha = process.env.GITHUB_SHA;
if (!/^\d+\.\d+\.\d+$/.test(version ?? '') || !['demo', 'cloud'].includes(backend) || !/^[a-f0-9]{40}$/.test(sha ?? '')) {
  throw new Error('Metadados de release inválidos.');
}
const tag = backend === 'demo' ? `v${version}-demo` : `v${version}`;
if (spawnSync('gh', ['release', 'view', tag], { stdio: 'ignore' }).status === 0) {
  throw new Error(`A release ${tag} já existe; aumente a versão. Nenhum artefato foi sobrescrito.`);
}
// Uma tag existente também não é movida silenciosamente para outro commit.
const ref = spawnSync('gh', ['api', `repos/${process.env.GITHUB_REPOSITORY}/git/ref/tags/${tag}`], { encoding: 'utf8' });
if (ref.status === 0) {
  const object = JSON.parse(ref.stdout).object;
  if (object.type !== 'commit' || object.sha !== sha) throw new Error('A tag existente não aponta diretamente ao commit validado.');
}
const notes = `Build do commit ${sha}.\n\n` +
  (backend === 'demo'
    ? 'Demonstração com dados fictícios, armazenamento local e contas de teste. Cada aparelho mantém seus dados. Restaure os dados pelo Perfil da administração antes de apresentar.\n\n'
    : 'Piloto Firebase: requer a configuração e as regras do projeto correspondente.\n\n') +
  'APK e AAB assinados com a keystore configurada no ambiente de release e Dart ofuscado. Verifique SHA256SUMS.txt. Símbolos para diagnóstico ficam em artefato separado do workflow.\n\n' +
  `Execução: https://github.com/${process.env.GITHUB_REPOSITORY}/actions/runs/${process.env.GITHUB_RUN_ID}\n\n` +
  'A publicação não comprova a janela com cinco testadores nem métricas de estabilidade/desempenho. Veja docs/EVIDENCIAS.md.\n';
writeFileSync('reports/release/NOTES.md', notes);
for (const file of [`reports/release/UniTransporte-${backend}.apk`, `reports/release/UniTransporte-${backend}.aab`, 'reports/release/SHA256SUMS.txt', 'reports/release/BUILD.txt']) {
  if (!existsSync(file)) throw new Error(`Artefato validado ausente: ${file}`);
}
const metadata = Object.fromEntries(readFileSync('reports/release/BUILD.txt', 'utf8').trim().split(/\r?\n/).map(line => line.split('=')));
if (metadata.commit !== sha || metadata.backend !== backend || metadata.version !== version) throw new Error('Artefato não corresponde ao commit/ambiente/versão desta execução.');
const args = ['release', 'create', tag,
  `reports/release/UniTransporte-${backend}.apk`,
  `reports/release/UniTransporte-${backend}.aab`,
  'reports/release/SHA256SUMS.txt', 'reports/release/BUILD.txt',
  '--target', sha, '--title', `UniTransporte ${version} (${backend})`,
  '--notes-file', 'reports/release/NOTES.md'];
if (backend === 'demo') args.push('--prerelease');
execFileSync('gh', args, { stdio: 'inherit' });
