# UniTransporte

Aplicativo Flutter para o transporte universitário público entre **Ipirá e Feira de Santana (BA)**. Ele substitui as listas de WhatsApp: o estudante confirma a ida e a volta de cada dia, e o motorista faz a chamada de embarque pelo app.

Há três perfis, cada um com sua navegação:

- **Estudante:** cadastro com documentos, acompanhamento da aprovação, viagens da sua faculdade, confirmação e cancelamento de cada trecho, rota e pontos, avisos e histórico de presença.
- **Motorista:** viagens atribuídas, rota e horários, lista de confirmados e chamada (presente/falta).
- **Administrador:** painel de pendências, aprovação ou rejeição com motivo, gestão de faculdades, ônibus, motoristas, rotas, viagens e avisos, frequência e auditoria.

## Arquitetura

| Camada | Local |
| --- | --- |
| Telas por perfil | `lib/features/` (`auth`, `student`, `driver`, `admin`, `admin_management`, `common`, `widgets`) |
| Estado e sessão | `lib/data/controller.dart` (Riverpod `AppController`) |
| Backend local (regras e permissões) | `lib/data/backend.dart` (`LocalBackend`) |
| Modelo de dados | `lib/data/models.dart` |
| Persistência e relógio | `lib/data/store.dart` (`SharedPreferences`, `Clock`) |
| Dados fictícios | `lib/data/seed.dart` |
| Contrato (entidades, estados, operações, erros) | [`docs/CONTRATO.md`](docs/CONTRATO.md) |

Por decisão já tomada no projeto, o backend roda localmente, dentro do app. Todas as regras ficam no `LocalBackend`, fora da interface, e a [`docs/CONTRATO.md`](docs/CONTRATO.md) descreve as operações que um backend remoto (Firebase ou REST) precisaria reproduzir. Por isso não há Firebase Emulator nem servidor separado para subir.

## Pré-requisitos (Windows / VS Code)

- Flutter **3.50** ou mais recente (Dart ≥ 3.14). O projeto usa o SDK em `C:\src\flutter`. Confira com:

```powershell
C:\src\flutter\bin\flutter --version
```

- Para rodar no Android: Android Studio com um emulador, ou um aparelho com depuração USB. Para testar rápido, use o Chrome (`-d chrome`).
- No VS Code: extensões **Flutter** e **Dart**. Aponte `dart.flutterSdkPath` para `C:\src\flutter` se outra versão estiver no `PATH`.

## Executar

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

Na primeira execução o app gera os dados de demonstração e os salva localmente. As viagens "de hoje" são calculadas a partir do horário atual, para que as janelas de confirmação estejam abertas. Para recriar os dados (por exemplo, no dia seguinte):

```powershell
flutter run -d chrome --dart-define=RESET_DEMO=true
```

## Contas de demonstração

Em builds de desenvolvimento (`flutter run`), a tela de login lista essas contas e preenche os campos com um toque. Em builds de release (`--release`), a lista e o preenchimento não aparecem.

| Perfil | E-mail | Senha | Situação |
| --- | --- | --- | --- |
| Administrador | `admin@unitransporte.demo` | `admin123` | primeiro admin, criado pelo seed |
| Motorista | `motorista@unitransporte.demo` | `motorista123` | Carlos: viagens da Faculdade Aurora |
| Motorista | `renata@unitransporte.demo` | `motorista123` | Renata: viagens do Serra Azul |
| Estudante | `maria@unitransporte.demo` | `estudante123` | aprovada, Faculdade Aurora |
| Estudante | `joao@unitransporte.demo` | `estudante123` | aprovado, Serra Azul |
| Estudante | `lucas@unitransporte.demo` | `estudante123` | pendente de análise |
| Estudante | `bia@unitransporte.demo` | `estudante123` | rejeitada (motivo visível) |

São credenciais fictícias, válidas só no armazenamento local.

## Roteiro de demonstração

1. **Cadastro:** em "Criar conta de estudante", preencha nome, e-mail, telefone e faculdade e anexe os três comprovantes (identidade, matrícula, residência). Ao entrar, a conta aparece como *pendente* e as viagens ficam bloqueadas.
2. **Rejeição:** entre como `bia@...` e veja o motivo da rejeição. Corrija e reenvie, e o cadastro volta para análise.
3. **Aprovação:** como admin, abra **Aprovações**, revise os dados e documentos e aprove o cadastro. A ação aparece na auditoria do painel.
4. **Separação por faculdade:** Maria (Aurora) e João (Serra Azul) veem apenas as viagens da própria faculdade.
5. **Confirmação por trecho:** como estudante aprovado, confirme a ida e a volta de hoje, depois cancele a ida. A volta continua confirmada. Depois do limite, o app e o backend bloqueiam alterações.
6. **Chamada da volta:** como Carlos, abra a viagem de volta da Aurora. Os passageiros sem conferência aparecem em destaque. Abra a chamada, marque presença ou falta e encerre. O encerramento só é aceito com todos conferidos.
7. **Histórico:** volte como Maria e consulte **Viagens → Histórico**, que mostra o resultado da chamada.
8. **Cancelamento:** como admin, em **Gestão → Viagens**, cancele uma viagem com motivo. O histórico se mantém, e confirmações e chamada ficam bloqueadas.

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
flutter test
```

- `test/backend_test.dart` cobre os critérios de aceite no backend: cadastro pendente, permissões de aprovação e de documentos, auditoria, motivo de rejeição, separação por faculdade, independência entre ida e volta, idempotência e concorrência, limite exato, escopo do motorista, chamada da volta até o histórico, falta na ida, correção pelo admin, viagem cancelada, contato do motorista e persistência.
- `test/widget_test.dart` testa o login e a navegação de cada perfil e os fluxos de tela: cancelar e reconfirmar a ida mantendo a volta, bloqueio depois do prazo, chamada da volta (presença, encerramento e bloqueio com pendentes), aprovação com auditoria e rejeição com motivo.

Última execução (03/12/2026): `flutter analyze` sem problemas, `flutter test` com 42 testes aprovados. O roteiro de demonstração foi percorrido no navegador (`flutter run -d web-server`) e no emulador Android API 35 (imagem ATD) com o APK de debug: login, cancelamento e reconfirmação da ida com a volta mantida, chamada da volta (bloqueio com pendente e encerramento), histórico do estudante e persistência após reiniciar o app. Num emulador API 35 com imagem Google APIs, o cadastro novo foi concluído pelo seletor de arquivos do sistema: anexo dos três comprovantes, visualização do documento pelo admin, aprovação registrada na auditoria e acesso só às viagens da faculdade escolhida.

## Integração contínua

O workflow [`.github/workflows/ci.yml`](.github/workflows/ci.yml) roda no GitHub Actions a cada push em `main` e a cada pull request. Ele usa o Flutter 3.50.0 estável e tem dois jobs:

1. **Formatação, análise e testes:** `dart format --set-exit-if-changed`, `flutter analyze` e `flutter test`. Qualquer falha bloqueia o PR.
2. **Build Android (debug):** roda só se o primeiro passar e publica o APK de debug como artefato por 7 dias.

O workflow não usa segredos. Quando o build de release precisar de assinatura, a keystore deve entrar como segredo do repositório, nunca como arquivo versionado.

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

GPS em tempo real, notificações push, QR Code e pagamento ficam para etapas futuras. Migrar para um backend remoto (Firebase) também é um passo futuro, e o contrato já está documentado para isso.
