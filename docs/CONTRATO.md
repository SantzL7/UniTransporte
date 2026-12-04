# Contrato de dados e operações — UniTransporte

O app usa um **backend local em Dart** (`lib/data/backend.dart`, classe `LocalBackend`). A interface não altera dados diretamente: toda leitura sensível e toda mutação passa por uma operação do backend, que valida autenticação, perfil, status da conta, vínculo com faculdade ou viagem, prazo e transição de estado. A persistência fica em `SharedPreferences` (`lib/data/store.dart`), e os testes usam `MemoryStore` e `FixedClock`.

O contrato é expresso por `TransportRepository` (`lib/data/transport_repository.dart`), implementado por `LocalBackend` e consumido por Provider, controlador, autenticação local e Views. Os DTOs ficam em `domain_models.dart`, sem depender da implementação concreta. Um serviço de domínio remoto deve implementar esse mesmo contrato; a escolha de armazenamento local/Firestore continua separada em `LocalStore`.

## 1. Entidades

| Entidade | Chave | Campos principais | Relacionamentos |
| --- | --- | --- | --- |
| `UserAccount` | `id` | nome, e-mail (único, minúsculo), telefone, `passwordSalt`/`passwordHash` (SHA-256), `role`, `status`, `rejectionReason`, `reviewedBy`, `reviewedAtUtc` | `collegeId` → College (estudante); `driverId` → Driver (motorista) |
| `StudentDocument` | `id` | `type` (identity, enrollment, residence), arquivo, MIME, tamanho (≤ 2 MB), conteúdo, `status`, `reviewNote` | `ownerId` → UserAccount |
| `College` | `id` | nome, cidade, `active` | — |
| `Bus` | `id` | placa, modelo, capacidade, `active` | — |
| `Driver` | `id` | nome, telefone, CNH, `active` | `userId` → UserAccount |
| `BusRoute` | `id` | nome, origem, destino, `stops[]` (`Stop`: id, nome, ordem, horário), `active` | `collegeId` → College |
| `Trip` | `id` | `serviceDate` (AAAA-MM-DD, Bahia), `direction` (outbound = ida, inbound = volta), `departureTime`, `boardingDeadlineUtc`, `seatLimit`, `status`, observações | `routeId`, `collegeId`, `busId`, `driverId` |
| `Confirmation` | `id`; **única por (`tripId`, `studentId`)** | `status`, `createdAtUtc`, `updatedAtUtc`, `cancelledAtUtc` | Trip, UserAccount |
| `Attendance` | `id`; **única por (`tripId`, `studentId`)** | `status`, `updatedBy`, `updatedAtUtc`, `note` (motivo de correção) | Trip, UserAccount |
| `RollCall` | `id`; única por `tripId` | `status`, `openedBy/At`, `closedBy/At` | Trip |
| `Notice` | `id` | título, texto, `audience`, `active`, `publishedAtUtc` | `authorId`, `collegeId` opcional |
| `AuditEntry` | `id` | autor (`actorId`, `actorName`), `action`, `entity`, `entityId`, `atUtc`, `details` | — |

Cada trecho (ida ou volta) é uma `Trip` própria, com prazo, motorista e ônibus independentes. Confirmação (intenção de embarque) e presença (resultado da chamada) ficam em registros separados, com estados independentes.

Nenhuma entidade é apagada: desativar (`active = false`) ou cancelar (`TripStatus.cancelled`) mantém o histórico.

## 2. Estados

| Máquina | Estados | Transições |
| --- | --- | --- |
| Conta (`AccountStatus`) | `pending`, `approved`, `rejected` | cadastro → pending; admin: pending → approved / rejected (com motivo); titular reenvia: rejected → pending |
| Viagem (`TripStatus`) | `scheduled`, `cancelled`, `completed` | admin cancela: scheduled → cancelled (com motivo, auditado); motorista encerra a chamada: scheduled → completed |
| Confirmação | `confirmed`, `cancelled` | estudante alterna livremente **antes** de `boardingDeadlineUtc` |
| Presença | `notChecked` (sem registro), `present`, `absent` | motorista atribuído, com chamada aberta; depois do fechamento, só o admin corrige (com motivo, auditado) |
| Chamada (`RollCallStatus`) | `notStarted`, `open`, `closed` | motorista abre; fecha somente sem pendentes; fechada não reabre pelo fluxo normal |

## 3. Regras de tempo

- No modo local, `Clock.nowUtc()` é o relógio injetado do aparelho/teste. No Firebase, as regras conferem o prazo com `request.time`; `_updatedAt` é um timestamp do servidor. O horário declarado do evento pode ser anterior em uma operação offline e não substitui a hora oficial de recebimento. A interface exibe **America/Bahia (UTC−3)** — veja `lib/core/format.dart`.
- A janela vale enquanto `now < boardingDeadlineUtc`. **No instante exato do limite ela já está encerrada.**

