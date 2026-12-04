# Arquitetura — UniTransporte

Documento de manutenção: camadas, classes, estados, modelo de dados, decisões técnicas e dependências. Os diagramas usam [Mermaid](https://mermaid.js.org/), que o GitHub desenha direto na página. O contrato das operações está em [CONTRATO.md](CONTRATO.md).

## 1. Camadas

```mermaid
flowchart TB
  subgraph UI["Apresentação — lib/features/"]
    direction LR
    auth["auth.dart<br/>login, cadastro, termo"]
    student["student.dart<br/>início, viagens, histórico"]
    driver["driver.dart<br/>viagens, chamada"]
    admin["admin.dart · admin_management.dart · admin_frequency.dart<br/>painel, aprovações, gestão, frequência"]
    common["common.dart · widgets.dart · help.dart<br/>perfil, avisos, ajuda, componentes"]
  end

  subgraph STATE["Estado — lib/data/controller.dart"]
    controller["AppController (Riverpod)<br/>sessão, mutações, tempo real"]
  end

  subgraph DOMAIN["Domínio — lib/data/"]
    backend["LocalBackend implements TransportRepository<br/>regras de negócio e permissões"]
    models["models.dart<br/>entidades e estados"]
    dto["domain_models.dart<br/>DTOs e PasswordPolicy"]
  end

  subgraph PORTS["Serviços abstratos"]
    repository["TransportRepository<br/>contrato do domínio"]
    store["LocalStore"]
    docs["DocumentStore"]
    authgw["AuthGateway"]
    clock["Clock"]
  end

  subgraph ADAPTERS["Adaptadores"]
    prefs["PrefsStore / MemoryStore"]
    firestore["FirestoreStore<br/>leitura por perfil + tempo real"]
    files["FileDocumentStore / StorageDocumentStore"]
    fbauth["FirebaseAuthGateway / LocalAuthGateway"]
  end

  subgraph CLOUD["Firebase — nuvem configurada ou emuladores"]
    fa[("Auth")]
    fs[("Firestore + firestore.rules")]
  end

  UI --> controller
  controller --> repository
  UI -. consultas .-> repository
  repository --> backend
  backend --> models
  backend --> dto
  backend --> store & docs & clock
  controller --> authgw
  store --> prefs & firestore
  docs --> files
  authgw --> fbauth
  firestore --> fs
  fbauth --> fa
  fbauth -. modo local .-> repository
```

- `backendProvider`, `AppController`, `LocalAuthGateway` e as telas dependem de `TransportRepository`, definido em `transport_repository.dart`. `LocalBackend` implementa o contrato; nenhuma tela precisa importar sua classe concreta ou chamar um SDK Firebase.
- As telas observam o controlador para estado/mutações e consultam o contrato do domínio. Operações de mutação passam pelo controlador, que informa andamento, evita duplicação e aguarda a persistência antes de confirmar sucesso. Consultas não modificam o estado diretamente.
- As regras de negócio (prazo, lotação, chamada, transições de estado) ficam no `LocalBackend`, fora dos widgets. No Firebase, as mais sensíveis são repetidas em `firestore.rules`, conferidas pelo servidor.
- **Trocar a fonte de dados não muda as telas:** o `main.dart` escolhe `PrefsStore` (local) ou `FirestoreStore` (Firebase) e o `AuthGateway` correspondente. Os testes usam `MemoryStore` e `FixedClock`.
- `domain_models.dart` reúne nove DTOs usados por ambos os lados do contrato e a validação `PasswordPolicy`. `BusRoute` faz cópia defensiva e expõe `stops` imutável; alterações de rota usam uma nova instância.

## 2. Classes principais

```mermaid
classDiagram
  direction LR
  class AppController {
    +currentUser UserAccount?
    +signIn(email, senha)
    +signOut()
    +registerStudent(...)
    +createDriver(...)
    +deleteOwnAccount(senha)
    +mutate(acao)
  }
  class LocalBackend {
    +data AppData
    +confirmTrip(studentId, tripId)
    +cancelConfirmation(studentId, tripId)
    +openRollCall(driverUserId, tripId)
    +markAttendance(...)
    +closeRollCall(...)
    +reviewStudent(...)
    +repeatTrip(...)
    +studentFrequency(...)
    +recordSession(userId, signIn)
    +deleteOwnAccount(userId)
    +completeDataDeletion(...)
  }
  class TransportRepository {
    <<interface>>
    +data AppData
    +changes Stream
    +persistErrors Stream
    +confirmTrip(studentId, tripId)
    +studentHistory(...)
    +flush(throwOnError)
    +retryPersistence()
  }
  class PasswordPolicy {
    +validateNewPassword(password)
  }
  class TripInfo
  class StudentTripStatus
  class AdminCatalog
  class BoardingEntry
  class DashboardStats
  class StudentFrequencyRow
  class TripRepeatResult
  class StudentHistoryEntry
  class PickedDocument
  class LocalStore {
    <<abstract>>
    +load() String?
    +save(json)
    +clear()
    +remoteChanges Stream
  }
  class AuthGateway {
    <<abstract>>
    +signIn(email, senha)
    +createAccount(email, senha) uid
    +changePassword(...)
    +sendPasswordReset(email)
    +verifyPassword(email, senha)
    +deleteCurrentAccount()
  }
  class DocumentStore {
    <<abstract>>
    +put(id, bytes)
    +get(id)
    +delete(id)
  }
  class Clock {
    <<abstract>>
    +nowUtc() DateTime
  }
  class FirestoreStore
  class PrefsStore
  class FirebaseAuthGateway
  class LocalAuthGateway

  AppController --> TransportRepository
  AppController --> AuthGateway
  TransportRepository <|.. LocalBackend
  LocalAuthGateway --> TransportRepository
  TransportRepository --> TripInfo
  TransportRepository --> StudentTripStatus
  TransportRepository --> AdminCatalog
  TransportRepository --> BoardingEntry
  TransportRepository --> DashboardStats
  TransportRepository --> StudentFrequencyRow
  TransportRepository --> TripRepeatResult
  TransportRepository --> StudentHistoryEntry
  TransportRepository --> PickedDocument
  LocalBackend --> PasswordPolicy
  LocalBackend --> LocalStore
  LocalBackend --> DocumentStore
  LocalBackend --> Clock
  LocalStore <|-- FirestoreStore
  LocalStore <|-- PrefsStore
  AuthGateway <|.. FirebaseAuthGateway
  AuthGateway <|.. LocalAuthGateway
```

## 3. Estados e transições

### Conta (`AccountStatus`)

```mermaid
stateDiagram-v2
  [*] --> pending: cadastro público (com aceite do termo)
  pending --> approved: administração aprova
  pending --> rejected: administração rejeita (motivo obrigatório)
  rejected --> pending: titular corrige e reenvia
  approved --> rejected: dados excluídos (LGPD), cadastro anônimo
  pending --> rejected: dados excluídos (LGPD)
```

### Viagem (`TripStatus`) e chamada (`RollCallStatus`)

```mermaid
stateDiagram-v2
  state Viagem {
    [*] --> scheduled: administração cria ou repete
    scheduled --> cancelled: administração cancela (motivo, aviso aos confirmados)
    scheduled --> completed: motorista encerra a chamada
    cancelled --> [*]
    completed --> [*]
  }
  state Chamada {
    [*] --> notStarted
    notStarted --> open: motorista abre (só no dia da viagem)
    open --> closed: motorista encerra (todos conferidos)
    closed --> [*]
  }
```

### Confirmação e presença

```mermaid
stateDiagram-v2
  state Confirmação {
    [*] --> confirmed: estudante confirma (antes do limite, com vaga)
    confirmed --> cancelled: estudante cancela (antes do limite)
    cancelled --> confirmed: reconfirma (antes do limite)
    [*] --> confirmed: motorista inclui sem confirmação (walkIn)
  }
  state Presença {
    [*] --> notChecked
    notChecked --> present: motorista, chamada aberta
    notChecked --> absent: motorista, chamada aberta
    present --> absent: motorista (chamada aberta) ou administração (com motivo)
    absent --> present: motorista (chamada aberta) ou administração (com motivo)
  }
```

Estados finais (`cancelled` e `completed` da viagem, `closed` da chamada) não são reabertos pelo fluxo normal. Depois do fechamento, só a administração corrige uma presença, com motivo registrado na auditoria.

### Exclusão da própria conta (LGPD)

```mermaid
sequenceDiagram
  actor Estudante
  participant Perfil
  participant Controller as AppController
  participant Auth as FirebaseAuthGateway
  participant Backend as LocalBackend
  participant Store as FirestoreStore

  Estudante->>Perfil: "Excluir minha conta e meus dados" + senha
  Perfil->>Controller: deleteOwnAccount(senha)
  Controller->>Auth: verifyPassword(email, senha)
  Auth-->>Controller: ok (ou "senha incorreta")
  Controller->>Backend: deleteOwnAccount(userId)
  Backend->>Backend: registra a ação na auditoria
  Backend->>Backend: anonimiza cadastro e apaga comprovantes
  Backend->>Store: salva o estado
  Controller->>Backend: flush(throwOnError: true)
  alt gravação falhou
    Backend-->>Controller: erro
    Controller-->>Perfil: mostra o erro e mantém a conta
  else gravação confirmada
    Controller->>Auth: deleteCurrentAccount()
    Auth-->>Controller: conta do Auth excluída
    Controller->>Controller: encerra a sessão local
    Controller-->>Perfil: volta ao login
  end
```

A conta do provedor de identidade só é excluída **depois** de o servidor
confirmar a gravação dos dados anônimos. Se a gravação falhar, o app mantém a
conta para não deixar dados pessoais órfãos no Firestore. A auditoria é
registrada antes da anonimização e nunca é apagada.

## 4. Modelo de dados (Firestore)

```mermaid
erDiagram
  accounts ||--|| users : "índice das regras (uid → cadastro)"
  users ||--|| publicProfiles : "nome, perfil, status, faculdade"
  colleges ||--o{ users : "estudante vinculado"
  colleges ||--o{ routes : atende
  routes ||--o{ trips : "rota da viagem"
  buses ||--o{ trips : "ônibus"
  drivers ||--o{ trips : "motorista"
  drivers ||--|| users : "conta do motorista"
  trips ||--o{ confirmations : "uma por estudante"
  trips ||--o{ attendances : "uma por estudante"
  trips ||--o| rollCalls : "uma chamada"
  users ||--o{ confirmations : estudante
  users ||--o{ attendances : estudante
  users ||--o{ documents : "comprovantes (desligados no piloto)"
  colleges ||--o{ notices : "aviso opcional por faculdade"
  users ||--o{ audit : "autor da ação"

  accounts {
    string uid PK
    string userId
    string role
    string status
    string collegeId
    string driverId
  }
  trips {
    string id PK
    string serviceDate
    string direction
    string departureTime
    timestamp boardingDeadlineUtc
    int seatLimit
    string status
    int _confirmed "total mantido com o servidor"
  }
  confirmations {
    string id PK
    string tripId FK
    string studentId FK
    string status
    bool walkIn
    string _collegeId "para a leitura por perfil"
    string _driverId "para a leitura por perfil"
  }
  audit {
    string id PK
    string actorId FK
    string action
    string entity
    string entityId
    string atUtc
    timestamp _updatedAt "hora do servidor"
  }
```

Cada entidade é um documento na coleção de mesmo nome. Os campos que começam com `_` são de controle: `_writer` (aparelho que gravou), `_order`, `_updatedAt` (hora do servidor), `_collegeId`/`_driverId` (escopo para as regras) e `_confirmed` (total de confirmados). A leitura de cada perfil está em [CONTRATO.md](CONTRATO.md), seção 9.

## 5. Decisões técnicas

| Decisão | Motivo |
| --- | --- |
| Flutter + Material 3, Android primeiro | Um código para Android e web; Material 3 com tema próprio. |
| Riverpod (`ChangeNotifierProvider`) e go_router | Um controlador de sessão por app, reconstrução das telas a cada mutação; rotas simples. |
| `TransportRepository` como contrato e `LocalBackend` como implementação | Controlador, autenticação local e Views dependem da interface de domínio. `LocalStore` continua sendo o contrato de persistência, separado do contrato de negócio. |
| Firebase Auth + Firestore (São Paulo), plano Spark | Login gerenciado, tempo real, dados no Brasil e custo zero no piloto. |
| Leitura por perfil nas regras, índice `accounts/{uid}` | Menor privilégio no servidor: o app só recebe o que o perfil pode ler. |
| Total de confirmados com incremento atômico | Lotação conferida pelo servidor sem o estudante ler as confirmações dos outros. |
| Sem documentos pessoais no piloto | Minimização de dados (LGPD) e dispensa o Cloud Storage (plano pago). |
| E-mail do primeiro administrador só nas regras publicadas | O app guarda apenas o hash SHA-256; nada pessoal no repositório. |
| Registro de atividades imutável, com hora do servidor | Rastreabilidade de todos os perfis sem permitir que ninguém reescreva o histórico; a hora vem de `request.time`. |
| Exclusão da conta só depois do servidor confirmar | Evita apagar o acesso e deixar dados pessoais no Firestore; a conta do Auth é o último passo. |

## 6. Dependências

| Pacote | Uso |
| --- | --- |
| `flutter_riverpod`, `go_router` | Estado e navegação |
| `firebase_core`, `firebase_auth`, `cloud_firestore`, `firebase_storage` | Backend na nuvem (Storage só quando os documentos estão ligados) |
| `firebase_analytics`, `firebase_crashlytics`, `firebase_performance` | Instrumentação opcional da nuvem, condicionada à configuração e ao consentimento revogável do usuário |
| `google_sign_in` | Login federado quando o provedor e as credenciais públicas do cliente estão configurados |
| `shared_preferences`, `path_provider` | Armazenamento local |
| `file_picker` | Anexar comprovantes e salvar CSV |
| `intl`, `flutter_localizations` | Datas e textos em pt-BR |
| `crypto` | Hash de senha local e do e-mail do primeiro administrador |

Atualização: `flutter pub outdated` mostra o que há de novo; atualize com `flutter pub upgrade`, rode `flutter analyze`, `flutter test` e os testes das regras, e registre a mudança num commit `chore(deps)`.

## 7. Estrutura de pastas

```text
lib/
  main.dart            escolhe armazenamento e autenticação (local, emulador ou nuvem)
  bootstrap.dart       carregamento, limite de inicialização e recuperação visíveis
  app.dart             rotas, tema e portão de login
  core/                configuração, datas, tema, CSV, telemetria e RetryPolicy
  data/                domínio, estado e adaptadores
    transport_repository.dart contrato consumido pelo controlador e pela UI
    domain_models.dart DTOs de consultas/operações e PasswordPolicy
    firebase/          Firestore, Auth e Storage
  features/            telas por perfil e componentes
test/
  backend_test.dart    regras de negócio e critérios de aceite
  widget_test.dart     telas e fluxos
  firebase_integration_test.dart integração opt-in em navegador/emuladores
  firestore_rules/     regras de segurança contra o Emulator Suite (Node)
docs/                  contrato, arquitetura, checklist, segurança, apresentação
scripts/               cobertura, validação/publicação de release e carga isolada
```

## 8. Validação e limites

O CI calcula a cobertura a partir do LCOV efetivamente produzido, executa regras Firestore/Storage no Emulator Suite e guarda um smoke de carga. O workflow manual de release exige assinatura própria e salva símbolos da ofuscação. Consulte [RELEASE.md](RELEASE.md), [CAPACIDADE.md](CAPACIDADE.md) e [EVIDENCIAS.md](EVIDENCIAS.md). Essas ferramentas não representam evidência de produção por si mesmas.

`BootstrapApp` apresenta carregamento e recuperação se a inicialização falhar, com limite de 45 segundos. Operações do controlador têm limite de 20 segundos. `RetryPolicy` retenta apenas leituras declaradas idempotentes e falhas transitórias: no máximo três tentativas, atraso inicial de 250 ms, crescimento exponencial, jitter e teto de 2 s entre tentativas. Gravações não são repetidas automaticamente; uma falha mantém estado pendente/erro e permite nova ação explícita. O adaptador restaura seu estado de comparação quando a gravação falha, para a nova tentativa não descartar diferenças.

Na criação dos documentos fictícios, `demoFilesPending` é persistido no mesmo lote do catálogo/metadados. Se o upload for interrompido, a próxima abertura retoma somente os arquivos faltantes sem sobrescrever os já presentes. O marcador só é limpo após a conclusão. Isso evita considerar o seed completo só porque os metadados já existem; deve ser exercitado também no APK final.

O checkpoint local desta revisão registrou análise estática sem problemas, build web release concluído e 114 testes Flutter aprovados, com um teste opt-in de integração ignorado. A tentativa de iniciar o harness Chrome/Edge falhou; portanto, não há alegação de integração Dart/Firestore executada. A cobertura final foi 4.134/6.955 linhas (59,44%), conforme o [relatório medido](evidencias/cobertura-2026-12-03.md).
