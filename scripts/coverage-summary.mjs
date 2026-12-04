import { readFileSync, writeFileSync, mkdirSync, appendFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

export function summarizeLcov(lcov) {
  const files = new Map();
  let lines;
  for (const line of lcov.split(/\r?\n/)) {
    if (line.startsWith('SF:')) {
      const name = line.slice(3);
      if (!files.has(name)) files.set(name, new Map());
      lines = files.get(name);
    } else if (line.startsWith('DA:') && lines) {
      const [number, hits] = line.slice(3).split(',').map(Number);
      if (!Number.isInteger(number) || number < 1 || !Number.isFinite(hits) || hits < 0) {
        throw new Error('LCOV com entrada DA inválida.');
      }
      lines.set(number, (lines.get(number) ?? false) || hits > 0);
    }
  }
  const byFile = [...files].map(([file, entries]) => ({
    file,
    found: entries.size,
    hit: [...entries.values()].filter(Boolean).length,
  }));
  const found = byFile.reduce((total, file) => total + file.found, 0);
  const hit = byFile.reduce((total, file) => total + file.hit, 0);
  if (!found) throw new Error('LCOV sem linhas executáveis; cobertura não medida.');
  return { found, hit, percent: 100 * hit / found, files: byFile };
}

export function coverageMarkdown(result) {
  return `# Cobertura medida\n\nLinhas exercitadas: **${result.hit}/${result.found} (${result.percent.toFixed(2)}%)**.\n\n` +
    'Resultado de `flutter test --coverage`. Não representa teste de integração, cobertura de regras ou qualidade dos asserts. Não foi definido um percentual mínimo sem referência no barema fornecido.\n\n' +
    '| Arquivo | Linhas cobertas | Linhas medidas |\n| --- | ---: | ---: |\n' +
    result.files.map(file => `| ${file.file.replaceAll('|', '\\|')} | ${file.hit} | ${file.found} |`).join('\n') + '\n';
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  const input = resolve(process.argv[2] ?? 'coverage/lcov.info');
  const markdown = coverageMarkdown(summarizeLcov(readFileSync(input, 'utf8')));
  mkdirSync(dirname(input), { recursive: true });
  writeFileSync(resolve(dirname(input), 'summary.md'), markdown);
  if (process.env.GITHUB_STEP_SUMMARY) appendFileSync(process.env.GITHUB_STEP_SUMMARY, markdown);
  console.log(markdown);
}
