# Testes das regras do Firebase

Execute na raiz do repositório, com Node, Java 21 e a Firebase CLI disponíveis:

```sh
npm ci --prefix test/firestore_rules
firebase emulators:exec --project demo-unitransporte --only auth,firestore,storage "node scripts/emulator-checks.mjs"
```

O runner executa os testes de autorização antes do ensaio de carga e salva o
resultado real em `reports/regras.tap`. Os testes inicializam dados fictícios
com as regras desativadas e verificam leituras e escritas permitidas e negadas
com as regras ligadas. Eles limpam os respectivos bancos e buckets locais;
execute-os em uma Emulator Suite exclusiva para testes, sem o app conectado.

O teste de Storage precisa usar o mesmo projeto da CLI (`GCLOUD_PROJECT`),
pois a consulta de autorização do Storage ao Firestore usa esse projeto.
Somente projetos `demo-*` são aceitos. Os endereços dos serviços são loopback:
Firestore em `127.0.0.1:8080` e Storage em `127.0.0.1:9199`.

## Garantias verificadas

- Leitura e escrita por perfil, cadastro pendente e bloqueio de elevação de
  privilégio; titular e administração têm acesso aos comprovantes.
- O Storage usa `accounts/{uid}` e `documents/{id}.ownerId`, sem confiar em
  proprietário declarado nos metadados do upload. Recusa listagem, outros
  caminhos, arquivo vazio e arquivo acima de 2 MB. O titular não substitui o
  conteúdo de um documento aprovado.
- Confirmações e presenças usam `{tripId}_{studentId}`; chamadas usam `tripId`.
  Isso permite validar unicidade e relacionamentos no servidor.
- O estudante não confirma/cancela depois de iniciar a chamada; o motorista
  só registra presença com chamada aberta e confirmação existente. A chamada
  abre no dia da viagem e seu fechamento acompanha a conclusão da viagem no
  mesmo lote. Uma chamada fechada não é reaberta pelo motorista.
- A agenda recusa horário inválido, nova viagem programada no passado, prazo
  vencido e redução do limite abaixo do total confirmado.
- Auditoria é imutável e vincula o autor à conta. `_updatedAt` deve ser
  `serverTimestamp()` e é o horário oficial; `atUtc` é o horário declarado do
  evento, que pode ser antigo para permitir sincronização de ações offline.

## Ordem de operações e migração

Persista o cadastro, o índice da conta e o metadado do comprovante antes de
enviar o arquivo. Na exclusão, aguarde apagar o arquivo antes de remover seu
metadado e o índice da conta. A autorização do arquivo depende desses dados.

As regras continuam permitindo ler os identificadores antigos, mas novas
gravações usam IDs determinísticos. Um banco existente precisa da migração
administrativa antes de liberar os clientes atualizados; converter só a
cópia em memória do estudante não autoriza apagar os registros antigos.

## Limites que continuam exigindo trabalho no servidor

As regras não consultam listas arbitrárias para contar passageiros ainda
sem conferência ou localizar conflitos entre todas as viagens. O bloqueio de
fechamento com pendentes e os conflitos de motorista/ônibus continuam no
domínio do app. Para proteção contra um cliente adulterado, use contadores e
reservas atômicos validados ou uma operação de servidor (por exemplo, Cloud
Functions). O mesmo vale para impedir a exclusão do último administrador:
contar administradores apenas no cliente não estabelece essa garantia.

Uma conta administrativa continua sendo privilegiada para correções e
restauração dos dados de demonstração. Ela também não pode alterar ou apagar
uma entrada de auditoria já gravada.

## Integração opcional do adaptador Dart

`test/firebase_integration_test.dart` exercita o bootstrap real, a repetição
de uma gravação negada e a atualização das consultas após aprovação em outro
cliente. Fica ignorado na execução normal da VM. Em uma Emulator Suite nova,
iniciada com `--project demo-unitransporte-adapter`, execute:

```sh
flutter test --platform chrome --dart-define=FIREBASE_INTEGRATION=true --dart-define=BACKEND=firebase --dart-define=DEMO_MODE=true --dart-define=FIREBASE_PROJECT=demo-unitransporte-adapter test/firebase_integration_test.dart
```

A análise estática desse arquivo passou. A execução web ainda não foi
validada neste ambiente: o harness do Flutter no Chrome travou antes de
iniciar os testes, inclusive em um teste mínimo sem Firebase (`Iframe JS
Execution Stalled`). O Edge instalado encerrou antes de abrir o DevTools.
Esse teste não é evidência de integração aprovada e não substitui os testes
das regras efetivamente executados.
