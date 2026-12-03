# Checklist de segurança — UniTransporte

Revisão feita em **03/12/2026** sobre o código do repositório, as regras do
Firestore/Storage e os testes automatizados. Legenda:

- **OK** — implementado e com evidência no repositório ou em teste.
- **Parcial** — implementado com limitação conhecida.
- **Pendente** — não implementado; está na lista de riscos residuais.

As regras de negócio que dependem de Cloud Functions (plano Blaze) estão
marcadas como parciais: o app valida, mas o servidor não repete a checagem.

## 1. Autenticação e sessão

| Item | Situação | Evidência |
| --- | --- | --- |
| Login por e-mail e senha no Firebase Auth, sem cadastro anônimo | OK | `lib/data/firebase/firebase_auth_gateway.dart`; `firestore.rules` (`signedIn()` recusa `sign_in_provider == 'anonymous'`) |
| Senhas nunca vão para o Firestore | OK | Com Firebase, a senha vai só ao Firebase Auth; `FirestoreStore._sanitize` grava `passwordSalt` e `passwordHash` vazios (`lib/data/firebase/firestore_store.dart`) |
| Senha no modo local (demonstração offline) com salt e hash | OK | `LocalBackend.hashPassword`: SHA-256 com salt aleatório por conta (`Random.secure`); só no aparelho, nunca no servidor |
| Recuperação de senha por e-mail | OK | `sendPasswordReset` no gateway; botão "Esqueci minha senha" em `lib/features/auth.dart` |
| Troca de senha exige a senha atual | OK | `LocalBackend.changePassword` e `FirebaseAuthGateway.changePassword`; teste "troca de senha confere a atual..." em `test/backend_test.dart` |
| Motorista criado pela administração troca a senha no 1º acesso | OK | `mustChangePassword` bloqueia as telas até a troca; teste de tela "primeiro acesso troca a senha..." |
| Sessão mantida ao reabrir (Android) | OK | Firebase Auth persiste a sessão; teste manual no emulador registrado em `docs/CHECKLIST.md` |
| Sessão mantida ao recarregar a página (web) | OK | No projeto da nuvem a sessão é mantida; só com o Emulator Suite (`localhost`) ela fica em memória, para não desviar o login para o servidor real (`web/index.html`, `firebase_setup.dart`) |
| Verificação de e-mail | Parcial | O cadastro envia o link (`sendEmailVerification`) e o Perfil mostra "Confirme seu e-mail", com reenviar e "Já confirmei" (`lib/features/common.dart`). A confirmação ainda não é exigida pelas regras para usar o app |
| Login federado (Google) | Pendente | Fora do escopo atual; não há provedor federado configurado |
| MFA para a administração | Pendente | Não configurado no projeto do piloto |
| Bloqueio por tentativas repetidas (rate limit) | Pendente | Depende do Firebase Auth/App Check; não há controle próprio |

## 2. Autorização e regras do servidor

As permissões são derivadas de `accounts/{uid}` no servidor, não de dados
enviados pelo app. Nenhuma tela decide sozinha o que pode gravar.

| Item | Situação | Evidência |
| --- | --- | --- |
| Leitura restrita por perfil | OK | `firestore.rules`: estudante lê a própria faculdade; motorista só as viagens atribuídas; administração lê tudo |
| Ninguém eleva o próprio perfil ou status | OK | `accounts` exige `unchanged(['userId', 'role', 'driverId'])` e `ownStatusChange()`; teste "não se aprova nem muda o próprio perfil" |
| Cadastro público cria só estudante pendente, com consentimento | OK | Regra de `create` em `accounts`; testes "cria só estudante pendente, com consentimento" e "não se cadastra como aprovado..." |
| Primeiro administrador só inicia banco vazio | OK | `bootstrapEmails()` + `!exists(meta/estado)`; teste "só o e-mail autorizado inicia o banco vazio, uma única vez" |
| E-mail do primeiro administrador fora do app | OK | O app carrega só o SHA-256 (`FIRST_ADMIN_EMAIL_SHA256`); o e-mail em texto claro existe apenas nas regras publicadas, fora do Git |
| Administração não exclui o próprio cadastro pelo app | OK | `LocalBackend.completeDataDeletion` recusa; teste "só a administração exclui, e não o próprio cadastro" |
| Confirmação conferida no servidor: faculdade, prazo, lotação e total atômico | OK | Regras de `confirmations` + `trips._confirmed`; testes "não confirma depois do limite (hora do servidor)", "não confirma em viagem lotada" e "não altera o total em mais de 1" |
| Hora oficial vem do servidor | Parcial | `_updatedAt` é `request.time` nas regras e no `FirestoreStore`; o modo local usa o relógio injetado do backend. A maioria dos campos de negócio ainda usa o relógio do aparelho |
| Registro de atividades imutável | OK | `audit`: `allow update, delete: if false`; testes "só a administração lê, e ninguém altera nem apaga" e "cada pessoa registra só as próprias ações, com a hora do servidor" |
| Auditoria não permite forjar autor | Parcial | A regra aceita `staff()` criando registros em nome de outra pessoa; não há alteração/exclusão. O caso é aceitável no piloto, mas pode ser endurecido |
| Exclusão da própria conta só anonimiza o cadastro | OK | `selfAnonymized()` exige nome/e-mail/telefone anônimos, status `rejected`, sem `authUid` e sem consentimento; testes "o estudante anonimiza o próprio cadastro..." e "não usa a 'exclusão' para mudar o perfil..." |
| Motorista não usa a exclusão de estudante | OK | Teste "motorista não usa a exclusão de estudante" |
| Chamada só no dia, chamada aberta bloqueando a confirmação e conflito de motorista/ônibus | Parcial | Validadas no app (`LocalBackend`) e cobertas por testes de backend, mas não repetidas no servidor; exigem Cloud Functions (plano Blaze) |

