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
    backend["LocalBackend<br/>regras de negócio e permissões"]
    models["models.dart<br/>entidades e estados"]
  end

  subgraph PORTS["Serviços abstratos"]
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

  subgraph CLOUD["Firebase (unitransporte-piloto, São Paulo)"]
    fa[("Auth")]
    fs[("Firestore + firestore.rules")]
  end

  UI --> controller
  controller --> backend
  backend --> models
  backend --> store & docs & clock
  controller --> authgw
  store --> prefs & firestore
  docs --> files
  authgw --> fbauth
  firestore --> fs
  fbauth --> fa
```

- As telas leem o estado pelo `AppController` e pedem mudanças por ele. Nenhuma tela grava dados diretamente.
- As regras de negócio (prazo, lotação, chamada, transições de estado) ficam no `LocalBackend`, fora dos widgets. No Firebase, as mais sensíveis são repetidas em `firestore.rules`, conferidas pelo servidor.
- **Trocar a fonte de dados não muda as telas:** o `main.dart` escolhe `PrefsStore` (local) ou `FirestoreStore` (Firebase) e o `AuthGateway` correspondente. Os testes usam `MemoryStore` e `FixedClock`.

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

  AppController --> LocalBackend
  AppController --> AuthGateway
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
| Regras no `LocalBackend`, atrás de `LocalStore` | As regras são testadas sem Flutter nem rede, e a mesma interface serve para o armazenamento local e para o Firestore. |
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
| `shared_preferences`, `path_provider` | Armazenamento local |
| `file_picker` | Anexar comprovantes e salvar CSV |
| `intl`, `flutter_localizations` | Datas e textos em pt-BR |
| `crypto` | Hash de senha local e do e-mail do primeiro administrador |

Atualização: `flutter pub outdated` mostra o que há de novo; atualize com `flutter pub upgrade`, rode `flutter analyze`, `flutter test` e os testes das regras, e registre a mudança num commit `chore(deps)`.

## 7. Estrutura de pastas

```text
lib/
  main.dart            escolhe armazenamento e autenticação (local, emulador ou nuvem)
  app.dart             rotas, tema e portão de login
  core/                configuração (--dart-define), datas, tema, CSV
  data/                domínio, estado e adaptadores
    firebase/          Firestore, Auth e Storage
  features/            telas por perfil e componentes
test/
  backend_test.dart    regras de negócio e critérios de aceite
  widget_test.dart     telas e fluxos
  firestore_rules/     regras de segurança contra o Emulator Suite (Node)
docs/                  contrato, arquitetura, checklist, segurança, apresentação
```
