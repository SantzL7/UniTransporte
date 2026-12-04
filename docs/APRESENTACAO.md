# Roteiro de apresentação — UniTransporte

Sugestão de 6–8 minutos, sujeita às diretrizes do professor. Apresente o mesmo commit do APK instalado e dos diagramas. **Não use o link antigo `v1.0.0-demo` para demonstrar recursos que só existem no código posterior.** Gere/instale a nova release pelo procedimento de [RELEASE.md](RELEASE.md). Na ausência de assinatura/configuração, informe exatamente qual build está sendo demonstrado.

## Preparação

1. Instale e abra o APK final, confirme versão/commit e ensaie com o projetor. A mudança de assinatura em relação a APK debug pode exigir desinstalar o anterior.
2. Na demonstração local, entre como administradora e use **Perfil → Restaurar dados de demonstração**. Isso recria as viagens no dia atual; a chamada precisa da volta de hoje.
3. Ative "Não perturbe", aumente brilho/fonte conforme a projeção e deixe os arquivos fictícios do cadastro preparados. Nunca anexe documentos reais na apresentação.
4. Deixe o código, o DER/arquitetura, o log Actions e o relatório de carga abertos. Tenha o APK local como contingência e o ambiente Firebase separado para demonstrar servidor/tempo real.

## Problema e proposta — 30 s

Transporte universitário entre Ipirá e Feira de Santana: substituir listas de WhatsApp por confirmação de cada trecho e chamada verificável. Ida e volta independentes evitam supor que quem foi também volta.

## Estudante — 90 s

Entre como Maria. Mostre ida/volta, prazo e vagas. Cancele a ida e destaque que a volta continua confirmada. Abra rota/pontos e depois histórico. No Perfil, mostre o termo e a coleta opcional; explique que dados de demonstração ficam no próprio aparelho. Se usar exclusão como exemplo, faça no fim ou restaure a demo antes de continuar.

## Motorista — 90 s

Entre como Carlos, abra a volta de hoje e a chamada. Mostre bloqueio do encerramento com passageiros pendentes. Marque os presentes/faltas, inclua Pedro sem confirmação e encerre apenas após conferir todos. Volte ao histórico do estudante para ligar confirmação à presença.

## Administração — 90 s

Aprove Lucas com autor/horário, mostre gestão de duas entidades, cancelamento/desativação preservando histórico e frequência/CSV. Não tente preencher todos os formulários ao vivo: ensaie um exemplo completo e tenha os demais preparados. Mostre a auditoria sem expor dados pessoais.

## Código, servidor e evidências — 2 min

Mostre o fluxo View → controlador → domínio → adaptador e o DER de `ARQUITETURA.md`. Abra a regra de autorização/lotação e um teste permitido/negado. Explique que validar no app ajuda a UX; o servidor decide o que aceita.

Mostre uma alteração chegando ao segundo cliente no ambiente Firebase. **O APK local sozinho não comprova nuvem, controle de servidor nem sincronização entre aparelhos.** No piloto, apenas afirmar serviços/configurações que tenham sido realmente conferidos no console.

Apresente os resultados da execução Actions do mesmo commit, cobertura medida e carga sintética: o relatório local registrou 9.000/9.000 operações com até 100 concorrentes, mas não mede saturação da nuvem, internet móvel ou estabilidade do Android. Instrumentação não equivale a dados de cinco testadores. Use [EVIDENCIAS.md](EVIDENCIAS.md) para dizer o que está comprovado e o que permanece pendente.

## Contingência

| Situação | Ação ensaiada |
| --- | --- |
| Viagens vazias/prazo encerrado na demo local | Restaurar dados pelo Perfil da administração |
| Chamada diz que não é o dia | Selecionar a volta de hoje após restauração |
| Login demo falha | Usar o atalho de contas fictícias; conferir o build instalado |
| Firebase/rede indisponível | Explicar a indisponibilidade, usar a demo local para o fluxo e preservar evidência previamente gravada; não anunciar tempo real que não ocorreu |
| Gravação pendente ou recusada | Mostrar o estado de pendência/erro; reconectar e conferir a confirmação do servidor |

## Arguição

Cada integrante deve conseguir explicar uma transição inválida, lotação concorrente, IDs canônicos/migração, timestamp oficial versus evento offline, descarte de listeners, consulta por perfil, consentimento, exclusão e assinatura/símbolos. A preparação deve refletir o trabalho realmente feito pela equipe e as restrições de autoria do enunciado. Não decorar uma justificativa para código que ninguém entende.