## 4. Operações

Toda operação recebe o `id` do usuário autenticado, que no backend remoto vem do token de autenticação e nunca do payload. Erros são `AppException(message, code)`.

| Operação | Quem pode | Entrada | Saída | Validações / erros |
| --- | --- | --- | --- | --- |
| `authenticate` | público | e-mail, senha | `UserAccount` | `auth` (mensagem genérica) |
| `registerStudent` | público | nome, e-mail, telefone, senha, `collegeId`, documentos | estudante `pending` | `validation`, `email-in-use`, `missing-document` |
| `updateStudentRegistration` | titular pendente ou rejeitado | nome, telefone, faculdade, documentos novos | — | `forbidden` se aprovado; rejected → pending |
| `documentsFor` / `documentContent` | titular ou admin | `studentId` / `documentId` | metadados / bytes do arquivo (assíncrono) | `forbidden`, `not-found` |
| `pendingStudents`, `reviewedStudents` | admin | — | lista | `forbidden` |
| `reviewStudent` | admin | `studentId`, `approve`, `reason`, decisões por documento | conta revisada | `invalid-state` se não pendente; `validation` se rejeitar sem motivo (≥ 5 caracteres). Grava autor, horário e auditoria |
| `eligibleTrips` | estudante aprovado | — | viagens `scheduled` da faculdade do estudante cujo ônibus ainda não partiu | `account-pending`, `forbidden` |
| `confirmTrip` | estudante aprovado da faculdade | `tripId` | `Confirmation` | `trip-cancelled`, `forbidden`, `deadline`, `capacity`, `roll-call-open`. Idempotente: repetir devolve o mesmo registro |
| `cancelConfirmation` | estudante aprovado | `tripId` | `Confirmation?` | `trip-cancelled`, `deadline`, `roll-call-open`. Idempotente. Não afeta o outro trecho |
| `studentHistory` | titular ou admin | `studentId` | confirmações + presença + nome da rota | `forbidden` |
| `tripInfo` | estudante aprovado da faculdade da viagem, motorista da viagem, admin | `tripId` | `TripInfo`: viagem, rota, ônibus, faculdade, motorista (contato), confirmados, chamada | `forbidden` |
| `studentTripStatus` | o próprio estudante, o motorista da viagem, admin | `tripId`, `studentId` | confirmação + presença do estudante naquela viagem | `forbidden` |
| `tripDriverContact` | mesmas regras de `tripInfo` | `tripId` | `Driver` (nome, telefone) | `forbidden` |
| `adminCatalog` | admin | — | `AdminCatalog`: faculdades, ônibus, motoristas, rotas, viagens, usuários, avisos | `forbidden` |
| `publicColleges` | público | — | faculdades ativas (para o cadastro) | — |
| `ownCollege`, `ownDriverProfile` | o próprio usuário | — | faculdade vinculada / ficha do motorista | — |
| `noticeAuthorNames` | qualquer usuário | — | nomes dos autores dos avisos visíveis a ele | — |
| `demoAccounts` | público, só em modo demonstração | — | contas fictícias em debug local ou `DEMO_MODE=true`, inclusive release de demonstração; ausentes no piloto | — |
| `driverTrips` | motorista ativo | — | viagens atribuídas | `forbidden` |
| `boardingList` | motorista da viagem | `tripId` | confirmados + status de presença | `forbidden` |
| `openRollCall` | motorista da viagem | `tripId` | `RollCall` | `forbidden`, `trip-cancelled`, `roll-call-closed`, `roll-call-window` (só no dia da viagem, America/Bahia) |
| `markAttendance` | motorista da viagem, chamada aberta | `tripId`, `studentId`, `present`/`absent` | — | `roll-call-closed`, `not-confirmed`, `trip-cancelled` |
| `walkInCandidates` | motorista da viagem, chamada aberta | `tripId` | id e nome dos estudantes aprovados da faculdade que não estão na lista | `forbidden`, `roll-call-closed` |
| `addWalkIn` / `removeWalkIn` | motorista da viagem, chamada aberta | `tripId`, `studentId` | — | `forbidden` (outra faculdade ou não aprovado), `capacity`, `invalid-state`. Cria a `Confirmation` com `walkIn: true` e a presença `present`; remover só vale para inclusões `walkIn` |
| `closeRollCall` | motorista da viagem | `tripId` | — | `pending-attendance` (lista os nomes pendentes) |
| `adminCorrectAttendance` | admin | `tripId`, `studentId`, status, motivo | — | `validation`; auditado |
| `saveCollege`, `saveBus`, `createDriver`, `saveDriver`, `saveRoute`, `saveTrip` | admin | dados da entidade | entidade | `validation`, `not-found`; auditado. `saveTrip` também recusa data passada, prazo já vencido e limite abaixo dos confirmados, e gera `conflict` quando o motorista ou o ônibus já têm outra saída a menos de 90 minutos no mesmo dia. Mudar data, horário ou rota de uma viagem com confirmados gera aviso para a faculdade |
| `cancelTrip` | admin | `tripId`, motivo | `Trip` cancelada | `invalid-state`; auditado; bloqueia confirmação, cancelamento e chamada; avisa os confirmados com o motivo |
| `repeatTrip` | admin | `tripId`, período (até 120 dias), dias da semana (1 = seg ... 7 = dom) | `TripRepeatResult`: viagens criadas e datas puladas, com o motivo | `validation`, `forbidden`; auditado; pula datas com conflito, prazo vencido ou com a mesma rota e sentido já programados |
| `publishNotice`, `updateNotice` | admin | título, texto, público, faculdade opcional | `Notice` | `validation`; auditado |
| `noticesFor` | qualquer usuário | — | avisos ativos para o perfil e a faculdade | — |
| `dashboardStats`, `tripReport`, `auditEntries` | admin | — / `tripId` | indicadores, frequência, auditoria | `forbidden` |
| `studentFrequency` | admin | período (`fromDate`, `toDate`), `collegeId` opcional | `StudentFrequencyRow` por estudante aprovado: confirmadas, presenças, faltas após confirmar, sem conferência, embarques sem confirmação e % de faltas | `forbidden`, `validation`; viagens canceladas não contam |
| `changePassword` | o próprio usuário | senha atual, nova senha (≥ 6) | — | `auth` (senha atual incorreta), `validation`. No Firebase, a troca é pelo Auth, com reautenticação |

