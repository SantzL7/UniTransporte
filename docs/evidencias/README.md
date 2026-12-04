# Evidências executadas localmente

Em 03/12/2026, nesta revisão, foram executados:

- **114 testes Flutter aprovados e um teste de integração opt-in ignorado**, com Flutter 3.50.0/Dart 3.14.0. Análise estática sem problemas e formatação sem alterações. Cobertura de 4.134/6.955 linhas (**59,44%**): [relatório LCOV resumido](cobertura-2026-12-03.md). Build web release concluído; isso não substitui o ensaio no Android.

- **52 testes de regras Firestore/Storage: 52 aprovados, zero falhas**, 13 grupos, duração do runner 20.294,2933 ms. Comando: `firebase emulators:exec --project demo-unitransporte --only auth,firestore,storage "node scripts/emulator-checks.mjs"`. O runner também concluiu o smoke de carga de 720 operações sem erros.
- **Quatro testes Node das ferramentas**: cálculo de cobertura e rejeição de configuração insegura de release, todos aprovados com `node --test scripts/tooling.test.mjs`.
- **Carga ampliada de 9.000 operações** com 100 usuários, oito viagens e dez ciclos nos níveis 10/50/100 concorrentes. Resultados originais: [JSON](carga-emulador-2026-12-03.json) e [tabela](carga-emulador-2026-12-03.md).

Ambiente: Windows, Node 24.22.3 e Java 21, Firebase CLI 14.9.0, emuladores Firestore 1.19.8 e Storage 1.1.3. O CI usa Node 22/Java 21 e gera evidências próprias a cada execução. Não houve uso de credenciais ou dados de produção.

O checkout ainda tinha alterações não commitadas sobre a base `795cfde3ac413778950b62750a0870a99f29293e`; o campo `commit` do JSON identifica essa base, não afirma que o código testado seja igual à tag antiga. O SHA-256 de `firestore.rules` utilizado é `9102a88f52b33a66cb53b1c83220c11996542db3c341d6855bfc0db68990153a`. A versão seguinte do script também grava esse hash em cada relatório gerado.

Os logs completos locais ficam em `reports/regras.tap` e `reports/emulator-checks.log`, ignorados pelo Git; a execução Actions preserva seus próprios logs como artefato. Esses resultados não comprovam o APK final, capacidade da nuvem, cinco testadores externos, ANR, startup ou fluidez. Veja [EVIDENCIAS.md](../EVIDENCIAS.md) para as verificações externas ainda necessárias.
