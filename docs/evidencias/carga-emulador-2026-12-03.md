# Carga executada no emulador

Início: 2026-12-03T23:33:06.281Z. Commit-base: `795cfde3ac413778950b62750a0870a99f29293e` (o teste usa os arquivos atuais do checkout).

| Concorrência | Operações OK/total | Erros | Vazão OK/s | p50 ms | p95 ms | p99 ms | CPU média host |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 10 | 3000/3000 | 0% | 433.984 | 18.896 | 51.588 | 94.787 | 62.965% |
| 50 | 3000/3000 | 0% | 603.933 | 87.394 | 183.005 | 238.487 | 60.066% |
| 100 | 3000/3000 | 0% | 769.209 | 109.165 | 299.835 | 365.725 | 43.119% |

- Emulador local não mede capacidade, quotas, faturamento ou saturação do serviço Cloud Firestore.
- CPU e memória são do computador/gerador; não isolam o processo Java do emulador.
- Não mede rede móvel, OAuth, cold start, ANR ou fluidez do Android.
- Hipóteses do plano são sintéticas e precisam de validação com a instituição.

Invariantes e erros detalhados: [JSON desta execução](carga-emulador-2026-12-03.json). Não houve tráfego de produção.
