// Testa a autorização real dos arquivos, incluindo a consulta do Storage ao
// Firestore. Exige os dois emuladores; nenhum dado vai para um projeto real.
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { deleteDoc, doc, setDoc } from 'firebase/firestore';
import { deleteObject, getBytes, listAll, ref, uploadBytes } from 'firebase/storage';

// O Storage Emulator consulta o Firestore no projeto usado ao iniciar a
// Emulator Suite. Um projectId diferente aqui testa outro banco e causa
// negações falsas até para o dono. O runner usa sempre um projeto demo-*.
const PROJECT = process.env.GCLOUD_PROJECT ?? 'demo-unitransporte';
if (!PROJECT.startsWith('demo-')) throw new Error('Use apenas um projeto demo-* nos testes.');
const BUCKET = `gs://${PROJECT}.appspot.com`;
const fileBytes = new Uint8Array([80, 68, 70]);
let env;

const people = {
  maria: { uid: 'uid-maria', userId: 'user-maria', role: 'student', status: 'approved' },
  joao: { uid: 'uid-joao', userId: 'user-joao', role: 'student', status: 'approved' },
  lucas: { uid: 'uid-lucas', userId: 'user-lucas', role: 'student', status: 'pending' },
  carlos: { uid: 'uid-carlos', userId: 'user-carlos', role: 'driver', status: 'approved' },
  admin: { uid: 'uid-admin', userId: 'user-admin', role: 'admin', status: 'approved' },
};

function storageAs(person) {
  return env.authenticatedContext(person.uid, {
    email: `${person.uid}@exemplo.com`, firebase: { sign_in_provider: 'password' },
  }).storage(BUCKET);
}

before(async () => {
  env = await initializeTestEnvironment({
    projectId: PROJECT,
    firestore: {
      rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8'),
      host: '127.0.0.1', port: 8080,
    },
    storage: {
      rules: readFileSync(new URL('../../storage.rules', import.meta.url), 'utf8'),
      host: '127.0.0.1', port: 9199,
    },
  });
});

after(async () => { await env?.cleanup(); });

beforeEach(async () => {
  await env.clearFirestore();
  await env.clearStorage();
  await env.withSecurityRulesDisabled(async (ctx) => {
    for (const person of Object.values(people)) {
      await setDoc(doc(ctx.firestore(), 'accounts', person.uid), {
        userId: person.userId, role: person.role, status: person.status,
        collegeId: 'aurora', driverId: null,
      });
    }
    for (const owner of [people.maria, people.joao, people.lucas]) {
      const id = `doc-${owner.userId}`;
      await setDoc(doc(ctx.firestore(), 'documents', id), { id, ownerId: owner.userId, status: 'pending' });
      await uploadBytes(ref(ctx.storage(BUCKET), `documentos/${id}`), fileBytes);
    }
  });
});

describe('comprovantes privados no Storage', () => {
  test('titular lê e atualiza o próprio arquivo, inclusive enquanto pendente', async () => {
    for (const person of [people.maria, people.lucas]) {
      const file = ref(storageAs(person), `documentos/doc-${person.userId}`);
      await assertSucceeds(getBytes(file));
      await assertSucceeds(uploadBytes(file, fileBytes));
    }
  });

  test('outro estudante e motorista não leem, sobrescrevem nem apagam o arquivo', async () => {
    for (const person of [people.joao, people.carlos]) {
      const file = ref(storageAs(person), 'documentos/doc-user-maria');
      await assertFails(getBytes(file));
      await assertFails(uploadBytes(file, fileBytes));
      await assertFails(deleteObject(file));
    }
  });

  test('sem login e sessão anônima não acessam comprovantes', async () => {
    const noLogin = env.unauthenticatedContext().storage(BUCKET);
    const anonymous = env.authenticatedContext('anonymous-uid', {
      firebase: { sign_in_provider: 'anonymous' },
    }).storage(BUCKET);
    for (const storage of [noLogin, anonymous]) {
      await assertFails(getBytes(ref(storage, 'documentos/doc-user-maria')));
      await assertFails(uploadBytes(ref(storage, 'documentos/doc-user-maria'), fileBytes));
    }
  });

  test('admin aprovado revisa e apaga comprovante; admin não aprovado não acessa', async () => {
    const file = ref(storageAs(people.admin), 'documentos/doc-user-maria');
    await assertSucceeds(getBytes(file));
    await assertSucceeds(deleteObject(file));
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'accounts/uid-admin'), {
        userId: 'user-admin', role: 'admin', status: 'pending',
      });
    });
    await assertFails(getBytes(ref(storageAs(people.admin), 'documentos/doc-user-joao')));
  });

  test('revogação do índice de acesso impede leitura mesmo com token ainda válido', async () => {
    const storage = storageAs(people.maria);
    await env.withSecurityRulesDisabled(async (ctx) => {
      await deleteDoc(doc(ctx.firestore(), 'accounts/uid-maria'));
    });
    await assertFails(getBytes(ref(storage, 'documentos/doc-user-maria')));
  });

  test('titular não troca o conteúdo de um documento que já foi aprovado', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'documents/doc-user-maria'), {
        id: 'doc-user-maria', ownerId: 'user-maria', status: 'approved',
      });
    });
    const file = ref(storageAs(people.maria), 'documentos/doc-user-maria');
    await assertSucceeds(getBytes(file));
    await assertFails(uploadBytes(file, fileBytes));
    await assertSucceeds(uploadBytes(ref(storageAs(people.admin), 'documentos/doc-user-maria'), fileBytes));
  });

  test('metadado de upload não permite assumir a propriedade do arquivo de outro titular', async () => {
    const file = ref(storageAs(people.joao), 'documentos/doc-user-maria');
    await assertFails(uploadBytes(file, fileBytes, {
      customMetadata: { ownerId: 'user-joao', ownerUid: 'uid-joao', role: 'admin' },
    }));
  });

  test('exige metadado persistido antes do upload e recusa arquivo vazio ou maior que 2 MB', async () => {
    const storage = storageAs(people.maria);
    await assertFails(uploadBytes(ref(storage, 'documentos/no-metadata'), fileBytes));
    const own = ref(storage, 'documentos/doc-user-maria');
    await assertFails(uploadBytes(own, new Uint8Array(0)));
    await assertFails(uploadBytes(own, new Uint8Array(2 * 1024 * 1024 + 1)));
    await assertSucceeds(uploadBytes(own, new Uint8Array(2 * 1024 * 1024)));
  });

  test('titular apaga o arquivo antes de remover o metadado', async () => {
    await assertSucceeds(deleteObject(ref(storageAs(people.maria), 'documentos/doc-user-maria')));
  });

  test('não lista o bucket nem grava em caminhos alternativos', async () => {
    for (const person of [people.maria, people.admin]) {
      const storage = storageAs(person);
      await assertFails(listAll(ref(storage, 'documentos')));
      await assertFails(uploadBytes(ref(storage, 'publico/file'), fileBytes));
      await assertFails(uploadBytes(ref(storage, 'documentos/nested/file'), fileBytes));
    }
  });
});
