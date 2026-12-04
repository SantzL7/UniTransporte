# Carga executada no emulador

Início: 2026-12-04T00:31:22.253Z. Commit-base: `6ad362e4517c3dcb89492f35cbcb7c3a6e8aee7b` (o teste usa os arquivos atuais do checkout).

| Concorrência | Operações OK/total | Erros | Vazão OK/s | p50 ms | p95 ms | p99 ms | CPU média host |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 10 | 3000/3000 | 0% | 492.747 | 17.348 | 41.754 | 77.283 | 46.086% |
| 50 | 3000/3000 | 0% | 696.278 | 75.359 | 156.852 | 209.138 | 49.846% |
| 100 | 3000/3000 | 0% | 872.747 | 91.972 | 261.699 | 333.908 | 34.856% |

- Emulador local não mede capacidade, quotas, faturamento ou saturação do serviço Cloud Firestore.
- CPU e memória são do computador/gerador; não isolam o processo Java do emulador.
- Não mede rede móvel, OAuth, cold start, ANR ou fluidez do Android.
- Hipóteses do plano são sintéticas e precisam de validação com a instituição.

Invariantes e erros detalhados: [JSON desta execução](carga-emulador-2026-12-03.json). Não houve tráfego de produção.

Cliente de teste: Firebase JS 11.10.0, rules-unit-testing 4.0.1 e gRPC 1.13.6 (override de segurança). O commit indicado é a base do checkout; a alteração de dependência ainda não estava commitada durante o ensaio.
