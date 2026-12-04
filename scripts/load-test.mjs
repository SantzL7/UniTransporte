// Carga sintética restrita ao emulador local. Nunca aceita project/host de produção.
import { createRequire } from 'node:module';
import { readFileSync, writeFileSync, mkdirSync, appendFileSync } from 'node:fs';
import { cpus, totalmem, freemem, platform, release } from 'node:os';
import { performance } from 'node:perf_hooks';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';

const requireTests = createRequire(new URL('../test/firestore_rules/package.json', import.meta.url));
const { initializeTestEnvironment } = requireTests('@firebase/rules-unit-testing');
const { doc, setDoc, getDocFromServer, writeBatch, increment, serverTimestamp } = requireTests('firebase/firestore');
const PROJECT = 'demo-unitransporte-load';
const host = process.env.FIRESTORE_EMULATOR_HOST;
if (!host || !/^(127\.0\.0\.1|localhost):8080$/.test(host)) {
  throw new Error('Carga permitida somente com FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 e projeto demo isolado.');
}
if (process.env.LOAD_PROJECT_ID || process.env.LOAD_HOST) throw new Error('Não é permitido trocar projeto ou host da carga.');
const args = Object.fromEntries(process.argv.slice(2).map(arg => {
  const match = /^--(users|concurrency|cycles)=(.+)$/.exec(arg);
  if (!match) throw new Error(`Argumento inválido: ${arg}`);
  return [match[1], match[2]];
}));
const users = Number(args.users ?? 40);
const cycles = Number(args.cycles ?? 3);
const levels = (args.concurrency ?? '5,20,40').split(',').map(Number);
if (!Number.isInteger(users) || users < 1 || users > 200 || !Number.isInteger(cycles) || cycles < 1 || cycles > 30 ||
    !levels.length || levels.some(n => !Number.isInteger(n) || n < 1 || n > users)) {
  throw new Error('Use 1..200 users, 1..30 cycles e concurrency entre 1 e users.');
}
const rules = readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8');
const env = await initializeTestEnvironment({ projectId: PROJECT, firestore: { host: '127.0.0.1', port: 8080, rules } });
const startedAt = new Date().toISOString();
const collegeId = 'load-college';
const driverId = 'load-driver';
const tripCount = 8;
const past = new Date(Date.now() - 3600000).toISOString();
const deadline = new Date(Date.now() + 86400000).toISOString();
const serviceDate = new Date(Date.now() - 3 * 3600000).toISOString().slice(0, 10);
const person = index => ({ uid: `load-uid-${index}`, id: `load-user-${index}`, tripId: `load-trip-${index % tripCount}` });
const auth = index => env.authenticatedContext(person(index).uid, {
  email: `load-${index}@example.invalid`, email_verified: true,
  firebase: { sign_in_provider: 'password' },
}).firestore();
const databases = Array.from({ length: users }, (_, index) => auth(index));
const percentile = (values, percent) => {
  const sorted = [...values].sort((a, b) => a - b);
  return sorted.length ? sorted[Math.max(0, Math.ceil(percent * sorted.length) - 1)] : null;
};
const rounded = value => value == null ? null : Number(value.toFixed(3));
const cpuSnapshot = () => cpus().map(cpu => ({ idle: cpu.times.idle, total: Object.values(cpu.times).reduce((a, b) => a + b, 0) }));