### Exemplo fictício: confirmar a volta

```text
confirmTrip(studentId: "user-maria", tripId: "trip-aurora-volta-hoje")
→ Confirmation { id: "conf-maria-volta", status: confirmed, ... }

// após o limite:
→ AppException(code: "deadline", "O prazo de confirmação deste trecho foi encerrado.")
```

Em confirmações e chamada, uma viagem `cancelled` gera `trip-cancelled`. Uma viagem `completed` gera `trip-completed` nas ações do estudante e `roll-call-closed` nas ações do motorista.

Toda leitura que recebe o id de **outra** pessoa ou entidade exige também `requesterId` e valida o vínculo. As buscas internas (`_userById`, `_confirmationFor`, `_attendanceFor`, `_rollCallFor`, `_confirmedCount`) são privadas do backend. A chamada e o total de confirmados chegam às telas por `tripInfo`.

## 5. Unicidade e concorrência

No modo local, cada mutação procura e altera o registro sem `await` no meio; o teste de concorrência local cobre essa implementação, não dois aparelhos. No Firestore, confirmação e presença usam ID canônico `"{tripId}_{studentId}"`, e chamada usa o ID da viagem. O lote grava a mudança da confirmação junto do incremento atômico do contador; as regras conferem identidade, delta e lotação. Isso é uma escrita atômica em lote, não uma transação com leitura e retentativa do SDK. O formato salvo versão 3 normaliza os IDs legados; administradores devem migrar os dados antes de outros clientes antigos voltarem ao piloto.

## 6. Tratamento de erros no cliente

As telas mostram `AppException.message` e os estados de operação do controlador. Mutações aguardam persistência, têm limite de 20 s e bloqueiam envio duplicado; falhas não devem produzir confirmação visual de sucesso remoto. Na inicialização, `BootstrapApp` informa andamento/erro e oferece nova tentativa. `RetryPolicy` retenta apenas leituras idempotentes transitórias, com backoff exponencial e jitter, até três tentativas. Gravações não são repetidas automaticamente. O bloqueio visual de ações fora da janela complementa a validação do domínio e do servidor.

## 7. Documentos e credenciais

- Os documentos são lidos apenas por `documentsFor`/`documentContent`, que liberam só o titular e o administrador.
- O estado principal guarda só os **metadados** dos documentos. O conteúdo fica em `DocumentStore` (`lib/data/document_store.dart`): um arquivo por documento na pasta privada do app (Android, Windows, Linux, macOS) ou uma chave por documento no navegador. No navegador o limite é de cerca de 5 MB por origem, o que serve para demonstração. Em produção, o destino é um bucket privado.

## 8. Versão do formato salvo

