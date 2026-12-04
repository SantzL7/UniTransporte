// Testes das regras do Firestore (firestore.rules) contra o Emulator Suite.
//
// Rode com o emulador do Firestore ligado (porta 8080):
//   cd test/firestore_rules && npm install && npm test
//
// Cada teste monta um banco fictício com as regras desligadas e depois
// confere, com as regras ligadas, o que cada perfil consegue ler e gravar.
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection,
  deleteDoc,
  deleteField,
  doc,
  getDoc,
  getDocs,
  increment,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';

const PROJECT = 'demo-unitransporte-rules';
const future = new Date(Date.now() + 2 * 3600 * 1000).toISOString();
const past = new Date(Date.now() - 3600 * 1000).toISOString();
const today = new Date(Date.now() - 3 * 3600 * 1000).toISOString().slice(0, 10);
const canonicalId = (tripId, studentId) => `${tripId}_${studentId}`;

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: PROJECT,
    firestore: {
      rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8'),
      host: '127.0.0.1',
      port: 8080,
    },
  });
});

after(async () => {
  await env?.cleanup();
});

const people = {
  admin: { uid: 'uid-admin', id: 'user-admin', role: 'admin', status: 'approved', email: 'admin@unitransporte.demo' },
  maria: { uid: 'uid-maria', id: 'user-maria', role: 'student', status: 'approved', collegeId: 'aurora', email: 'maria@exemplo.com' },
  joao: { uid: 'uid-joao', id: 'user-joao', role: 'student', status: 'approved', collegeId: 'serra', email: 'joao@exemplo.com' },
  lucas: { uid: 'uid-lucas', id: 'user-lucas', role: 'student', status: 'pending', collegeId: 'aurora', email: 'lucas@exemplo.com' },
  carlos: { uid: 'uid-carlos', id: 'user-carlos', role: 'driver', status: 'approved', driverId: 'driver-carlos', email: 'carlos@exemplo.com' },
  renata: { uid: 'uid-renata', id: 'user-renata', role: 'driver', status: 'approved', driverId: 'driver-renata', email: 'renata@exemplo.com' },
};

function userDoc(p) {
  return {
    id: p.id, name: p.id, email: p.email, phone: '(75) 99999-0000',
    passwordSalt: '', passwordHash: '', role: p.role, status: p.status,
    collegeId: p.collegeId ?? null, driverId: p.driverId ?? null,
    rejectionReason: null, reviewedBy: null, reviewedAtUtc: null,
    createdAtUtc: past, updatedAtUtc: past, authUid: p.uid,
    privacyConsentAtUtc: past,
  };
}

function accountOf(p) {
  return {
    userId: p.id, role: p.role, status: p.status,
    collegeId: p.collegeId ?? null, driverId: p.driverId ?? null,
  };
}

function profileOf(p) {
  return {
    id: p.id, name: p.id, role: p.role, status: p.status,
    collegeId: p.collegeId ?? null, driverId: p.driverId ?? null,
    createdAtUtc: past, updatedAtUtc: past,
  };
}

function trip(id, collegeId, driverId, deadline, extra = {}) {
  return {
    id, serviceDate: today, direction: 'inbound', routeId: 'r',
    collegeId, departureTime: '18:00', boardingDeadlineUtc: deadline,
    busId: 'bus', driverId, seatLimit: 2, status: 'scheduled', notes: null,
    createdAtUtc: past, _confirmed: 0, ...extra,
  };
}

function confirmation(id, tripId, studentId, status, t, extra = {}) {
  return {
    id, tripId, studentId, status, createdAtUtc: past, updatedAtUtc: past,
    cancelledAtUtc: null, _collegeId: t.collegeId, _driverId: t.driverId,
    ...extra,
  };
}