async function seed() {
  await env.clearFirestore(); // Somente o namespace PROJECT, nunca o banco do app/piloto.
  await env.withSecurityRulesDisabled(async ctx => {
    const db = ctx.firestore();
    const records = [['meta/estado', { version: 2 }]];
    for (let index = 0; index < users; index++) {
      const p = person(index);
      records.push([`accounts/${p.uid}`, { userId: p.id, role: 'student', status: 'approved', collegeId, driverId: null }]);
      records.push([`users/${p.id}`, { id: p.id, name: `Estudante fictício ${index}`, email: `load-${index}@example.invalid`, role: 'student', status: 'approved', collegeId, driverId: null, authUid: p.uid, privacyConsentAtUtc: past }]);
    }
    for (let index = 0; index < tripCount; index++) {
      const id = `load-trip-${index}`;
      records.push([`trips/${id}`, { id, collegeId, driverId, routeId: 'load-route', busId: 'load-bus', serviceDate, direction: 'outbound', departureTime: '23:30', boardingDeadlineUtc: deadline, seatLimit: users, status: 'scheduled', _confirmed: 0, createdAtUtc: past }]);
    }
    for (let offset = 0; offset < records.length; offset += 400) {
      const batch = writeBatch(db);
      for (const [path, value] of records.slice(offset, offset + 400)) batch.set(doc(db, path), value);
      await batch.commit();
    }
  });
}

async function change(index, confirmed, phase, cycle) {
  const p = person(index);
  const id = `${p.tripId}_${p.id}`;
  const db = databases[index];
  const now = new Date().toISOString();
  const batch = writeBatch(db);
  batch.set(doc(db, 'confirmations', id), {
    id, tripId: p.tripId, studentId: p.id, status: confirmed ? 'confirmed' : 'cancelled',
    createdAtUtc: now, updatedAtUtc: now, cancelledAtUtc: confirmed ? null : now,
    walkIn: false, _collegeId: collegeId, _driverId: driverId,
    _updatedAt: serverTimestamp(), _writer: 'load', _order: index,
  });
  batch.update(doc(db, 'trips', p.tripId), { _confirmed: increment(confirmed ? 1 : -1), _lastConfirmation: id });
  const auditId = `load-${phase}-${index}-${cycle}-${confirmed ? 'yes' : 'no'}`;
  batch.set(doc(db, 'audit', auditId), {
    id: auditId, actorId: p.id, action: confirmed ? 'Confirmar trecho' : 'Cancelar confirmação',
    entity: 'viagem', entityId: p.tripId, atUtc: now, _updatedAt: serverTimestamp(),
  });
  await batch.commit();
}

async function stage(concurrency, phase) {
  await seed();
  // Conexão aquecida antes da medição; isso não mede cold start do Android.
  await getDocFromServer(doc(databases[0], 'trips', person(0).tripId));
  const latencies = [];
  const operations = { read: [], confirm: [], cancel: [] };
  const errors = [];
  let attempted = 0;
  let success = 0;
  let next = 0;
  const cpuBefore = cpuSnapshot();
  const before = performance.now();
  const run = async (kind, operation) => {
    const start = performance.now();
    attempted++;
    try {
      await operation();
      success++;
      return true;
    } catch (error) {
      errors.push({ operation: kind, code: String(error.code ?? error.name ?? 'unknown'), message: String(error.message).slice(0, 240) });
      return false;
    } finally {
      const elapsed = performance.now() - start;
      latencies.push(elapsed);
      operations[kind].push(elapsed);
    }
  };
  await Promise.all(Array.from({ length: concurrency }, async () => {
    while (next < users) {
      const index = next++;
      for (let cycle = 0; cycle < cycles; cycle++) {
        await run('read', () => getDocFromServer(doc(databases[index], 'trips', person(index).tripId)));
        if (await run('confirm', () => change(index, true, phase, cycle))) {
          await run('cancel', () => change(index, false, phase, cycle));
        }
      }
    }
  }));
  const seconds = (performance.now() - before) / 1000;
  const cpuAfter = cpuSnapshot();
  const idle = cpuAfter.reduce((sum, cpu, i) => sum + cpu.idle - cpuBefore[i].idle, 0);
  const total = cpuAfter.reduce((sum, cpu, i) => sum + cpu.total - cpuBefore[i].total, 0);
  let invariants;
  await env.withSecurityRulesDisabled(async ctx => {
    const counts = await Promise.all(Array.from({ length: tripCount }, (_, index) => getDocFromServer(doc(ctx.firestore(), 'trips', `load-trip-${index}`))));
    invariants = { finalCounters: counts.map(snapshot => snapshot.data()._confirmed), allCountersZero: counts.every(snapshot => snapshot.data()._confirmed === 0) };
  });
  return {
    concurrency, users, cycles, attempted, success, failed: attempted - success,
    errorRatePercent: rounded(100 * (attempted - success) / attempted),
    durationSeconds: rounded(seconds), successfulOperationsPerSecond: rounded(success / seconds),
    latencyMs: { p50: rounded(percentile(latencies, 0.5)), p95: rounded(percentile(latencies, 0.95)), p99: rounded(percentile(latencies, 0.99)), max: rounded(Math.max(...latencies)) },
    byOperation: Object.fromEntries(Object.entries(operations).map(([name, values]) => [name, { count: values.length, p95: rounded(percentile(values, 0.95)) }])),
    hostCpuAveragePercent: total ? rounded(100 * (1 - idle / total)) : null,
    hostFreeMemoryBytesAfter: freemem(), nodeRssBytesAfter: process.memoryUsage().rss,
    invariants, errors,
  };
}

