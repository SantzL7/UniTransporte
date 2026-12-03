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
- [x] Estudante exclui a própria conta e revoga o consentimento, confirmando a senha
- [x] Verificação de e-mail: link enviado no cadastro, com reenviar e "Já confirmei" no Perfil
- [ ] Exigir o e-mail confirmado nas regras do servidor
- [ ] Login federado (Google)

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
- [x] Registro de atividades de todos os perfis: login/logout, cadastro, confirmações, chamada, presenças, senha e exclusão
- [x] Registros imutáveis, com hora do servidor e leitura só pela administração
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
- [x] Revisão de acessibilidade nas telas principais: contraste, área de toque, rótulos para leitor de tela e texto ampliado a 200%
- [x] Diretrizes de acessibilidade também em gestão, aprovações, viagens, histórico e detalhe da viagem; progresso da chamada com rótulo para o leitor de tela
- [ ] Rodada manual com TalkBack no Android
- [ ] Ajuste final às telas do protótipo, se houver

## 7. Dados, contrato e persistência

- [x] Contrato de entidades, estados, operações e erros (`docs/CONTRATO.md`)
- [x] Persistência local com SharedPreferences
- [x] Conteúdo dos documentos fora do estado principal
- [x] Versão do formato e migração
- [x] Dados fictícios reproduzíveis, com opção de reset (`RESET_DEMO`)
- [x] Firestore (coleções por entidade, tempo real) e Storage, com regras de segurança
- [x] Leitura restrita por perfil no servidor (estudante, motorista, administração), com 31 testes de regras
- [x] Prazo e lotação da confirmação conferidos pelo servidor (regras + contador por viagem)
- [x] Termo de uso e privacidade (LGPD) no cadastro, pedido de exclusão dos dados e piloto sem documentos
- [x] Exclusão da própria conta pelo app, com revogação do consentimento e remoção da conta do Firebase Auth
- [x] Registro de atividades imutável, com hora do servidor
- [x] Projeto real `unitransporte-piloto` (São Paulo, plano Spark) com as regras publicadas
- [ ] Regras de negócio restantes em Cloud Functions (exige o plano Blaze)
- [x] Firebase Emulator Suite para execução local (projeto `demo-unitransporte`)
- [x] Falha de rede no login (`unavailable`) e falha de gravação avisadas na tela

## 8. Qualidade e entrega

- [x] `dart format`, `flutter analyze` sem avisos, `flutter test` com 87 testes e 31 testes das regras do Firestore
- [x] Testes dos critérios de aceite no backend
- [x] Testes de widget para login e navegação de cada perfil
- [x] README com instalação, execução, contas e roteiro de demonstração
- [x] Demonstração completa no navegador
- [x] Testes de widget para confirmação, chamada e aprovação
- [x] Testes de tela do termo de uso, da exclusão da própria conta e das diretrizes de acessibilidade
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

## 9. O que ainda falta (por prioridade)

Levantado em 03/12/2026, com o piloto `unitransporte-piloto` já no ar. Os itens `[ ]` das seções acima estão repetidos aqui, na ordem em que convém fazê-los.

### 9.1 Antes de abrir o piloto para os alunos

- [x] Termo de uso identifica o **controlador** (equipe do projeto acadêmico UniTransporte) e o **contato do encarregado de dados** (LGPD, art. 41). O e-mail vem da configuração do piloto (`PRIVACY_CONTACT`), fora do Git.
- [x] Administração **conclui a exclusão** pedida pelo titular: o cadastro fica anônimo, os comprovantes são apagados, o acesso (`accounts`) é removido e a ação vai para o registro de atividades. O histórico de viagens continua, sem identificar a pessoa.
- [x] Estudante exclui a própria conta pelo app, com confirmação por senha; o app revoga o consentimento, apaga os dados e exclui a conta do Firebase Auth. Motoristas e administração continuam pedindo à equipe.
- [ ] Revogar apenas o consentimento, sem excluir a conta
- [ ] Testar na nuvem o **cadastro de motorista** pela administração com um motorista real (o mesmo fluxo foi testado no emulador e nos testes de tela).
- [x] Motorista **troca a senha no primeiro acesso**: o app só libera as telas depois da troca (teste de tela).
- [x] E-mails do Firebase Auth em **português (Brasil)** (Authentication → Modelos → idioma).
- [ ] Cadastrar faculdades, ônibus, motoristas, rotas e viagens reais e gerar a agenda com **Repetir**.

### 9.2 Segurança e confiabilidade

- [ ] Levar para o servidor as regras que hoje só o app confere: chamada só no dia da viagem, confirmação bloqueada com a chamada aberta e conflitos de motorista e ônibus. Exige Cloud Functions, portanto o plano Blaze.
- [ ] **App Check** no Firebase, para só o app oficial acessar o projeto (reduz abuso e cadastros automáticos).
- [x] **Verificação de e-mail** no cadastro (link e lembrete no Perfil). Falta exigir a confirmação nas regras.
- [ ] Rodar os **testes das regras** (`test/firestore_rules`) no CI, com o Emulator Suite.
- [ ] Testes automatizados da sincronização com o Firestore (`FirestoreStore`). Hoje ela foi conferida só manualmente, no emulador e no navegador.
- [ ] Testes de tela para os fluxos novos ainda sem teste de widget: embarque sem confirmação, repetir viagem e frequência. Termo, exclusão e senha já têm.
- [ ] Manter a sessão na versão web do piloto. Hoje o `index.html` apaga a sessão salva ao abrir, o que só é necessário com o emulador.
- [ ] **Backups** do Firestore e alerta de uso (os backups programados exigem o plano Blaze; sem ele, exportar manualmente).
- [ ] Gravações simultâneas no mesmo registro seguem "a última vale", exceto o total de confirmados, que usa incremento atômico.

### 9.3 Distribuição

- [ ] **Assinatura de release** do Android com keystore própria (guardada fora do Git e como segredo no CI). Hoje o APK do piloto usa a chave de desenvolvimento.
- [ ] Publicar a versão web no **Firebase Hosting**, se o piloto também for usado pelo navegador.

### 9.4 LGPD, complementos

- [ ] **Exportar os meus dados** em arquivo, para o titular (portabilidade, art. 18, V).
- [ ] Prazo de **retenção** definido com a instituição e rotina de limpeza depois do piloto.

### 9.5 Experiência e gestão

- [ ] Filtros e busca nas listas longas (usuários, viagens, auditoria).
- [x] Revisão de acessibilidade nas telas principais (contraste, área de toque, rótulos e texto ampliado a 200%)
- [ ] Aviso de "sem conexão" na chamada, com as marcações enviadas quando a internet voltar.
- [ ] Destaque, no painel, para quem confirma e não comparece com frequência.
- [ ] Lista de espera quando a viagem lota.
- [ ] Validade semestral do comprovante de matrícula, com aviso antes de vencer.
- [ ] Ajuste final às telas do protótipo, se houver.

## 10. Futuro, fora do MVP

- [ ] GPS em tempo real do ônibus
- [ ] Notificações push (prazo encerrando, aviso novo, cadastro aprovado)
- [ ] QR Code no embarque
- [ ] Pagamento
