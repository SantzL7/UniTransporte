# Evidências executadas localmente

Em 03/12/2026, nesta revisão, foram executados:

- **116 testes Flutter aprovados e um teste de integração opt-in ignorado**, com Flutter 3.50.0/Dart 3.14.0. Análise estática sem problemas e formatação sem alterações. Cobertura de 4.141/6.964 linhas (**59,46%**): [relatório LCOV resumido](cobertura-2026-12-03.md). Build web release concluído; isso não substitui o ensaio no Android.

- **52 testes de regras Firestore/Storage: 52 aprovados, zero falhas**, 13 grupos. Revalidados após a correção do gRPC, duração do runner 11.030,3608 ms. Comando: `firebase emulators:exec --project demo-unitransporte --only auth,firestore,storage "node --test --test-concurrency=1 test/firestore_rules/rules.test.js test/firestore_rules/storage.test.js"`. Log local: `reports/npm-security-rules.txt`.
- **Quatro testes Node das ferramentas**: cálculo de cobertura e rejeição de configuração insegura de release, todos aprovados com `node --test scripts/tooling.test.mjs`.
- **Carga ampliada de 9.000 operações** com 100 usuários, oito viagens e dez ciclos nos níveis 10/50/100 concorrentes. Resultados originais: [JSON](carga-emulador-2026-12-03.json) e [tabela](carga-emulador-2026-12-03.md).

Ambiente: Windows, Node 24.22.3 e Java 21, Firebase CLI 14.9.0, emuladores Firestore 1.19.8 e Storage 1.1.3. O CI usa Node 22/Java 21 e gera evidências próprias a cada execução. Não houve uso de credenciais ou dados de produção.

A carga atual foi reexecutada sobre a base `6ad362e4517c3dcb89492f35cbcb7c3a6e8aee7b`, com o override de segurança do gRPC 1.13.6 ainda não commitado; o campo `commit` identifica essa base. O JSON registra as versões efetivas das dependências de teste e o SHA-256 das regras: `9102a88f52b33a66cb53b1c83220c11996542db3c341d6855bfc0db68990153a`. A instalação reproduzível por `npm ci` e o `npm audit` desse pacote de testes concluíram com zero vulnerabilidades conhecidas.

Os logs completos locais ficam em `reports/regras.tap` e `reports/emulator-checks.log`, ignorados pelo Git; a execução Actions preserva seus próprios logs como artefato. Esses resultados não comprovam o APK final, capacidade da nuvem, cinco testadores externos, ANR, startup ou fluidez. Veja [EVIDENCIAS.md](../EVIDENCIAS.md) para as verificações externas ainda necessárias.