const trips = {
  aurora: trip('t-aurora', 'aurora', 'driver-carlos', future),
  auroraLate: trip('t-aurora-late', 'aurora', 'driver-carlos', past),
  auroraFull: trip('t-aurora-full', 'aurora', 'driver-carlos', future, { _confirmed: 2 }),
  serra: trip('t-serra', 'serra', 'driver-renata', future),
};

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'meta/estado'), { version: 2 });
    await setDoc(doc(db, 'public/catalogo'), { colleges: [{ id: 'aurora', name: 'Aurora', active: true }] });
    for (const p of Object.values(people)) {
      await setDoc(doc(db, 'users', p.id), userDoc(p));
      await setDoc(doc(db, 'accounts', p.uid), accountOf(p));
      await setDoc(doc(db, 'publicProfiles', p.id), profileOf(p));
    }
    for (const t of Object.values(trips)) await setDoc(doc(db, 'trips', t.id), t);
    const joaoId = canonicalId('t-serra', 'user-joao');
    await setDoc(doc(db, 'confirmations', joaoId), confirmation(joaoId, 't-serra', 'user-joao', 'confirmed', trips.serra));
    await setDoc(doc(db, 'audit', 'a1'), { id: 'a1', actorId: 'user-admin' });
    await setDoc(doc(db, 'colleges', 'aurora'), { id: 'aurora', name: 'Aurora', active: true });
  });
});

const as = (p) => env.authenticatedContext(p.uid, {
  email: p.email,
  firebase: { sign_in_provider: 'password' },
}).firestore();
const anonymous = () => env.unauthenticatedContext().firestore();

/** Confirma (ou cancela) e ajusta o total no mesmo lote, como o app faz. */
async function confirmWithCounter(db, t, confId, studentId, status, delta, extra = {}) {
  confId = canonicalId(t.id, studentId);
  const batch = writeBatch(db);
  batch.set(doc(db, 'confirmations', confId), confirmation(confId, t.id, studentId, status, t, extra));
  batch.update(doc(db, 'trips', t.id), { _confirmed: increment(delta), _lastConfirmation: confId });
  return batch.commit();
}

function rollCall(t, status = 'open') {
  return {
    id: t.id, tripId: t.id, status,
    openedBy: 'user-carlos', openedAtUtc: new Date().toISOString(),
    closedBy: null, closedAtUtc: null,
    _collegeId: t.collegeId, _driverId: t.driverId,
  };
}

async function openCall(db, t = trips.aurora) {
  return setDoc(doc(db, 'rollCalls', t.id), rollCall(t));
}

async function seedConfirmation(t = trips.aurora, studentId = 'user-maria') {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const id = canonicalId(t.id, studentId);
    await setDoc(doc(ctx.firestore(), 'confirmations', id),
      confirmation(id, t.id, studentId, 'confirmed', t));
    await updateDoc(doc(ctx.firestore(), 'trips', t.id), { _confirmed: 1 });
  });
}

describe('sem login', () => {
  test('lê só o catálogo público', async () => {
    const db = anonymous();
    await assertSucceeds(getDoc(doc(db, 'public/catalogo')));
    await assertFails(getDoc(doc(db, 'users/user-maria')));
    await assertFails(getDoc(doc(db, 'trips/t-aurora')));
    await assertFails(getDocs(collection(db, 'colleges')));
  });
});

