# Roteiro de apresentação — UniTransporte

Duração: 6 a 8 minutos. Use o **APK de demonstração** (`UniTransporte-demo.apk`): ele roda sozinho no celular, sem internet e sem notebook, com dados fictícios. As viagens "de hoje" são geradas pelo horário em que o app é aberto. Em outro dia, entre como administradora e use **Perfil → Restaurar dados de demonstração**.

As contas aparecem na tela de login, em "Contas de demonstração", e preenchem os campos com um toque. Para trocar de perfil: **Perfil → Sair da conta**.

## Antes de começar

- [ ] Instale o APK atualizado (release `v1.1.0-demo` no GitHub) e abra uma vez.
- [ ] Entre como administradora e toque em **Restaurar dados de demonstração**, para as viagens começarem a partir de agora.
- [ ] Deixe o brilho alto e o celular em modo "Não perturbe".
- [ ] Plano B: o mesmo roteiro funciona no navegador (`flutter run -d chrome`).

## 1. O problema (30 s)

Hoje o transporte entre Ipirá e Feira de Santana se organiza por listas de WhatsApp. Ninguém sabe ao certo quem vai na volta, e a conferência no ônibus é feita de memória.

## 2. Estudante — Maria (2 min)

1. Entre como **Maria**. Mostre **Viagens de hoje**: ida e volta separadas, prazo para confirmar e **vagas livres** de cada ônibus.
2. **Cancele a ida.** A volta continua confirmada: cada trecho é independente.
3. Abra uma viagem: rota, pontos com horários, ônibus e contato do motorista.
4. Em **Perfil**, mostre "Meus dados": o termo de uso e privacidade (LGPD) e o botão para pedir a exclusão dos dados.

## 3. Motorista — Carlos (2 min)

1. Entre como **Carlos**. Ele vê **só as viagens dele**, com a volta em destaque.
2. Abra a **volta** e toque em **Abrir chamada**. A Maria aparece "ainda sem conferência".
3. Marque a Maria como **Presente**.
4. Toque em **Adicionar passageiro sem confirmação** e inclua o **Pedro**, que embarcou sem ter confirmado.
5. **Encerre a chamada.** Ela só fecha quando todos foram conferidos.

## 4. Administração — Ana (2 min)

1. Entre como **Ana**. Mostre o **painel**: pendências, confirmados de hoje e auditoria.
2. Em **Aprovações**, aprove o **Lucas**. A decisão fica registrada com autor e horário.
3. Em **Gestão → Viagens**, toque em **Repetir** numa viagem: uma semana inteira de viagens criada de uma vez, sem conflito de motorista ou ônibus.
4. Em **Gestão → Frequência por estudante**, mostre faltas e embarques sem confirmação, e o botão de **exportar em CSV**.

## 5. Segurança e próximos passos (1 min)

- O piloto real já está no **Firebase**, com o banco em **São Paulo**: login pelo Firebase Auth e dados no Firestore em tempo real.
- **Cada perfil só lê o que pode**, e isso é conferido pelo servidor. O estudante não vê dados de outros estudantes, e o motorista vê só o nome dos passageiros. Prazo e lotação também são conferidos pelo servidor. São 25 testes automáticos das regras.
- **LGPD:** termo com o responsável e o contato, aceite registrado, nenhum documento pessoal no piloto e exclusão dos dados a pedido.
- **Próximos passos:** piloto com uma faculdade, regras restantes em Cloud Functions e notificações.

## Se algo der errado

| Situação | O que fazer |
| --- | --- |
| Viagens de hoje vazias ou prazos encerrados | Administração → Perfil → **Restaurar dados de demonstração** |
| Chamada não abre ("abre no dia da viagem") | A viagem é de outro dia; use a **volta de hoje** |
| Login falha | Use o atalho "Contas de demonstração" na tela de login |
