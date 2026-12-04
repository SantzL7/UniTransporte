# Segurança, privacidade e acessibilidade

Revisão de implementação em 03/12/2026. **Implementado** significa que há código; **testado localmente** exige uma execução registrada. Configuração de serviços no Firebase, revisão de um APK final e métricas de testadores não são presumidas pela presença do código. Este checklist não é uma certificação MASVS nem uma revisão jurídica.

## Autenticação e autorização

| Controle | Evidência | Limite / próxima verificação |
| --- | --- | --- |
| E-mail/senha, recuperação e troca reautenticada | `auth_gateway.dart`, `firebase_auth_gateway.dart`, testes backend/widget | Conferir envio real no projeto de homologação |
| Google condicionado à configuração cloud | Gateway e flags `GOOGLE_SIGN_IN`/`GOOGLE_SERVER_CLIENT_ID` | Habilitar provedor, cadastrar SHA da assinatura e testar OAuth no aparelho |
| Verificação de e-mail | Envio, reenviar e atualizar no Perfil | Confirmar a política de exigência no piloto e testar usuário não verificado |
| Perfis no servidor | `accounts/{uid}`, consultas filtradas e `firestore.rules` | Publicar as mesmas regras do commit final no projeto correto |
| Proibição de elevar perfil/status | Regras de `accounts` e `users`, testes permitidos/negados | Mudanças de perfil são administrativas |
| Primeiro administrador | E-mail autorizado nas regras e banco ainda vazio | Configuração real fica fora do Git; hash no app não é autenticação |
| Chamada, prazo e lotação | Regras e testes: ID canônico, total atômico, janela da chamada, bloqueio com chamada aberta | Conflitos globais de agenda entre documentos ainda precisam de servidor/transação |
| Sessão | Android e web cloud persistentes; web emulador em memória | Ensaiar fechar/reabrir o APK final |

Os **52 testes de regras Firestore/Storage passaram localmente** em 03/12/2026 após corrigir o namespace do teste Storage para o projeto do emulador. Consulte [test/firestore_rules/README.md](../test/firestore_rules/README.md). Casos negados geram mensagens `PERMISSION_DENIED` esperadas; o resultado da suíte determina a aprovação. O CI agora executa esses testes com emuladores e guarda os logs.

## Dados, auditoria e arquivos

| Controle | Evidência | Limite / próxima verificação |
| --- | --- | --- |
| Auditoria imutável | `audit`: update/delete proibidos; criação ligada ao ator autenticado | Regras também precisam estar publicadas no piloto |
| Horário oficial | `_updatedAt = serverTimestamp()` validado por `request.time`; UI usa `recordedAtUtc` | `atUtc` é o horário declarado do evento offline, não a hora oficial de recebimento |
| Uma confirmação/presença por pessoa e viagem | IDs canônicos e migração do formato 3 | Migrar como admin antes de reabrir para clientes antigos |
| Comprovantes por titular/admin | `storage.rules` consulta índice de conta e metadado persistido do documento | Arquivo só sobe após metadado; conferir percurso completo Android no build final |
| Comprovante aprovado não pode ser trocado pelo titular | Regras Firestore/Storage e caso negado automatizado | Administração revisa; preservar decisão e autor |
| Tamanho de arquivo | Upload vazio ou acima de 2 MB recusado; caminhos alternativos/listagem bloqueados | MIME/conteúdo não equivale a antivírus |
| Senhas | Firebase Auth na nuvem; hash com salt somente no modo local | Modo local é demonstração e não oferece autorização de servidor |

O contador `_confirmed` evita exceder a lotação, mas é um documento disputado pelos usuários da mesma viagem. A carga local executada e os limites do dimensionamento estão em [CAPACIDADE.md](CAPACIDADE.md). Ela não prova saturação, custo ou segurança do serviço de produção.

## Privacidade e consentimento

| Controle | Evidência | Limite / próxima verificação |
| --- | --- | --- |
| Termo acessível e coleta mínima | `privacyTermsText`, cadastro e Perfil; piloto pode usar `DOCUMENTS=false` | Conferir controlador/contato reais e prazo de retenção com a instituição |
| Aceite afirmativo | Checkbox inicialmente desmarcado, versão/data gravadas | Não confundir termo de uso obrigatório com coleta opcional |
| Telemetria opcional | `TELEMETRY=true` disponibiliza recurso só na nuvem; consentimento de usuário e revogação no Perfil; SDKs desativados por padrão no Android | Validar que nenhum evento chega antes do aceite, nem depois da revogação |
| Exclusão/anonimização | Perfil confirma senha; gravação precisa ser confirmada antes de remover Auth | Conferir todos os perfis e referências históricas no ambiente final; não prometer apagamento integral sem essa verificação |
| Sem dados pessoais nos eventos | Instrumentação usa nomes técnicos e não envia telefone/documentos | Revisar parâmetros/console a cada novo evento |
| Configuração e dados fora do Git | `.gitignore`: keystore, senhas, configuração privada, documentos, caches | Arquivo ignorado não remove um segredo já commitado; revisar o diff antes de publicar |

Ainda exigem decisão operacional: retenção/limpeza, portabilidade, backups, alertas de uso, resposta a incidentes e responsável pelo atendimento do titular. Não declarar conformidade integral com LGPD apenas por haver termo ou botão de exclusão.

## Acessibilidade

| Controle | Evidência existente | Verificação final |
| --- | --- | --- |
| Contraste, toque 48×48 dp e rótulos | `meetsGuideline` em telas principais nos testes de widget | Repetir suíte no commit final |
| Fonte a 200% | Testes e layouts com quebra/`Wrap` | Percorrer também teclado e seletores do Android |
| Leitor de tela | Rótulos de botões, `Semantics` da chamada e status com texto/ícone | **Rodada manual de TalkBack ainda necessária** |
| Estados de dados/persistência | Componentes e mensagens do app | Ensaiar carregando, vazio, erro, sucesso, cache e pendência com rede interrompida |

## Release e verificações

O CI mede cobertura real e executa testes de regras/carga; não há percentual mínimo inventado. A release manual exige keystore própria, ofusca Dart e separa símbolos. O Gradle não usa chave debug como fallback de release. **Sem secrets e execução bem-sucedida, ainda não há comprovante de uma nova release assinada.** Veja [RELEASE.md](RELEASE.md).

Monitoramento real, cinco testadores, ANR, startup e fluidez continuam dependentes de coleta externa; veja [EVIDENCIAS.md](EVIDENCIAS.md). Instrumentação e traces no código não substituem capturas e relatórios. App Check, MFA administrativo e limite de tentativas exigem configuração adicional e não são anunciados como concluídos.