try {
  const stages = [];
  for (const [phase, concurrency] of levels.entries()) {
    const result = await stage(concurrency, phase);
    stages.push(result);
    console.log(`concorrência=${concurrency}: ${result.success}/${result.attempted} operações; p95=${result.latencyMs.p95}ms; erros=${result.errorRatePercent}%`);
  }
  let commit = 'unavailable';
  try { commit = execFileSync('git', ['rev-parse', 'HEAD'], { encoding: 'utf8' }).trim(); } catch { /* metadata only */ }
  const report = {
    startedAt, finishedAt: new Date().toISOString(), commit,
    rulesSha256: createHash('sha256').update(rules).digest('hex'),
    environment: { target: 'Firestore Emulator', project: PROJECT, host, node: process.version, platform: `${platform()} ${release()}`, logicalCpus: cpus().length, totalMemoryBytes: totalmem() },
    workload: { users, cycles, tripCount, operationsPerCycle: '1 leitura de viagem + 1 lote de confirmação + 1 lote de cancelamento; cada lote grava confirmação, contador e auditoria', includesAuthProvider: false, includesFlutterUI: false },
    limits: ['Emulador local não mede capacidade, quotas, faturamento ou saturação do serviço Cloud Firestore.', 'CPU e memória são do computador/gerador; não isolam o processo Java do emulador.', 'Não mede rede móvel, OAuth, cold start, ANR ou fluidez do Android.', 'Hipóteses do plano são sintéticas e precisam de validação com a instituição.'],
    stages,
  };
  mkdirSync('reports/load', { recursive: true });
  writeFileSync('reports/load/latest.json', JSON.stringify(report, null, 2) + '\n');
  const markdown = `# Carga executada no emulador\n\nInício: ${startedAt}. Commit-base: \`${commit}\` (o teste usa os arquivos atuais do checkout).\n\n` +
    '| Concorrência | Operações OK/total | Erros | Vazão OK/s | p50 ms | p95 ms | p99 ms | CPU média host |\n| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |\n' +
    stages.map(s => `| ${s.concurrency} | ${s.success}/${s.attempted} | ${s.errorRatePercent}% | ${s.successfulOperationsPerSecond} | ${s.latencyMs.p50} | ${s.latencyMs.p95} | ${s.latencyMs.p99} | ${s.hostCpuAveragePercent}% |`).join('\n') +
    '\n\n' + report.limits.map(limit => `- ${limit}`).join('\n') + '\n\nInvariantes e erros detalhados: `latest.json`. Não houve tráfego de produção.\n';
  writeFileSync('reports/load/latest.md', markdown);
  if (process.env.GITHUB_STEP_SUMMARY) appendFileSync(process.env.GITHUB_STEP_SUMMARY, markdown);
  if (stages.some(s => s.failed || !s.invariants.allCountersZero)) process.exitCode = 1;
} finally {
  await env.cleanup();
}
