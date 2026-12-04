# Checklist da entrega — UniTransporte

Atualização de 03/12/2026. Os itens abaixo distinguem **implementação**, **verificação local** e **evidência externa pendente**. Um teste histórico do APK anterior não valida automaticamente o APK final. Não é uma atribuição de nota.

## Implementação presente

- [x] Três perfis, cadastro pendente, aprovação/rejeição, documentos quando habilitados, confirmação por trecho, chamada e frequência/CSV.
- [x] Domínio fora da UI, adaptadores de persistência/autenticação/documentos e injeção de dependências.
- [x] Diagramas de classes, camadas, estados e modelo de dados em `ARQUITETURA.md`; guia por perfil no app.
- [x] Regras por UID/perfil, leituras filtradas, lotação/prazo e bloqueio com chamada aberta no servidor.
- [x] IDs canônicos de confirmação/presença/chamada e migração para formato 3.
- [x] Storage por titular/admin, sem permitir trocar comprovante aprovado nem acessar arquivo de outro titular.
- [x] Auditoria imutável, ator autenticado e timestamp oficial do servidor.
- [x] Termo, consentimento e fluxos de exclusão; verificar limites e referências históricas em `SEGURANCA.md`.
- [x] Instrumentação opcional da nuvem com consentimento/revogação; isso ainda não comprova métricas reais.
- [x] Pipeline de cobertura medida e resumo LCOV, sem meta percentual inventada.
- [x] Pipeline de regras Firestore/Storage e smoke de carga em emuladores.
- [x] Pipeline manual de release com assinatura própria via secrets, ofuscação, símbolos, hashes e publicação opcional.
- [x] Release sem credenciais é recusada pelo Gradle; não há fallback debug.

## Verificações executadas nesta revisão

- [x] 52/52 testes Node de Firestore/Storage aprovados localmente, com casos permitidos e negados.
- [x] Quatro testes Node das ferramentas de cobertura/configuração de release aprovados.
- [x] Carga ampliada: 100 usuários fictícios, oito viagens, dez ciclos, níveis 10/50/100 concorrentes; 9.000/9.000 operações, zero falhas e contadores finais zero. Relatório original em `evidencias/`.
- [x] Verificação local: `flutter analyze` sem problemas, formatação sem alterações e 114 testes Flutter aprovados, um opt-in ignorado. Cobertura medida: 4.134/6.955 linhas (59,44%), em [evidencias/cobertura-2026-12-03.md](evidencias/cobertura-2026-12-03.md).
- [ ] Confirmar que a execução Actions do commit publicado está verde; a configuração do workflow não é uma execução.

## Antes de apresentar

- [ ] Atualizar o pré-projeto com as alterações justificadas e conferir as diretrizes oficiais da turma (tempo, formato e participação).
- [ ] Configurar secrets da assinatura e gerar APK final; verificar hash, versão e commit conforme `RELEASE.md`.
- [ ] Instalar o APK final no mesmo aparelho/projetor e ensaiar o roteiro completo, inclusive restauração dos dados e chamada da volta.
- [ ] Conferir a migração do banco antigo como admin antes de misturar clientes de versões anteriores.
- [ ] Demonstrar persistência/tempo real no Firebase separado do APK local; o modo offline de demonstração guarda dados por aparelho.
- [ ] Rodar TalkBack, fonte ampliada, teclado/seletor de arquivos e quatro estados de interface no Android final.
- [ ] Testar modo avião → alterações → reconexão e indicação de cache/pendência no build Firebase.
- [ ] Validar Google/e-mail verificado no projeto real com a assinatura final e as regras publicadas.
- [ ] Cada integrante explicar domínio, persistência, DER e sua contribuição sem depender do roteiro.

## Evidências que não podem ser simuladas

- [ ] Janela documentada com pelo menos cinco testadores externos e número/duração de sessões.
- [ ] Capturas reais Crashlytics, Analytics e Performance, incluindo os dois traces e o período/amostragem.
- [ ] Relatórios reais de crash/ANR, tempo de inicialização e quadros lentos/congelados, comparados às metas fornecidas pelo professor.
- [ ] Capacidade homologada em ambiente autorizado: percentis, erros, leituras/escritas, custo e saturação; a carga local não valida isso.
- [ ] Assinatura própria/ofuscação comprovadas no artefato publicado, com símbolos guardados para diagnóstico.
- [ ] Logs reais de integração do adaptador Dart com Firestore; testes de regras Node e testes com fakes não substituem isso.

## Limitações operacionais

Conflitos globais de agenda entre administradores, contenção do contador de viagem, fanout de listeners, retenção, portabilidade, backups, App Check/MFA e resposta a incidentes precisam de avaliação antes de ampliar o piloto. Não são resolvidos por renomear pastas ou marcar um checklist. GPS, push, QR Code e pagamento continuam recursos futuros, sem prioridade sobre as evidências da disciplina.