describe('estudante', () => {
  test('lê o próprio cadastro, nunca o de outro estudante', async () => {
    const db = as(people.maria);
    await assertSucceeds(getDoc(doc(db, 'users/user-maria')));
    await assertFails(getDoc(doc(db, 'users/user-joao')));
    await assertFails(getDoc(doc(db, 'publicProfiles/user-joao')));
    await assertFails(getDocs(collection(db, 'users')));
  });

  test('lê só viagens da própria faculdade', async () => {
    const db = as(people.maria);
    await assertSucceeds(getDocs(query(collection(db, 'trips'), where('collegeId', '==', 'aurora'))));
    await assertFails(getDocs(collection(db, 'trips')));
    await assertFails(getDoc(doc(db, 'trips/t-serra')));
  });

  test('lê só as próprias confirmações e nada da auditoria', async () => {
    const db = as(people.maria);
    await assertSucceeds(getDocs(query(collection(db, 'confirmations'), where('studentId', '==', 'user-maria'))));
    await assertFails(getDoc(doc(db, 'confirmations/t-serra_user-joao')));
    await assertFails(getDocs(collection(db, 'confirmations')));
    await assertFails(getDocs(collection(db, 'audit')));
  });

  test('vê o nome da equipe (avisos e motorista)', async () => {
    const db = as(people.maria);
    await assertSucceeds(getDocs(query(collection(db, 'publicProfiles'), where('role', 'in', ['admin', 'driver']))));
    await assertSucceeds(getDoc(doc(db, 'publicProfiles/user-carlos')));
  });

  test('confirma dentro do prazo, com o total ajustado no mesmo lote', async () => {
    const db = as(people.maria);
    await assertSucceeds(confirmWithCounter(db, trips.aurora, 'c-maria', 'user-maria', 'confirmed', 1));
    await assertSucceeds(confirmWithCounter(db, trips.aurora, 'c-maria', 'user-maria', 'cancelled', -1));
  });

  test('não confirma sem ajustar o total', async () => {
    const db = as(people.maria);
    await assertFails(setDoc(doc(db, 'confirmations/c-maria'),
      confirmation('c-maria', 't-aurora', 'user-maria', 'confirmed', trips.aurora)));
  });

  test('não confirma depois do limite (hora do servidor)', async () => {
    const db = as(people.maria);
    await assertFails(confirmWithCounter(db, trips.auroraLate, 'c-late', 'user-maria', 'confirmed', 1));
  });

  test('não confirma em viagem lotada', async () => {
    const db = as(people.maria);
    await assertFails(confirmWithCounter(db, trips.auroraFull, 'c-full', 'user-maria', 'confirmed', 1));
  });

  test('não confirma em viagem de outra faculdade nem por outra pessoa', async () => {
    const db = as(people.maria);
    await assertFails(confirmWithCounter(db, trips.serra, 'c-x', 'user-maria', 'confirmed', 1));
    await assertFails(confirmWithCounter(db, trips.aurora, 'c-y', 'user-joao', 'confirmed', 1));
  });

  test('não altera o total em mais de 1 nem sem confirmação', async () => {
    const db = as(people.maria);
    await assertFails(updateDoc(doc(db, 'trips/t-aurora'), { _confirmed: 0, _lastConfirmation: 't-serra_user-joao' }));
    await assertFails(confirmWithCounter(db, trips.aurora, 'c-maria', 'user-maria', 'confirmed', 2));
  });

  test('não se aprova nem muda o próprio perfil', async () => {
    const db = as(people.lucas);
    await assertFails(updateDoc(doc(db, 'users/user-lucas'), { status: 'approved' }));
    await assertFails(updateDoc(doc(db, 'accounts/uid-lucas'), { status: 'approved' }));
    await assertFails(updateDoc(doc(db, 'accounts/uid-lucas'), { role: 'admin' }));
    await assertSucceeds(updateDoc(doc(db, 'users/user-lucas'), { phone: '(75) 98888-1111' }));
  });

  test('pendente não lê viagens', async () => {
    const db = as(people.lucas);
    await assertFails(getDocs(query(collection(db, 'trips'), where('collegeId', '==', 'aurora'))));
  });
});

describe('cadastro público', () => {
  const novo = { uid: 'uid-novo', id: 'user-novo', role: 'student', status: 'pending', collegeId: 'aurora', email: 'novo@exemplo.com' };

  test('cria só estudante pendente, com consentimento', async () => {
    const db = as(novo);
    const batch = writeBatch(db);
    batch.set(doc(db, 'accounts', novo.uid), accountOf(novo));
    batch.set(doc(db, 'users', novo.id), userDoc(novo));
    batch.set(doc(db, 'publicProfiles', novo.id), profileOf(novo));
    await assertSucceeds(batch.commit());
  });

  test('não se cadastra como aprovado, administrador ou sem consentimento', async () => {
    for (const change of [{ status: 'approved' }, { role: 'admin' }]) {
      const p = { ...novo, ...change };
      const db = as(p);
      const batch = writeBatch(db);
      batch.set(doc(db, 'accounts', p.uid), accountOf(p));
      batch.set(doc(db, 'users', p.id), userDoc(p));
      await assertFails(batch.commit());
    }
    const db = as(novo);
    const batch = writeBatch(db);
    batch.set(doc(db, 'accounts', novo.uid), accountOf(novo));
    batch.set(doc(db, 'users', novo.id), { ...userDoc(novo), privacyConsentAtUtc: null });
    await assertFails(batch.commit());
  });
});

