# Checklist de funcionalidades — UniTransporte

Baseado nos requisitos e critérios de aceite do projeto. Legenda: `[x]` implementado e coberto por teste ou conferido no app; `[ ]` pendente.

## 1. Autenticação e contas

- [x] Login por e-mail e senha, com mensagem de erro genérica
- [x] Navegação própria para cada perfil (estudante, motorista, administrador)
- [x] Cadastro público cria apenas estudante com status pendente
- [x] Cadastro com nome, e-mail, telefone, faculdade e senha
- [x] Envio dos comprovantes: identidade, matrícula e residência (até 2 MB cada)
- [x] Conta pendente ou rejeitada entra para acompanhar o status
- [x] Titular vê o motivo da rejeição
- [x] Titular corrige o cadastro e reenvia (rejeitado → pendente)
- [x] Motoristas criados apenas pelo administrador
- [x] Primeiro administrador vem do seed, com procedimento documentado
- [x] Senhas com salt e hash
- [x] Contas de demonstração só em build de debug
- [x] Troca de senha no perfil e recuperação pelo Firebase Auth (link no emulador)
- [x] Autenticação real com Firebase Auth (modo `BACKEND=firebase`), com sessão mantida ao reabrir o app

## 2. Estudante

- [x] Início com viagens elegíveis da faculdade vinculada, de hoje em diante
- [x] Bloqueio das viagens enquanto a conta não estiver aprovada
- [x] Confirmar e cancelar ida e volta de forma independente
- [x] Reconfirmar depois de cancelar, dentro do prazo
- [x] Vagas livres visíveis no card; viagens que já partiram saem da lista
- [x] Prazo exibido em America/Bahia e botões desativados fora da janela
- [x] Detalhe da viagem com rota, pontos, horários, ônibus e contato do motorista
- [x] Avisos para o perfil e a faculdade
- [x] Perfil com atualização de contato
- [x] Histórico de confirmações e presença, com o nome da rota

## 3. Motorista

- [x] Perfil com contato
- [x] Viagens atribuídas, com rota e horários
- [x] Destaque para a volta e para passageiros sem conferência
- [x] Lista de confirmados por trecho
- [x] Abrir a chamada e marcar presença ou falta
- [x] Fechar a chamada só sem pendentes (a viagem passa a concluída)
- [x] Chamada abre só no dia da viagem; com ela aberta, o estudante não altera a confirmação
- [x] Embarque sem confirmação incluído pelo motorista (presente, identificado no histórico)
- [x] Acesso restrito às viagens atribuídas
- [x] Avisos para motoristas

## 4. Administrador

- [x] Painel com pendências e indicadores
- [x] Fila de aprovação com dados e documentos do estudante
- [x] Aprovar, ou rejeitar com motivo, com decisão por documento
- [x] Registro de autor e horário da decisão
- [x] Gestão de faculdades, ônibus, motoristas, rotas, pontos e viagens
- [x] Ida e volta configuradas como viagens independentes
- [x] Cancelar viagem com motivo, preservando o histórico
- [x] Publicar e editar avisos por público e faculdade
- [x] Consulta de confirmação e frequência por viagem
- [x] Correção de presença após o fechamento, com motivo
- [x] Auditoria das ações administrativas
- [x] Desativação em vez de exclusão
- [x] Exportar frequência por estudante e lista da viagem em CSV (Excel em português)
- [x] Frequência por estudante no período, com faltas após confirmar e embarques sem confirmação
- [ ] Filtros e busca nas listas longas (usuários, viagens, auditoria)
- [x] Repetir viagem por período e dias da semana, pulando conflitos e datas já atendidas
- [x] Agenda validada: sem data passada, sem prazo vencido, sem motorista ou ônibus em saídas a menos de 90 min, limite não abaixo dos confirmados
- [x] Aviso automático aos confirmados quando a viagem muda de horário ou é cancelada

## 5. Regras de negócio no backend