Os **31 testes de regras** ficam em `test/firestore_rules/rules.test.js`. Para
reproduzir, com o Emulator Suite ligado:

```powershell
cd test/firestore_rules
npm install
npm test
```

Resultado da revisão: **31 passando, 0 falhando**.

## 3. Proteção de dados e LGPD

| Item | Situação | Evidência |
| --- | --- | --- |
| Coleta mínima: nome, e-mail, telefone, faculdade e consentimento | OK | Formulário de cadastro; documentos são opcionais/desligados no piloto (`DOCUMENTS=false`) |
| Consentimento explícito, com versão e data | OK | `privacyConsentAtUtc` e versão do termo; regra exige o campo no cadastro |
| Titular lê o termo no app | OK | Tela "Termo de uso e privacidade" em `lib/features/common.dart` |
| Titular exclui a própria conta e revoga o consentimento | OK | Botão "Excluir minha conta e meus dados" no Perfil; `AppController.deleteOwnAccount` confirma a senha, apaga os dados, espera o servidor e só então exclui a conta do Auth |
| Falha de gravação impede apagar a conta de acesso | OK | `flush(throwOnError: true)` em `AppController.deleteOwnAccount`; teste "exclusão da própria conta não segue se o servidor recusar" (`test/backend_test.dart`) |
| Histórico de viagens preservado sem identificar a pessoa | OK | `_anonymize` mantém confirmações/presenças ligadas ao cadastro anônimo; nome vira "Titular excluído" |
| Comprovantes apagados na exclusão | OK | `_anonymize` remove os documentos do titular; `completeDataDeletion` faz o mesmo no fluxo da administração |
| Revogar o consentimento sem excluir a conta | Parcial | A exclusão revoga o consentimento; não há opção separada de "revogar apenas o consentimento" |
| Portabilidade (exportar os meus dados) | Pendente | Não há exportação dos dados pessoais do titular |
| Prazo de retenção e rotina de limpeza | Pendente | Depende de definição com a instituição |
| Backups e alerta de uso do Firestore | Pendente | Backup programado exige plano Blaze; no Spark, exportação manual |

## 4. Segredos e configuração

| Item | Situação | Evidência |
| --- | --- | --- |
| Nenhum segredo versionado | OK | `firebase.piloto.env.json`, `firebase.piloto.json` e `firestore.piloto.rules` estão no `.gitignore`; varredura `git grep` por chaves privadas/tokens não encontrou nada |
| Chave de API do Firebase tratada como identificador, não segredo | OK | A proteção vem das regras; a chave web é pública por natureza |
| Configuração do piloto fora do repositório | OK | `--dart-define-from-file=firebase.piloto.env.json`; arquivo não rastreado |
| Contas e dados fictícios só em desenvolvimento | OK | `demoMode` exige build de debug ou `DEMO_MODE=true`; contas de demonstração não entram no piloto |
| Credenciais de release fora do Git | Pendente | O APK do piloto ainda usa a chave de debug; não há keystore de release |

## 5. Entrada, arquivos e abuso

| Item | Situação | Evidência |
| --- | --- | --- |
| Validação de campos e mensagens de erro sem detalhes internos | OK | `LocalBackend` valida nome, e-mail, telefone, faculdade, senha e prazos; erros viram `AppException` com mensagem em português |
| Política mínima de senha | OK | `validateNewPassword`; testes de senha no backend |
| Limite de 2 MB por comprovante | OK | Validado no app e em `storage.rules` |
| Storage restrito ao dono do comprovante | Parcial | As regras exigem login, mas qualquer conta autenticada que conheça o caminho pode ler/gravar; o app só entrega ao titular e à administração. No piloto os documentos estão desligados |
| App Check (somente o app oficial acessa o projeto) | Pendente | Não configurado; reduziria cadastros automáticos e abuso de escrita |
| Limite de tentativas de cadastro/login | Pendente | Sem controle próprio; depende do Firebase Auth/App Check |