describe('motorista', () => {
  test('lê só as próprias viagens e as confirmações delas', async () => {
    const db = as(people.carlos);
    await assertSucceeds(getDocs(query(collection(db, 'trips'), where('driverId', '==', 'driver-carlos'))));
    await assertFails(getDoc(doc(db, 'trips/t-serra')));
    await assertSucceeds(getDocs(query(collection(db, 'confirmations'), where('_driverId', '==', 'driver-carlos'))));
    await assertFails(getDoc(doc(db, 'confirmations/t-serra_user-joao')));
  });

  test('vê o nome dos passageiros, nunca o cadastro completo', async () => {
    const db = as(people.carlos);
    await assertSucceeds(getDoc(doc(db, 'publicProfiles/user-maria')));
    await assertFails(getDoc(doc(db, 'users/user-maria')));
  });

  test('registra presença e encerra só a própria viagem', async () => {
    const db = as(people.carlos);
    await seedConfirmation();
    await assertSucceeds(openCall(db));
    const attendance = (tripId, t) => ({
      id: canonicalId(tripId, 'user-maria'), tripId, studentId: 'user-maria', status: 'present',
      updatedAtUtc: past, updatedBy: 'user-carlos', note: null,
      _collegeId: t.collegeId, _driverId: t.driverId,
    });
    await assertSucceeds(setDoc(doc(db, 'attendances/t-aurora_user-maria'), attendance('t-aurora', trips.aurora)));
    await assertFails(setDoc(doc(db, 'attendances/t-serra_user-maria'), attendance('t-serra', trips.serra)));
    const batch = writeBatch(db);
    batch.update(doc(db, 'rollCalls/t-aurora'), {
      status: 'closed', closedBy: 'user-carlos', closedAtUtc: new Date().toISOString(),
    });
    batch.update(doc(db, 'trips/t-aurora'), { status: 'completed' });
    await assertSucceeds(batch.commit());
    await assertFails(updateDoc(doc(db, 'trips/t-serra'), { status: 'completed' }));
    await assertFails(updateDoc(doc(db, 'trips/t-aurora-late'), { seatLimit: 50 }));
  });

  test('inclui embarque sem confirmação na própria viagem', async () => {
    const db = as(people.carlos);
    await assertSucceeds(openCall(db));
    await assertSucceeds(confirmWithCounter(db, trips.aurora, 'c-walk', 'user-maria', 'confirmed', 1, { walkIn: true }));
    await assertFails(confirmWithCounter(db, trips.serra, 'c-walk2', 'user-joao', 'confirmed', 1, { walkIn: true }));
  });

  test('não lê auditoria nem cadastros', async () => {
    const db = as(people.carlos);
    await assertFails(getDocs(collection(db, 'audit')));
    await assertFails(getDocs(collection(db, 'users')));
  });
});

describe('administração', () => {
  test('lê e grava tudo', async () => {
    const db = as(people.admin);
    await assertSucceeds(getDocs(collection(db, 'users')));
    await assertSucceeds(getDocs(collection(db, 'audit')));
    await assertSucceeds(updateDoc(doc(db, 'accounts/uid-lucas'), { status: 'approved' }));
    await assertSucceeds(updateDoc(doc(db, 'trips/t-serra'), { seatLimit: 30 }));
  });
});