- [x] Validação de autenticação, perfil, status da conta, vínculo e prazo em toda operação
- [x] Hora do servidor como fonte de verdade; o instante exato do limite já fecha a janela
- [x] Uma confirmação e uma presença por estudante e viagem
- [x] Operações repetidas e concorrentes não duplicam registros
- [x] Confirmação (intenção) e presença (chamada) com estados separados
- [x] Cancelar ou faltar na ida não afeta a volta
- [x] Viagem cancelada bloqueia confirmação, cancelamento e chamada
- [x] Documentos privados, acessíveis só ao titular e ao administrador
- [x] Leituras sobre outra pessoa exigem quem pede e verificam o vínculo
- [x] Pelo menos duas faculdades fictícias com rotas separadas

## 6. Interface

- [x] Português do Brasil e Material 3
- [x] Estados de carregamento, erro, lista vazia e sucesso
- [x] Status com texto e ícone, além de cor
- [x] Erros do backend exibidos em SnackBar
- [ ] Revisão de acessibilidade (leitor de tela, contraste, tamanho de fonte). Já observado: o leitor de tela anuncia o valor da barra de progresso ("100,") antes do resumo da chamada
- [ ] Ajuste final às telas do protótipo, se houver

## 7. Dados, contrato e persistência

- [x] Contrato de entidades, estados, operações e erros (`docs/CONTRATO.md`)
- [x] Persistência local com SharedPreferences
- [x] Conteúdo dos documentos fora do estado principal
- [x] Versão do formato e migração
- [x] Dados fictícios reproduzíveis, com opção de reset (`RESET_DEMO`)
- [x] Firestore (coleções por entidade, tempo real) e Storage, com regras de segurança
- [x] Leitura restrita por perfil no servidor (estudante, motorista, administração), com 22 testes de regras
- [x] Prazo e lotação da confirmação conferidos pelo servidor (regras + contador por viagem)
- [x] Termo de uso e privacidade (LGPD) no cadastro, pedido de exclusão dos dados e piloto sem documentos
- [x] Projeto real `unitransporte-piloto` (São Paulo, plano Spark) com as regras publicadas
- [ ] Regras de negócio restantes em Cloud Functions (exige o plano Blaze)
- [x] Firebase Emulator Suite para execução local (projeto `demo-unitransporte`)
- [x] Falha de rede no login (`unavailable`) e falha de gravação avisadas na tela

## 8. Qualidade e entrega

- [x] `dart format`, `flutter analyze` sem avisos, `flutter test` com 66 testes
- [x] Testes dos critérios de aceite no backend
- [x] Testes de widget para login e navegação de cada perfil
- [x] README com instalação, execução, contas e roteiro de demonstração
- [x] Demonstração completa no navegador
- [x] Testes de widget para confirmação, chamada e aprovação
- [x] Execução no emulador Android (API 35): login, confirmação por trecho, chamada da volta, histórico e persistência após reiniciar o app
- [x] Cadastro completo no Android com o seletor de arquivos do sistema (imagem Google APIs): anexo dos três comprovantes, revisão do documento pelo admin, aprovação com auditoria e acesso só às viagens da faculdade
- [x] Horários dos pontos acompanham a partida de cada viagem
- [x] Modo demonstração (`DEMO_MODE`) e botão para restaurar os dados fictícios
- [x] Repositório Git, convenção de commits documentada e CI (GitHub Actions)
- [x] Publicar o repositório num remoto (GitHub) com o CI passando
- [x] Ícone próprio do app (Android e web) e manifesto web com nome e cores da marca
- [x] Aviso no cadastro de demonstração para anexar só arquivos fictícios
- [x] APK com Firebase testado no emulador Android, com tempo real até o navegador
- [ ] Build de release para Android (assinatura)

## 9. Futuro, fora do MVP

- [ ] GPS em tempo real do ônibus
- [ ] Notificações push (prazo encerrando, aviso novo, cadastro aprovado)
- [ ] QR Code no embarque
- [ ] Pagamento
