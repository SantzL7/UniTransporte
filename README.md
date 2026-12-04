# UniTransporte

Aplicativo Flutter para o transporte universitário público entre **Ipirá e Feira de Santana (BA)**. Ele substitui as listas de WhatsApp: o estudante confirma a ida e a volta de cada dia, e o motorista faz a chamada de embarque pelo app.

Há três perfis, cada um com sua navegação:

- **Estudante:** cadastro com documentos, acompanhamento da aprovação, viagens da sua faculdade, confirmação e cancelamento de cada trecho, rota e pontos, avisos e histórico de presença.
- **Motorista:** viagens atribuídas, rota e horários, lista de confirmados e chamada (presente/falta).
- **Administrador:** painel de pendências, aprovação ou rejeição com motivo, gestão de faculdades, ônibus, motoristas, rotas, viagens e avisos, frequência e auditoria.

## Equipe

- Guilherme Fernandes de Souza Serra
- Matheus da Silva Santos
- Ulysses Ró São Paulo Santos Silva

O registro de contribuições está em [docs/CONTRIBUICOES.md](docs/CONTRIBUICOES.md).

## Arquitetura

| Camada | Local |
| --- | --- |
| Telas por perfil | `lib/features/` (`auth`, `student`, `driver`, `admin`, `admin_management`, `common`, `widgets`, `help`) |
| Estado e sessão | `lib/data/controller.dart` (Riverpod `AppController`) |
| Contrato do domínio e DTOs | `lib/data/transport_repository.dart`, `lib/data/domain_models.dart` |
| Regras de negócio e permissões | `lib/data/backend.dart` (`LocalBackend`) |
| Firebase (Auth, Firestore em tempo real, Storage) | `lib/data/firebase/`, `firebase.json`, `firestore.rules`, `storage.rules` |
| Configuração de execução (`--dart-define`) | `lib/core/config.dart` |
| Modelo de dados | `lib/data/models.dart` |
| Persistência e relógio | `lib/data/store.dart` (`SharedPreferences`, `Clock`) |
| Dados fictícios | `lib/data/seed.dart` |
| Contrato (entidades, estados, operações, erros) | [`docs/CONTRATO.md`](docs/CONTRATO.md) |
| Arquitetura (camadas, classes, estados e modelo de dados) | [`docs/ARQUITETURA.md`](docs/ARQUITETURA.md) |
| Checklist de segurança com evidências | [`docs/SEGURANCA.md`](docs/SEGURANCA.md) |
| Checklist de requisitos e pendências | [`docs/CHECKLIST.md`](docs/CHECKLIST.md) |
| Capacidade e carga reproduzível | [`docs/CAPACIDADE.md`](docs/CAPACIDADE.md) |
| Assinatura, ofuscação e publicação | [`docs/RELEASE.md`](docs/RELEASE.md) |
| Evidências da Parte II e o que falta coletar | [`docs/EVIDENCIAS.md`](docs/EVIDENCIAS.md) |
| Contribuições e registro do apoio nesta revisão | [`docs/CONTRIBUICOES.md`](docs/CONTRIBUICOES.md) |

O app roda de dois jeitos, escolhidos na compilação:

| Modo | Login | Banco | Comprovantes | Uso |
| --- | --- | --- | --- | --- |
| **Firebase** (`--dart-define=BACKEND=firebase`) | Firebase Auth | Cloud Firestore, sincronizado em tempo real entre aparelhos | Cloud Storage | apresentação com vários aparelhos |
| **Local** (padrão) | senha com salt e hash no app | `SharedPreferences` | pasta privada do app | testes automatizados e uso offline |

Nos dois modos, as regras de negócio ficam no `LocalBackend`, fora da interface, e as telas são as mesmas. No modo Firebase, cada entidade vira um documento na coleção de mesmo nome (`users`, `trips`, `confirmations`, `attendances`, `rollCalls`, `audit`...). As senhas ficam só no Firebase Auth, nunca no Firestore. A [`docs/CONTRATO.md`](docs/CONTRATO.md) descreve as operações e o caminho para levar as regras para Cloud Functions. A [`docs/ARQUITETURA.md`](docs/ARQUITETURA.md) traz os diagramas Mermaid de camadas, classes, estados e modelo de dados.