describe('catálogos e comprovantes por perfil', () => {
  test('catálogos operacionais: leitura autenticada, escrita só administrativa', async () => {
    for (const name of ['colleges', 'buses', 'drivers', 'routes', 'notices']) {
      const data = { id: 'fixture', name: 'Fictício', active: true };
      await assertSucceeds(setDoc(doc(as(people.admin), name, 'fixture'), data));
      await assertSucceeds(getDoc(doc(as(people.maria), name, 'fixture')));
      await assertSucceeds(getDoc(doc(as(people.carlos), name, 'fixture')));
      await assertFails(getDoc(doc(anonymous(), name, 'fixture')));
      await assertFails(setDoc(doc(as(people.maria), name, 'fixture'), data));
      await assertFails(setDoc(doc(as(people.carlos), name, 'fixture'), data));
    }
  });

  test('índice de acesso só é lido pelo titular e pela administração', async () => {
    await assertSucceeds(getDoc(doc(as(people.maria), 'accounts/uid-maria')));
    await assertSucceeds(getDoc(doc(as(people.admin), 'accounts/uid-maria')));
    await assertFails(getDoc(doc(as(people.joao), 'accounts/uid-maria')));
    await assertFails(getDoc(doc(as(people.carlos), 'accounts/uid-maria')));
    await assertFails(getDoc(doc(anonymous(), 'accounts/uid-maria')));
  });

  test('titular pendente envia documento, admin revisa e outros perfis não acessam', async () => {
    const metadata = {
      id: 'document-lucas', ownerId: 'user-lucas', type: 'identity',
      fileName: 'ficticio.pdf', mimeType: 'application/pdf', sizeBytes: 64,
      uploadedAtUtc: new Date().toISOString(), status: 'pending', reviewNote: null,
    };
    const own = as(people.lucas);
    await assertSucceeds(setDoc(doc(own, 'documents/document-lucas'), metadata));
    await assertSucceeds(getDoc(doc(own, 'documents/document-lucas')));
    await assertFails(getDoc(doc(as(people.maria), 'documents/document-lucas')));
    await assertFails(getDoc(doc(as(people.carlos), 'documents/document-lucas')));
    await assertFails(getDoc(doc(anonymous(), 'documents/document-lucas')));
    await assertFails(updateDoc(doc(own, 'documents/document-lucas'), { status: 'approved' }));
    await assertFails(updateDoc(doc(own, 'documents/document-lucas'), { ownerId: 'user-maria' }));
    await assertSucceeds(updateDoc(doc(as(people.admin), 'documents/document-lucas'), { status: 'approved' }));
    await assertFails(setDoc(doc(as(people.maria), 'documents/new-document'), {
      ...metadata, id: 'new-document', ownerId: 'user-maria',
    }));
  });
});

describe('LGPD e primeiro acesso', () => {
  test('motorista marca a própria troca de senha, sem mudar o perfil', async () => {
    const db = as(people.carlos);
    await assertSucceeds(updateDoc(doc(db, 'users/user-carlos'), { mustChangePassword: false }));
    await assertFails(updateDoc(doc(db, 'users/user-carlos'), { role: 'admin' }));
  });

  test('só a administração remove o acesso de um titular', async () => {
    await assertFails(deleteDoc(doc(as(people.maria), 'accounts/uid-joao')));
    await assertFails(deleteDoc(doc(as(people.carlos), 'accounts/uid-joao')));
    await assertSucceeds(deleteDoc(doc(as(people.admin), 'accounts/uid-joao')));
  });

  test('conta sem índice de acesso não lê mais nada', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await deleteDoc(doc(ctx.firestore(), 'accounts/uid-joao'));
    });
    const db = as(people.joao);
    await assertFails(getDoc(doc(db, 'users/user-joao')));
    await assertFails(getDocs(query(collection(db, 'trips'), where('collegeId', '==', 'serra'))));
  });
});

describe('registro de atividades', () => {
  const entry = (id, actorId, atUtc = new Date().toISOString()) => ({
    id, actorId, actorName: actorId, action: 'Confirmar trecho',
    entity: 'viagem', entityId: 't-aurora', atUtc, details: null,
    _updatedAt: serverTimestamp(),
  });

  test('cada pessoa registra só as próprias ações, com a hora do servidor', async () => {
    const db = as(people.maria);
    await assertSucceeds(setDoc(doc(db, 'audit/m1'), entry('m1', 'user-maria')));
    await assertFails(setDoc(doc(db, 'audit/m2'), entry('m2', 'user-joao')));
    const old = new Date(Date.now() - 3600 * 1000).toISOString();
    await assertSucceeds(setDoc(doc(db, 'audit/m3'), entry('m3', 'user-maria', old)));
    await assertFails(setDoc(doc(db, 'audit/m4'),
      { ...entry('m4', 'user-maria'), _updatedAt: past }));
  });

  test('só a administração lê, e ninguém altera nem apaga', async () => {
    await assertFails(getDoc(doc(as(people.maria), 'audit/a1')));
    await assertFails(getDocs(collection(as(people.carlos), 'audit')));
    const admin = as(people.admin);
    await assertSucceeds(getDoc(doc(admin, 'audit/a1')));
    await assertFails(updateDoc(doc(admin, 'audit/a1'), { action: 'outra' }));
    await assertFails(deleteDoc(doc(admin, 'audit/a1')));
  });

  test('admin não forja autor e evento offline mantém a hora oficial do servidor', async () => {
    const db = as(people.admin);
    await assertFails(setDoc(doc(db, 'audit/forged'), entry('forged', 'user-maria')));
    await assertSucceeds(setDoc(doc(db, 'audit/old-seed'), entry('old-seed', 'user-admin', past)));
    await assertFails(setDoc(doc(db, 'audit/forged-time'), {
      ...entry('forged-time', 'user-admin', past), _updatedAt: past,
    }));
    await assertFails(setDoc(doc(db, 'audit/invalid-time'), entry('invalid-time', 'user-admin', 'not-a-date')));
    await assertSucceeds(setDoc(doc(db, 'audit/admin-now'), entry('admin-now', 'user-admin')));
  });
});

