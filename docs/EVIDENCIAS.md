# Evidências para a Parte II

Código instrumentado e um pipeline configurado não comprovam resultados de uso real. Este documento diz como reproduzir verificações e o que ainda precisa ser coletado. Não há lista de testadores fictícios nem capturas de um console não acessado.

## Verificações reproduzíveis

| Evidência | Como obter | Registro |
| --- | --- | --- |
| Análise estática e formatação | `flutter analyze`; `dart format --output=none --set-exit-if-changed lib test` | Log da execução Actions do commit apresentado |
| Unidade e widget | `flutter test --coverage` | Log, `coverage/lcov.info` e resumo calculado por `node scripts/coverage-summary.mjs` |
| Regras Firestore/Storage | `firebase emulators:exec --project demo-unitransporte --only auth,firestore,storage "node scripts/emulator-checks.mjs"` | `reports/regras.tap` e artefato Actions |
| Carga sintética | Comando ampliado de [CAPACIDADE.md](CAPACIDADE.md) | JSON e tabela com percentis/erros, parâmetros e limites |
| Release | Workflow manual de [RELEASE.md](RELEASE.md) | Assinatura verificada, SHA-256, commit, APK/AAB e símbolos |

O resumo LCOV mede linhas exercitadas, sem criar uma meta de cobertura que não está explicitada no documento fornecido. Testes Node de regras não contam como integração automatizada do adaptador Dart/Firestore. A aprovação das regras também não valida os formulários ou a rede de um aparelho real.

## Janela com pelo menos cinco testadores externos — pendente

Distribuir o APK final para cinco pessoas de fora da equipe, com consentimento para a coleta opcional. Registrar em um arquivo privado: identificador pseudônimo, modelo/Android, versão e hash do APK, início/fim da janela, fluxos executados e defeitos observados. Evitar nomes, e-mails, documentos pessoais ou capturas de cadastros reais no Git. Obter autorização antes de compartilhar qualquer relato individual.

Cada testador deve exercitar: entrada/saída e recuperação, cadastro e aprovação, confirmação/cancelamento por trecho, chamada e histórico, falha de rede, fechar/reabrir, modo avião/reconectar, fonte ampliada e TalkBack. Reunir quantidade de sessões e duração: "cinco pessoas receberam o arquivo" não prova uma janela de teste concluída.

## Observabilidade no projeto real — comprovação pendente

O piloto precisa de configuração Firebase Android correspondente ao aplicativo, `TELEMETRY=true` e aceite opcional por usuário. A coleta começa desativada e pode ser revogada no Perfil. Não enviar telefone, e-mail, documentos ou conteúdo de comprovantes como parâmetros de Analytics, traces ou logs de erro.

Depois de testar a instrumentação, verificar no console os eventos e os traces `persist_changes` e `refresh_data`, com versão, período, número de amostras e percentis. Capturar métricas de crashes/sessões sem falhas, ANR, inicialização e quadros lentos/congelados. Um teste controlado de Crashlytics deve ser feito apenas em um build de homologação, nunca durante a apresentação. Reiniciar o app e confirmar o recebimento no console; preservar o APK e os símbolos correspondentes.

Ainda não foi coletado aqui: relatório de cinco testadores, dashboard Crashlytics/Analytics/Performance, taxa de ANR, inicialização de aparelho real e fluidez. Não preencher esses campos com números de emulador ou resultados presumidos. Se as metas quantitativas da Seção 6 não estiverem no material disponível, pedir a tabela ao professor antes de afirmar que foram atingidas.

## Demonstração e arguição

Usar o mesmo commit no código exibido, nos diagramas e no APK. O roteiro de [APRESENTACAO.md](APRESENTACAO.md) sugere 6–8 minutos; confirmar o tempo nas diretrizes oficiais da turma. Ter o APK offline para contingência e o piloto/cloud separado para provar persistência e autorização no servidor. A demonstração local sozinha não comprova Firebase.

Cada integrante deve explicar sua contribuição e executar uma operação de ponta a ponta: View → controlador → domínio → adaptador → regra do servidor → armazenamento. Preparar respostas sobre estados finais, lotação/concorrência, IDs canônicos, cache/pendência, falha de gravação, consentimento/revogação, exclusão e símbolos de release. Não declarar autoria ou evidência que não consiga sustentar. O enunciado fornecido impõe restrições ao uso de IA em backend e modelagem; a equipe deve resolver esse ponto com o professor de forma transparente antes da avaliação.

## Arquivos da entrega

Incluir diagramas renderizados/legíveis, guia de uso, pré-projeto atualizado com alterações justificadas, README, relatórios reais e links para Actions/Release. Mostrar os resultados ruins também: explicar correção ou limitação é mais verificável do que um checklist integralmente marcado sem provas. Manter credenciais, keystore, dados de alunos e lista nominal de testadores fora da entrega pública.