Dentro do app, o ícone **?** no topo das telas abre o guia **Como usar**, com passos diferentes para estudante, motorista e administração, além das dúvidas frequentes. No login, o mesmo guia abre por **Como funciona**.

## Pré-requisitos (Windows / VS Code)

- Flutter **3.50** ou mais recente (Dart ≥ 3.14). O projeto usa o SDK em `C:\src\flutter`. Confira com:

```powershell
C:\src\flutter\bin\flutter --version
```

- Para rodar no Android: Android Studio com um emulador, ou um aparelho com depuração USB. Para testar rápido, use o Chrome (`-d chrome`).
- No VS Code: extensões **Flutter** e **Dart**. Aponte `dart.flutterSdkPath` para `C:\src\flutter` se outra versão estiver no `PATH`.

## Executar com Firebase (apresentação)

O Firebase roda localmente no **Firebase Emulator Suite**, com o projeto `demo-unitransporte`. Projetos com prefixo `demo-` não precisam de conta Google, chave nem credencial, e nada vai para a nuvem.

Pré-requisitos extras: Node.js 18+ e Java 11+ (o emulador do Firestore usa Java). Instale a CLI uma vez:

```powershell
npm install -g firebase-tools
```

**1. Suba o Firebase** (Auth 9099, Firestore 8080, Storage 9199, painel em http://localhost:4000). O `--export-on-exit` salva os dados ao encerrar com Ctrl+C:

```powershell
firebase emulators:start --project demo-unitransporte --import=./firebase-data --export-on-exit
```

Na primeira vez, a pasta `firebase-data` ainda não existe. Rode sem o `--import`:

```powershell
firebase emulators:start --project demo-unitransporte --export-on-exit=./firebase-data
```

> **Dados salvos antes das regras por perfil (dezembro de 2026):** o seed antigo não tem o índice `accounts`, e o login falha com "sem cadastro". Apague a pasta `firebase-data` antes de subir o emulador, ou abra o app uma vez com `--dart-define=RESET_DEMO=true`.

**2. Rode o app** em outro terminal. No primeiro uso, o app cria as contas fictícias no Firebase Auth e grava o seed no Firestore, autenticado como o primeiro administrador.

No navegador:

```powershell
flutter run -d chrome --dart-define=BACKEND=firebase --dart-define=DEMO_MODE=true
```

No emulador Android, que acessa o computador por `10.0.2.2`, endereço já configurado:

```powershell
flutter run -d <id-do-emulador> --dart-define=BACKEND=firebase --dart-define=DEMO_MODE=true
```

Num **celular real na mesma rede Wi-Fi**, informe o IP do computador (veja com `ipconfig`) e libere as portas 8080, 9099 e 9199 no Firewall do Windows:

```powershell
flutter run -d <id-do-celular> --dart-define=BACKEND=firebase --dart-define=DEMO_MODE=true --dart-define=FIREBASE_HOST=192.168.0.10
```

Ou gere um APK para instalar em vários celulares (o build de debug libera HTTP para o emulador; o de release, não):

```powershell
flutter build apk --debug --dart-define=BACKEND=firebase --dart-define=DEMO_MODE=true --dart-define=FIREBASE_HOST=192.168.0.10
```

**Tempo real:** abra o app em dois aparelhos, ou em duas abas do navegador em origens diferentes (por exemplo `localhost` e `127.0.0.1`, que guardam sessões separadas). Uma confirmação, aprovação ou chamada feita num aparece no outro sem recarregar.

**Sessão:** no Android, o Firebase Auth mantém o login ao fechar e reabrir o app. No navegador com o Emulator Suite (`localhost`), a sessão fica só em memória e recarregar a página pede login de novo, porque uma sessão salva seria restaurada antes da conexão com o emulador e desviaria o login para o servidor real. No projeto da nuvem, a sessão é mantida também no navegador.

**Regras de segurança** ([`firestore.rules`](firestore.rules), [`storage.rules`](storage.rules)): sem login, só o catálogo público (`public/catalogo`) pode ser lido. Ele traz as faculdades ativas, para o cadastro, e as contas fictícias, sem telefone, para o login da demonstração. Cadastros, viagens, confirmações, chamadas e o registro de atividades exigem conta com e-mail e senha, para ler e para gravar. Ao sair, o app descarta da memória os dados que não são públicos. Os comprovantes no Storage nunca são públicos e têm limite de 2 MB. O checklist completo, com evidências e riscos residuais, está em [`docs/SEGURANCA.md`](docs/SEGURANCA.md).

## Piloto com alunos reais (Firebase na nuvem)

O projeto **`unitransporte-piloto`** usa o plano gratuito (Spark), com Authentication (e-mail e senha) e Firestore em **São Paulo** (`southamerica-east1`). O piloto não pede documentos pessoais e não usa o Cloud Storage.

### Segurança e LGPD

As regras ([`firestore.rules`](firestore.rules)) restringem a leitura no próprio servidor, por perfil:

| Perfil | O que lê |
| --- | --- |
| Sem login | Só o catálogo público (faculdades ativas) |
| Estudante pendente ou rejeitado | O próprio cadastro |
| Estudante aprovado | O próprio cadastro, as viagens e rotas da própria faculdade, as próprias confirmações e presenças, os avisos e o nome da equipe. Nunca dados de outro estudante. |
| Motorista | As próprias viagens, as confirmações, presenças e chamadas delas, e o nome (sem e-mail ou telefone) das pessoas |
| Administração | Tudo, inclusive a auditoria e os pedidos de exclusão |

- `accounts/{uid}` liga a conta do Auth ao cadastro e é a base de todas as permissões. Ninguém altera o próprio perfil ou status, só reenvia o cadastro para análise.
- `publicProfiles/{id}` tem só nome, perfil, status e faculdade.
- A confirmação é conferida pelo servidor: faculdade, viagem programada, **prazo pela hora do servidor** e **lotação**, com o total em `trips/{id}._confirmed` mudando de 1 em 1, no mesmo lote da confirmação.
- O cadastro exige o aceite do **termo de uso e privacidade**, com data registrada. O termo identifica o controlador (`PRIVACY_CONTROLLER`, padrão: equipe do projeto acadêmico UniTransporte) e o contato do encarregado (`PRIVACY_CONTACT`, na configuração do piloto).
- No Perfil, o estudante usa **Excluir minha conta e meus dados**, confirma a senha e o app revoga o consentimento, apaga nome, e-mail, telefone, comprovantes e o vínculo com a conta de acesso. O cadastro vira anônimo e o histórico de viagens continua sem identificar a pessoa. A conta do Firebase Auth só é excluída depois que o servidor confirma a gravação dos dados anônimos; se a gravação falhar, nada é excluído. Motoristas e administração continuam pedindo a exclusão à equipe, e a administração pode concluir um pedido pelo painel.
- O **registro de atividades** guarda entrada e saída do app, cadastro, confirmações, cancelamentos, chamada, presenças, troca de senha e exclusão da conta. Cada pessoa grava só as próprias ações; a hora é conferida pelo servidor (tolerância de 5 minutos) e ninguém altera nem apaga registros, nem a administração.
- O motorista recebe a senha da administração e precisa **trocá-la no primeiro acesso**.
- Senhas ficam só no Firebase Auth. O e-mail do primeiro administrador fica só nas regras publicadas; no app vai apenas o hash SHA-256 dele.

### Arquivos do piloto (fora do Git)

- `firebase.piloto.env.json`: configuração do app (projeto, chave web, ids dos apps, `DOCUMENTS=false` e o hash do e-mail do primeiro administrador). A chave de API do Firebase identifica o projeto e não é segredo; a proteção vem das regras.
- `firestore.piloto.rules` e `firebase.piloto.json`: as regras com o e-mail do primeiro administrador em `bootstrapEmails()`. São gerados a partir de `firestore.rules`.

Publicar as regras (depois de `firebase login`):

```powershell
firebase deploy --only firestore:rules --config firebase.piloto.json --project unitransporte-piloto
```

Gerar o app do piloto:

```powershell
flutter build apk --release --dart-define-from-file=firebase.piloto.env.json
```

```powershell
flutter build web --dart-define-from-file=firebase.piloto.env.json -o build/web_piloto
```

### Primeiro acesso

1. No console, em **Authentication → Usuários → Adicionar usuário**, crie a conta do e-mail autorizado com uma senha só sua.
2. Entre no app com ela. Como o banco está vazio, o app cria o cadastro de administração e marca o banco como iniciado (`meta/estado`). A partir daí, nenhum outro e-mail consegue fazer isso.
3. Cadastre faculdades, ônibus, motoristas, rotas e viagens, e use **Repetir** para gerar a agenda.
4. Os alunos se cadastram pelo app, aceitam o termo e aguardam a aprovação.

### Testes das regras

Com o Firebase Emulator Suite ligado:

```powershell
cd test/firestore_rules; npm install; npm test
```

São **52 testes de regras** (42 Firestore e 10 Storage): o que cada perfil lê e grava, prazo, lotação, cadastro só como pendente, primeiro administrador, registro de atividades imutável, exclusão da própria conta e comprovantes privados.

## Executar no modo local

```powershell
flutter pub get
```

```powershell
flutter run -d chrome
```

Para Android, use `flutter run -d <id-do-emulador>`, com o id listado por `flutter devices`. Para iniciar um emulador já criado no Android Studio:

```powershell
flutter emulators --launch <nome-do-avd>
```

Também dá para instalar o APK de debug direto:

```powershell
flutter build apk --debug
```

```powershell
adb install -r build\app\outputs\flutter-apk\app-debug.apk
```

O anexo de comprovantes usa o seletor de arquivos do sistema. Imagens de emulador do tipo **ATD** (*Automated Test Device*) não trazem esse app, e o cadastro avisa que não há app de arquivos. Para testar o anexo, use um aparelho real ou um emulador com imagem **Google APIs**.

### Dados locais

O estado do app fica no `SharedPreferences`. O conteúdo dos comprovantes fica à parte, na pasta privada do app (ou no armazenamento do navegador, no Chrome). Dados salvos por versões anteriores são migrados automaticamente ao abrir o app (veja `docs/CONTRATO.md`, seção 8).

### Dados fictícios

Na primeira execução o app gera os dados de demonstração e os salva (no Firestore ou localmente). As viagens "de hoje" são calculadas a partir do horário atual, para que as janelas de confirmação estejam abertas. Os horários dos pontos acompanham a partida de cada viagem.

Para recriar os dados (por exemplo, no dia seguinte), entre como administrador e use **Perfil → Restaurar dados de demonstração**. No modo Firebase, todos os aparelhos recebem os dados novos na hora. O botão só aparece no modo demonstração. Também dá para recriar ao abrir o app:

```powershell
flutter run -d chrome --dart-define=RESET_DEMO=true
```

## Contas de demonstração

Em builds de desenvolvimento (`flutter run`) ou com `--dart-define=DEMO_MODE=true` (inclusive em release), a tela de login lista essas contas e preenche os campos com um toque. Sem isso, em release, a lista e o preenchimento não aparecem.

| Perfil | E-mail | Senha | Situação |
| --- | --- | --- | --- |
| Administrador | `admin@unitransporte.demo` | `admin123` | primeiro admin, criado pelo seed |
| Motorista | `motorista@unitransporte.demo` | `motorista123` | Carlos: viagens da Faculdade Aurora |
| Motorista | `renata@unitransporte.demo` | `motorista123` | Renata: viagens do Serra Azul |
| Estudante | `maria@unitransporte.demo` | `estudante123` | aprovada, Faculdade Aurora |
| Estudante | `joao@unitransporte.demo` | `estudante123` | aprovado, Serra Azul |
| Estudante | `pedro@unitransporte.demo` | `estudante123` | aprovado, Aurora, sem confirmar a volta (embarque sem confirmação) |
| Estudante | `lucas@unitransporte.demo` | `estudante123` | pendente de análise |
| Estudante | `bia@unitransporte.demo` | `estudante123` | rejeitada (motivo visível) |

São credenciais fictícias, válidas só no armazenamento local ou no Firebase Emulator.

## Roteiro de demonstração

Para apresentar em 6 a 8 minutos, siga [docs/APRESENTACAO.md](docs/APRESENTACAO.md). Abaixo, o roteiro completo.

1. **Cadastro:** em "Criar conta de estudante", preencha nome, e-mail, telefone e faculdade e anexe os três comprovantes (identidade, matrícula, residência). Ao entrar, a conta aparece como *pendente* e as viagens ficam bloqueadas.
2. **Rejeição:** entre como `bia@...` e veja o motivo da rejeição. Corrija e reenvie, e o cadastro volta para análise.
3. **Aprovação:** como admin, abra **Aprovações**, revise os dados e documentos e aprove o cadastro. A ação aparece na auditoria do painel.
4. **Separação por faculdade:** Maria (Aurora) e João (Serra Azul) veem apenas as viagens da própria faculdade. Cada card mostra as vagas livres, ou "Lotada". As viagens cujo ônibus já partiu saem da lista e ficam no histórico.
5. **Confirmação por trecho:** como estudante aprovado, confirme a ida e a volta de hoje, depois cancele a ida. A volta continua confirmada. Depois do limite, o app e o backend bloqueiam alterações.
6. **Chamada da volta:** como Carlos, abra a viagem de volta da Aurora. Os passageiros sem conferência aparecem em destaque. Abra a chamada (só no dia da viagem), marque presença ou falta e encerre. O encerramento só é aceito com todos conferidos. Com a chamada aberta, o estudante não confirma nem cancela mais pelo app.
   - **Embarque sem confirmação:** em "Adicionar passageiro sem confirmação", inclua o Pedro, que é aprovado na Aurora e não confirmou. Ele entra como presente e aparece no histórico como "Sem confirmação". Uma inclusão por engano pode ser removida enquanto a chamada estiver aberta.
7. **Histórico:** volte como Maria e consulte **Viagens → Histórico**, que mostra o resultado da chamada.
8. **Cancelamento:** como admin, em **Gestão → Viagens**, cancele uma viagem com motivo. O histórico se mantém, e confirmações e chamada ficam bloqueadas. Os estudantes confirmados recebem um aviso automático com o motivo.
9. **Agenda:** em **Gestão → Viagens → Repetir**, escolha o período e os dias da semana. As viagens são criadas com o mesmo horário, rota, ônibus, motorista, limite e prazo. As datas com conflito ou que já têm a viagem são puladas e listadas. Ao salvar uma viagem, o app recusa data passada, prazo vencido, motorista ou ônibus em duas saídas com menos de 90 minutos de intervalo e limite menor que o número de confirmados. Mudar o horário de uma viagem com confirmados gera um aviso para a faculdade.
10. **Frequência:** em **Gestão → Frequência por estudante**, escolha o período e a faculdade. A lista mostra, por estudante, as viagens confirmadas, as presenças, as faltas depois de confirmar (com percentual) e os embarques sem confirmação, com as maiores faltas primeiro. O ícone de download exporta em CSV, que abre direto no Excel. Em **Consultas e frequência**, a lista de uma viagem também pode ser exportada.
11. **Senha:** em **Perfil → Alterar senha**, a senha atual é conferida antes da troca. No login, **Esqueci minha senha** envia o link de redefinição pelo Firebase Auth. No emulador, o link aparece no painel em http://localhost:4000/auth. No modo local, o app orienta a procurar a administração.

## Permissões (resumo)

O backend valida cada operação, e a interface só reflete essas regras. A tabela completa está em [`docs/CONTRATO.md`](docs/CONTRATO.md).

- O cadastro público cria apenas **estudantes pendentes**. Motoristas são criados pelo admin, e o primeiro admin vem do seed (em produção, de um script privilegiado).
- Viagens exigem conta **aprovada** e são filtradas pela faculdade vinculada ao cadastro.
- Documentos: apenas o titular e o administrador têm acesso.
- O motorista vê apenas as viagens atribuídas a ele. A presença começa como "não conferida" e grava quem marcou e quando. Depois de encerrada a chamada, só o admin corrige, com motivo e auditoria.
- Confirmação e cancelamento valem até o limite de cada trecho, pela hora do servidor. No instante exato do limite a janela já está encerrada. Há um registro por estudante e viagem, e repetir a ação não cria outro.
- Os horários são exibidos em America/Bahia.

## Verificação

```powershell
dart format lib test
```

```powershell
flutter analyze
```

```powershell
flutter test --coverage
```

- `test/backend_test.dart` cobre os critérios de aceite no backend: cadastro pendente, permissões de aprovação e de documentos, auditoria, motivo de rejeição, separação por faculdade, independência entre ida e volta, idempotência e concorrência, limite exato, escopo do motorista, chamada da volta até o histórico, falta na ida, correção pelo admin, viagem cancelada, contato do motorista e persistência.
- O grupo "Registro de atividades" cobre entrada, cadastro, confirmação, cancelamento, chamada, presenças, idempotência e restauração da demonstração sem apagar o histórico.
- O grupo "LGPD: termo e exclusão" cobre a exclusão da própria conta com senha, a senha errada que não exclui nada e a falha de gravação que impede apagar a conta de acesso.
- O grupo "Sincronização e demonstração" cobre a alteração vinda de outro aparelho (tempo real), o aviso de falha ao gravar, a validação antes de criar a conta no Firebase Auth, o perfil localizado pelo e-mail autenticado, a restauração da demonstração e os horários dos pontos.
- `test/widget_test.dart` testa o login e a navegação de cada perfil e os fluxos de tela: cancelar e reconfirmar a ida mantendo a volta, bloqueio depois do prazo, chamada da volta (presença, encerramento e bloqueio com pendentes), aprovação com auditoria, rejeição com motivo, exclusão da própria conta e as diretrizes de acessibilidade (contraste, área de toque e rótulos) nas telas principais, além de texto ampliado a 200%.

Registro histórico declarado antes desta revisão (base 795cfde): `flutter analyze` sem problemas, `dart format` sem alterações, `flutter test` com 87 testes aprovados e `npm test` (regras do Firestore) com 31 testes aprovados. No emulador Android (API 35, Google APIs), o APK de debug com `BACKEND=firebase` foi instalado e testado contra o Emulator Suite pelo endereço `10.0.2.2`: catálogo público no login, login da Maria pelo Firebase Auth, viagens com as vagas livres e o cancelamento da ida no Android chegando em tempo real ao painel da admin no navegador (confirmados na ida de 2 para 1). Os grupos "Operação: agenda de viagens" e "Operação: chamada" cobrem conflitos de motorista e de ônibus, data e prazo passados, limite abaixo dos confirmados, avisos automáticos, repetição de viagens, a janela da chamada, o bloqueio do estudante com a chamada aberta e o embarque sem confirmação. No Emulator Suite também foram verificados: catálogo público legível e dados privados negados sem login; chamada aberta pelo motorista com inclusão do Pedro, gravada no Firestore com `walkIn`; e 20 viagens criadas pelo "Repetir". No modo Firebase, com o Emulator Suite e o build web, foram verificados: seed gravado no Firestore (coleções por entidade, sem senhas) com as contas criadas no Auth; login pelo Firebase Auth; cancelamento da ida pela estudante aparecendo no painel do admin, em outra sessão, sem recarregar; comprovante lido do Storage; aprovação gravada com autor e auditoria; restauração da demonstração propagada para a outra sessão; e leitura e escrita sem login negadas pelas regras. O roteiro de demonstração foi percorrido no navegador (`flutter run -d web-server`) e no emulador Android API 35 (imagem ATD) com o APK de debug: login, cancelamento e reconfirmação da ida com a volta mantida, chamada da volta (bloqueio com pendente e encerramento), histórico do estudante e persistência após reiniciar o app. Num emulador API 35 com imagem Google APIs, o cadastro novo foi concluído pelo seletor de arquivos do sistema: anexo dos três comprovantes, visualização do documento pelo admin, aprovação registrada na auditoria e acesso só às viagens da faculdade escolhida.

Nesta revisão, foram executados localmente **116 testes Flutter** (um teste de integração opt-in ignorado), análise estática sem problemas e cobertura de **59,46%**; **52 testes de regras Firestore/Storage**, todos aprovados; e uma carga sintética de **9.000 operações**, sem falhas, com até 100 concorrentes. O build web release também foi concluído. Os relatórios e seus limites estão em [docs/evidencias](docs/evidencias/README.md). A assinatura e a execução do APK final ainda precisam de comprovação.

## Integração contínua

O workflow [`.github/workflows/ci.yml`](.github/workflows/ci.yml) roda a cada push em `main`, pull request ou execução manual, com Flutter 3.50.0:

1. **Formatação, análise e testes:** `dart format --set-exit-if-changed`, `flutter analyze` e `flutter test --coverage`. O resumo LCOV apresenta o percentual medido, sem inventar uma meta de cobertura.
2. **Regras e carga:** executa os casos permitidos/negados Firestore e Storage no Emulator Suite e uma carga sintética local com percentis, taxa de erro e conferência de integridade. Logs e relatórios ficam como artefatos.
3. **Build Android (debug):** depende dos dois anteriores e publica APK debug por 7 dias. Isso comprova build de desenvolvimento, não assinatura de distribuição.

O CI não usa segredos. A release tem um [workflow manual separado](.github/workflows/release-android.yml), com assinatura própria, ofuscação e símbolos. Ele exige secrets e pode publicar uma nova GitHub Release depois de verificar a assinatura; veja [RELEASE.md](docs/RELEASE.md). Sem keystore própria o Gradle recusa release. Não há fallback para a chave debug.

## Git e convenção de commits

- Branch principal: `main`. Trabalhe em branches curtas (`feat/chamada-offline`, `fix/prazo-meia-noite`) e integre por pull request, com o CI verde.
- Mensagens no padrão [Conventional Commits](https://www.conventionalcommits.org/pt-br/), em português e no imperativo:

  ```text
  <tipo>(<escopo opcional>): <resumo curto>

  <corpo opcional explicando o porquê>
  ```

  | Tipo | Uso |
  | --- | --- |
  | `feat` | funcionalidade nova |
  | `fix` | correção de bug |
  | `test` | testes novos ou ajustados |
  | `docs` | README, contrato, checklist |
  | `refactor` | mudança interna sem alterar comportamento |
  | `chore` / `ci` | dependências, configuração, workflow |

  Escopos usuais: `estudante`, `motorista`, `admin`, `backend`, `auth`, `seed`.
  Exemplos: `feat(motorista): destacar passageiros sem conferência`, `fix(backend): encerrar a janela no instante exato do limite`.
- Nunca versione credenciais, keystores, arquivos do Firebase (`google-services.json`, `firebase_options.dart`) nem documentos pessoais. O `.gitignore` já bloqueia esses arquivos.

## Fora do escopo atual

GPS em tempo real, notificações push, QR Code e pagamento ficam para etapas futuras.

As regras atuais já restringem leitura por perfil, comprovantes e mutações de confirmação/chamada. Confirmações usam IDs canônicos e incremento atômico no mesmo lote. Isso não equivale a resolver conflitos globais de agenda entre duas administrações, nem prova capacidade de produção. As limitações atuais e as evidências pendentes estão em [CHECKLIST.md](docs/CHECKLIST.md), [SEGURANCA.md](docs/SEGURANCA.md) e [EVIDENCIAS.md](docs/EVIDENCIAS.md).