describe('chamada aplicada no servidor', () => {
  test('bloqueia confirmação e cancelamento do estudante com chamada aberta', async () => {
    await seedConfirmation();
    await assertSucceeds(openCall(as(people.carlos)));
    const db = as(people.maria);
    await assertFails(confirmWithCounter(db, trips.aurora, '', 'user-maria', 'cancelled', -1));
    await assertFails(confirmWithCounter(db, trips.aurora, '', 'user-maria', 'confirmed', 0));
  });

  test('motorista não abre chamada de outra viagem ou de outro dia', async () => {
    const db = as(people.carlos);
    await assertFails(openCall(db, trips.serra));
    await env.withSecurityRulesDisabled(async (ctx) => {
      await updateDoc(doc(ctx.firestore(), 'trips/t-aurora'), { serviceDate: '2099-12-31' });
    });
    await assertFails(openCall(db));
  });

  test('não reabre chamada fechada nem conclui viagem sem fechar chamada no lote', async () => {
    const db = as(people.carlos);
    await assertSucceeds(openCall(db));
    await assertFails(updateDoc(doc(db, 'trips/t-aurora'), { status: 'completed' }));
    await assertFails(updateDoc(doc(db, 'rollCalls/t-aurora'), {
      status: 'closed', closedBy: 'user-carlos', closedAtUtc: new Date().toISOString(),
    }));
    await env.withSecurityRulesDisabled(async (ctx) => {
      await updateDoc(doc(ctx.firestore(), 'rollCalls/t-aurora'), { status: 'closed' });
    });
    await assertFails(setDoc(doc(db, 'rollCalls/t-aurora'), rollCall(trips.aurora)));
  });

  test('presença exige chamada aberta, confirmação, autor correto e identificador único', async () => {
    const db = as(people.carlos);
    const id = canonicalId('t-aurora', 'user-maria');
    const entry = {
      id, tripId: 't-aurora', studentId: 'user-maria', status: 'present',
      updatedBy: 'user-carlos', updatedAtUtc: new Date().toISOString(), note: null,
      _collegeId: 'aurora', _driverId: 'driver-carlos',
    };
    await assertFails(setDoc(doc(db, 'attendances', id), entry));
    await assertSucceeds(openCall(db));
    await assertFails(setDoc(doc(db, 'attendances', id), entry));
    await seedConfirmation();
    await assertFails(setDoc(doc(db, 'attendances', id), { ...entry, updatedBy: 'user-admin' }));
    await assertFails(setDoc(doc(db, 'attendances/duplicate'), { ...entry, id: 'duplicate' }));
    await assertSucceeds(setDoc(doc(db, 'attendances', id), entry));
  });

  test('embarque sem confirmação exige chamada e estudante aprovado da faculdade', async () => {
    const db = as(people.carlos);
    await assertFails(confirmWithCounter(db, trips.aurora, '', 'user-maria', 'confirmed', 1, { walkIn: true }));
    await assertSucceeds(openCall(db));
    await assertFails(confirmWithCounter(db, trips.aurora, '', 'user-lucas', 'confirmed', 1, { walkIn: true }));
    await assertFails(confirmWithCounter(db, trips.aurora, '', 'user-joao', 'confirmed', 1, { walkIn: true }));
  });

  test('estudante não cria confirmações duplicadas com outro id', async () => {
    const db = as(people.maria);
    const batch = writeBatch(db);
    batch.set(doc(db, 'confirmations/duplicate'), confirmation('duplicate', 't-aurora', 'user-maria', 'confirmed', trips.aurora));
    batch.update(doc(db, 'trips/t-aurora'), { _confirmed: increment(1), _lastConfirmation: 'duplicate' });
    await assertFails(batch.commit());
  });
});

