# Capacidade e carga reproduzível

Este plano separa **hipóteses de dimensionamento**, **resultados executados** e **medidas ainda necessárias na nuvem**. Os números de usuários abaixo não vieram da prefeitura nem da faculdade; são um cenário sintético a validar com a instituição. As metas internas não substituem as metas da disciplina quando o professor fornecer a tabela completa.

## Hipóteses e calendário

O fluxo tem dois momentos de maior procura em dias letivos: antes do prazo da ida e antes do prazo da volta. Início de semestre, retorno de feriado e mudanças no horário podem concentrar confirmações. Não há série histórica disponível neste repositório que permita estimar um fator de pico real.

Para exercitar o sistema, adota-se provisoriamente `U=400` estudantes, dois trechos por dia e oito viagens distribuídas por faculdades/ônibus. O teste usa usuários fictícios e mede 10, 50 e 100 requisições concorrentes na execução ampliada (e 5, 20 e 40 no smoke do CI). O último nível representa um cenário de estresse de 25% dos 400 usuários ao mesmo tempo, não uma previsão observada. O fator de pico de 10×, em relação a dez concorrentes, foi escolhido para testar margem e precisa de validação no piloto.

| Quantidade | Fórmula para o cenário | Estimativa sintética |
| --- | --- | ---: |
| Confirmações diárias | `2 × U` | 800 |
| Cancelamentos (hipótese de 20%) | `0,2 × 2 × U` | 160 |
| Gravações de confirmação/cancelamento | `3 × (800 + 160)`; registro, contador e auditoria | 2.880 documentos |
| Entrada e saída, uma sessão/dia | `2 × U` em auditoria | 800 documentos |
| Total parcial de escrita | Soma anterior; exclui administração, cadastros e chamadas | 3.680 documentos/dia |
| Leituras iniciais de viagens | `U × 8`; sem reconexões e demais coleções | 3.200 documentos |
| Pico de confirmação | 100 ações em uma janela hipotética de 10 s | 10 ações/s e 30 documentos escritos/s |

A cota gratuita documentada é de 50.000 leituras e 20.000 escritas por dia. A estimativa parcial de escrita cabe nessa referência; ela **não prova** que o projeto inteiro cabe na cota. As regras também podem causar leituras faturáveis e os listeners cobram novas leituras quando documentos mudam. Fontes: [cotas](https://firebase.google.com/docs/firestore/quotas), [cobrança e listeners](https://firebase.google.com/docs/firestore/pricing).

Um pior caso ilustra o risco: se 400 clientes escutarem todas as viagens da mesma faculdade e 800 confirmações alterarem o contador de uma viagem observada por todos, podem ocorrer `400 × 800 = 320.000` entregas de documentos, além das consultas iniciais. Portanto, antes de ampliar o piloto, medir leituras no console e reduzir o conjunto/tempo dos listeners. Não afirmar que "Firebase escala sozinho" ou que o plano gratuito suporta 400 pessoas com esse padrão.

## Modelo, contenção e degradação

Os identificadores de confirmação são derivados de viagem e titular, impedindo duplicatas; não são contadores sequenciais globais. Auditoria usa identificadores únicos. `_confirmed` é atualizado atomicamente por viagem para preservar lotação. Esse documento compartilhado é um **ponto de contenção conhecido**, não um problema considerado resolvido pelo teste local. Separar por viagens reduz o escopo, mas não elimina a disputa numa viagem popular.

Em uma implantação maior, avaliar reserva de vagas no servidor, limites de escrita por viagem e consultas curtas com cancelamento dos listeners ao sair. Transações/IDs determinísticos devem preservar a regra de uma confirmação por pessoa. Referência: [boas práticas de Firestore](https://firebase.google.com/docs/firestore/best-practices).

Degradação proposta para a operação: priorizar confirmação e chamada, adiar exportações/relatórios, informar a falha e manter a indicação de pendência sem anunciar sucesso remoto. Em indisponibilidade prolongada, a administração usa uma lista de contingência conferida manualmente e reconcilia depois. Esse procedimento precisa de ensaio com a equipe; não é um serviço automático implementado. Não desativar regras de segurança para contornar carga.

## Execução local isolada

Pré-requisitos: Node 22, Java 21 e Firebase CLI 14.9.0. Os testes usam apenas dados fictícios, projeto fixo `demo-unitransporte-load` e Firestore em `127.0.0.1:8080`; o script recusa outro host/projeto e não recebe credenciais de produção.

```powershell
npm ci --prefix test/firestore_rules
npm install --global firebase-tools@14.9.0
firebase emulators:exec --project demo-unitransporte --only firestore "node scripts/load-test.mjs --users=100 --concurrency=10,50,100 --cycles=10"
```

Cada pessoa executa leitura da viagem, confirmação e cancelamento; cada mutação é um lote de confirmação, contador e auditoria, com regras ativas. A conexão é aquecida antes de medir; seed e conferência das invariantes ficam fora do intervalo medido. Aumente `cycles` até 30 para prolongar a execução. O script limita usuários a 200 e não faz retentativas ocultas: qualquer erro aparece na taxa de falha.

Saídas reais: `reports/load/latest.json` e `latest.md`, com erros, vazão, p50/p95/p99/máximo, CPU média do host, memória, ambiente, parâmetros e contadores finais. O processo retorna erro se qualquer operação falhar ou se o contador final não voltar a zero. Como hipótese inicial de experiência, usar p95 abaixo de 1 s e erro abaixo de 1%, sem tratar isso como meta confirmada do professor. A integridade exige zero inconsistência.

## Limites da evidência

Os relatórios versionados em [evidencias](evidencias/) são somente de execuções realmente realizadas. O CI repete um smoke e guarda o resultado próprio como artefato, sem substituir o relatório local por números inventados.

Em 03/12/2026 foi executado o cenário ampliado com as dependências de teste corrigidas: 100 usuários fictícios, oito viagens e dez ciclos por pessoa, nos níveis 10/50/100. Foram **9.000 operações bem-sucedidas de 9.000**, zero erros e contadores finais zero em todos os níveis. p95: **41,754 / 156,852 / 261,699 ms**, respectivamente. Os valores completos, incluindo CPU e memória do host, estão no [JSON original](evidencias/carga-emulador-2026-12-03.json) e na [tabela](evidencias/carga-emulador-2026-12-03.md). É uma execução curta de referência local, sem afirmar sustentação desse volume por horas ou em produção.

O emulador não reproduz faturamento, quotas, latência de internet móvel, OAuth, cache Flutter, ANR, inicialização ou capacidade do Firestore na nuvem. A CPU medida é do computador inteiro e não permite concluir saturação do servidor. Para validar a capacidade do piloto, ainda é necessário um ambiente de homologação autorizado, monitorar CPU/memória do gerador e serviços, ampliar duração/concorrência, registrar erros e percentis e comparar as leituras/escritas reais com as cotas. Nunca executar carga no projeto dos alunos sem autorização e limites de custo.