`AppData.schemaVersion` = 3. Ao carregar dados antigos, `loadOrSeed` e os adaptadores migram o formato. A migração da versão 1:
1. corrige os prazos gravados com o fuso do aparelho (`fixLegacyBahiaInstant`);
2. move o conteúdo dos documentos, antes embutido no JSON, para o `DocumentStore`;
3. regrava o estado no formato novo.
- Os dados de demonstração (`lib/data/seed.dart`) são fictícios. As senhas de demonstração existem só para o ambiente local.
- O primeiro administrador vem do seed (`user-admin`). Em produção, ele deve ser criado por um procedimento privilegiado, como um script com credencial de serviço, nunca pelo cadastro público.

## 9. Implementação com Firebase (`BACKEND=firebase`)

| Peça | Implementação | Arquivo |
| --- | --- | --- |
| Identidade | Firebase Auth. `accounts/{uid}` vincula o usuário ao perfil. `reloadFromStore` faz consultas por perfil, não carrega o banco inteiro para estudantes/motoristas. Ao sair, volta ao catálogo público. Sessão persistente no Android e na web cloud; só a web com emuladores usa sessão em memória. Contas de motorista usam instância secundária para preservar a sessão administrativa. | `lib/data/firebase/firebase_auth_gateway.dart` |
| Banco | Cloud Firestore. Cada entidade do `AppData` é um documento em `{coleção}/{id}`, com `_order`, `_writer` e `_updatedAt` para a sincronização. `meta/estado` guarda a versão do formato. Grava só as diferenças, em lotes de até 450 operações. `passwordSalt` e `passwordHash` são gravados vazios. | `lib/data/firebase/firestore_store.dart` |
| Tempo real | Um listener por coleção. Uma alteração de outro aparelho recompõe o estado, `LocalBackend.changes` emite e as telas são reconstruídas. | idem |
| Documentos | Cloud Storage em `documentos/{id}`, até 2 MB. | `lib/data/firebase/storage_document_store.dart` |
| Regras | Firestore: catálogo público; demais consultas e mutações por UID/perfil/vínculo. Auditoria imutável, confirmação canônica, prazo/lotação e chamada conferidos nas regras. Storage: metadado persistido vincula arquivo ao titular; acesso de titular/admin e bloqueio de alteração do comprovante já aprovado. | `firestore.rules`, `storage.rules` |

Fluxo de cadastro: `registerStudent(dryRun: true)` valida → o Auth cria a credencial → o app entra com ela → `registerStudent` grava. Se a gravação falhar, a credencial é descartada. O motorista segue o mesmo fluxo com `createDriver(dryRun: true)`.

Erros: as falhas do Auth viram `AppException` (`auth`, `email-in-use`, `validation`, `unavailable`). As falhas de gravação no Firestore ou no Storage chegam por `LocalBackend.persistErrors` e aparecem num `SnackBar` em qualquer tela.

Leitura por perfil (piloto): o app pede ao servidor só o que o perfil pode ler, e as regras recusam qualquer outra consulta.

| Coleção | Estudante aprovado | Motorista | Administração |
| --- | --- | --- | --- |
| `users` | só o próprio | só o próprio | todos |
| `publicProfiles` (nome, perfil, status, faculdade) | equipe e o próprio | todos | todos |
| `trips` | `collegeId` = a sua | `driverId` = o seu | todas |
| `confirmations`, `attendances` | `studentId` = o seu | `_driverId` = o seu | todas |
| `rollCalls` | `_collegeId` = a sua | `_driverId` = o seu | todas |
| `colleges`, `routes`, `buses`, `drivers`, `notices` | sim | sim | sim |
| `audit` | não | não | sim |

`accounts/{uid}` (perfil, status, faculdade, motorista) é o índice das regras. Confirmação de estudante exige faculdade certa, viagem programada, `request.time` antes de `boardingDeadlineUtc` e o total `trips/{id}._confirmed` ajustado de 1 em 1 no mesmo lote, sem passar de `seatLimit`.

Limitações conhecidas, que são os próximos passos:

1. Conflitos globais de motorista/ônibus entre documentos continuam exigindo uma operação de servidor ou estratégia transacional; a validação local não impede duas administrações publicarem agendas conflitantes ao mesmo tempo.
2. A chamada e o bloqueio da confirmação com chamada aberta são conferidos também pelas regras versionadas. O total de confirmados usa incremento atômico; outras edições concorrentes ainda podem disputar o mesmo documento.
3. Carga de emulador não comprova escalabilidade do piloto. O contador de uma viagem é um ponto de contenção conhecido; veja [CAPACIDADE.md](CAPACIDADE.md).