describe('agenda validada no servidor', () => {
  test('admin não publica horários inválidos, data passada nem limite abaixo dos confirmados', async () => {
    const db = as(people.admin);
    const valid = trip('new-trip', 'aurora', 'driver-carlos', future, {
      serviceDate: future.slice(0, 10), departureTime: '23:59',
    });
    await assertSucceeds(setDoc(doc(db, 'trips/new-trip'), valid));
    await assertFails(setDoc(doc(db, 'trips/bad-time'), { ...valid, id: 'bad-time', departureTime: '25:99' }));
    await assertFails(setDoc(doc(db, 'trips/old-date'), { ...valid, id: 'old-date', serviceDate: '2000-01-01' }));
    await assertFails(setDoc(doc(db, 'trips/old-deadline'), { ...valid, id: 'old-deadline', boardingDeadlineUtc: past }));
    await assertFails(updateDoc(doc(db, 'trips/t-aurora-full'), { seatLimit: 1 }));
  });
});

describe('exclusão da própria conta (estudante)', () => {
  const anonymous = (p) => ({
    ...userDoc(p), name: 'Titular excluído',
    email: `excluido-${p.id}@removido.invalid`, phone: '', status: 'rejected',
    authUid: null, privacyConsentAtUtc: null, anonymizedAtUtc: new Date().toISOString(),
  });

  test('campos apagados (vínculo e consentimento) também valem', async () => {
    const db = as(people.maria);
    const { authUid, privacyConsentAtUtc, ...rest } = anonymous(people.maria);
    const batch = writeBatch(db);
    batch.delete(doc(db, 'accounts/uid-maria'));
    batch.set(doc(db, 'users/user-maria'),
      { ...rest, authUid: deleteField(), privacyConsentAtUtc: deleteField() },
      { merge: true });
    await assertSucceeds(batch.commit());
  });

  test('o estudante anonimiza o próprio cadastro e remove o próprio acesso', async () => {
    const db = as(people.maria);
    const batch = writeBatch(db);
    batch.delete(doc(db, 'accounts/uid-maria'));
    batch.set(doc(db, 'users/user-maria'), anonymous(people.maria));
    batch.set(doc(db, 'publicProfiles/user-maria'),
      { ...profileOf(people.maria), name: 'Titular excluído', status: 'rejected' });
    await assertSucceeds(batch.commit());
  });

  test('não usa a "exclusão" para mudar o perfil nem para mexer em outra pessoa', async () => {
    const db = as(people.maria);
    await assertFails(setDoc(doc(db, 'users/user-maria'),
      { ...anonymous(people.maria), role: 'admin' }));
    await assertFails(setDoc(doc(db, 'users/user-maria'),
      { ...anonymous(people.maria), email: 'outro@exemplo.com' }));
    await assertFails(setDoc(doc(db, 'users/user-joao'), anonymous(people.joao)));
    await assertFails(deleteDoc(doc(db, 'accounts/uid-joao')));
  });

  test('motorista também anonimiza a própria conta', async () => {
    const db = as(people.carlos);
    await assertSucceeds(setDoc(doc(db, 'users/user-carlos'), anonymous(people.carlos)));
  });
});

describe('primeiro administrador', () => {
  test('só o e-mail autorizado inicia o banco vazio, uma única vez', async () => {
    await env.clearFirestore();
    const intruder = as({ uid: 'uid-x', email: 'x@exemplo.com' });
    await assertFails(setDoc(doc(intruder, 'meta/estado'), { version: 2 }));
    const first = as(people.admin);
    await assertSucceeds(setDoc(doc(first, 'meta/estado'), { version: 2 }));
    // Banco iniciado: o mesmo e-mail sem cadastro de admin não grava mais.
    await assertFails(setDoc(doc(first, 'audit/a2'), { id: 'a2' }));
  });
});