## 6. Acessibilidade

| Item | Situação | Evidência |
| --- | --- | --- |
| Contraste de texto (WCAG AA) nas telas principais | OK | `meetsGuideline(textContrastGuideline)` em `test/widget_test.dart`, grupo "Acessibilidade": entrada, início, viagens e histórico, detalhe da viagem, chamada, painel, aprovações e gestão |
| Áreas de toque de pelo menos 48×48 dp | OK | `meetsGuideline(androidTapTargetGuideline)` nas mesmas telas |
| Botões com rótulo para o leitor de tela | OK | `meetsGuideline(labeledTapTargetGuideline)`; botões só com ícone têm `tooltip` (ex.: "Como usar", "Exportar CSV") |
| Texto ampliado a 200% sem quebrar o layout | OK | Teste "texto ampliado (200%) sem estourar o layout": entrada, início, perfil, viagens, histórico e detalhe; selos em `Wrap` e textos com quebra de linha |
| Progresso da chamada anunciado por extenso | OK | `Semantics(label: 'Chamada: X de Y conferidos')` na barra de `RollCallScreen` (`lib/features/driver.dart`); conferido no teste "chamada do motorista" |
| Status com texto e ícone, além da cor | OK | `StatusChip` sempre mostra rótulo e ícone (`lib/features/widgets.dart`) |
| Teste com leitor de tela real (TalkBack) | Pendente | As diretrizes automáticas passam; falta uma rodada manual com TalkBack no Android |

## 7. Dependências e cadeia de suprimentos

| Item | Situação | Evidência |
| --- | --- | --- |
| Versões travadas | OK | `pubspec.lock` e `test/firestore_rules/package-lock.json` versionados |
| Dependências mínimas e conhecidas | OK | `pubspec.yaml` usa Flutter/Firebase oficiais; não há pacote obscuro para autenticação ou criptografia |
| Auditoria automática de vulnerabilidades | Pendente | Não há `flutter pub outdated`/`npm audit` no CI nem alerta do Dependabot |
| Análise estática de segurança (SAST) | Parcial | `flutter analyze` no CI pega erros comuns, mas não é SAST de segurança |

## 8. CI e verificação

| Item | Situação | Evidência |
| --- | --- | --- |
| Formatação, análise e testes a cada push/PR | OK | `.github/workflows/ci.yml`: `dart format`, `flutter analyze`, `flutter test`, build Android debug |
| Build Android no CI | OK | Job `build-android` publica o APK debug por 7 dias |
| Testes das regras no CI | Pendente | Rodam localmente com o Emulator Suite; ainda não estão no workflow |
| Testes de integração com o Firestore real/emulador | Pendente | `FirestoreStore` foi conferido manualmente; não há teste automatizado de sincronização |
| Cobertura de testes medida | Pendente | Não há relatório de cobertura no CI |

## 9. Verificações executadas nesta revisão

```text
flutter analyze ......................... No issues found!
dart format --set-exit-if-changed ....... 31 arquivos, 0 alterados
flutter test ............................ 87 testes passando
npm test (regras do Firestore) .......... 31 testes passando
varredura de segredos no Git ............ nenhuma chave privada/token
```

## 10. Riscos residuais e prioridades

1. **App Check** e **exigir o e-mail confirmado** antes de abrir o piloto
   para mais alunos; hoje o link é enviado, mas a confirmação não é exigida.
2. **Restringir o Storage por dono** ou manter `DOCUMENTS=false` no piloto
   até a regra ser endurecida.
3. **Rodar os testes de regras no CI** com o Emulator Suite e medir cobertura.
4. **Cloud Functions (plano Blaze)** para repetir no servidor as regras que
   hoje só o app valida: chamada no dia, chamada aberta bloqueando a
   confirmação, conflito de motorista/ônibus e retenção.
5. **Release assinado e ofuscado**, com keystore fora do Git e segredo no CI.
6. **Backups/alertas** do Firestore e rotina de retenção acordada com a
   instituição.
7. **Revogação separada do consentimento** e **exportação dos dados** do
   titular para completar os direitos do art. 18 da LGPD.

Itens fora do escopo desta revisão: teste de invasão (pentest), MFA para
administração, política de resposta a incidentes e revisão jurídica do termo.
