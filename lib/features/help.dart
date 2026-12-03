import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import 'widgets.dart';

/// Guia de uso dentro do app, com os passos de cada perfil.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key, this.role});

  /// Perfil de quem está logado; sem login, mostra todos.
  final UserRole? role;

  @override
  Widget build(BuildContext context) {
    final sections = role == null
        ? _sections
        : _sections.where((section) => section.roles.contains(role)).toList();
    return DetailScaffold(
      title: 'Como usar',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          for (final section in sections) ...[
            SectionCard(
              title: section.title,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < section.steps.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 12,
                            child: Text(
                              '${i + 1}',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: Text(section.steps[i])),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          const SectionCard(
            title: 'Dúvidas frequentes',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Faq(
                  question: 'Perdi o prazo de confirmação. E agora?',
                  answer:
                      'Depois do limite o app não aceita mais mudanças. Se você '
                      'embarcar mesmo assim, o motorista pode incluir você na '
                      'chamada como "sem confirmação".',
                ),
                _Faq(
                  question: 'Cancelar a ida cancela a volta?',
                  answer:
                      'Não. Ida e volta são confirmadas separadamente; cancelar '
                      'uma não mexe na outra.',
                ),
                _Faq(
                  question: 'Esqueci a senha.',
                  answer:
                      'Na tela de entrada, toque em "Esqueci minha senha" e '
                      'siga o link enviado ao seu e-mail.',
                ),
                _Faq(
                  question: 'Como excluo minha conta?',
                  answer:
                      'Em Perfil > Privacidade e acesso, use "Excluir minha '
                      'conta". Seus dados pessoais são apagados e o histórico '
                      'de viagens fica anônimo.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Section {
  const _Section(this.title, this.roles, this.steps);

  final String title;
  final Set<UserRole> roles;
  final List<String> steps;
}

const _sections = [
  _Section(
    'Estudante',
    {UserRole.student},
    [
      'Crie sua conta em "Criar conta de estudante", escolha sua faculdade e '
          'aceite o termo de uso e privacidade.',
      'Aguarde a aprovação da administração. Enquanto isso, acompanhe o status '
          'na tela inicial; se o cadastro for rejeitado, o motivo aparece ali.',
      'Com o cadastro aprovado, confirme a ida e a volta de cada dia em '
          'Início ou Viagens, até o limite mostrado em cada viagem.',
      'Mudou de planos? Cancele o trecho dentro do prazo para liberar a vaga.',
      'Em Viagens > Histórico, veja suas confirmações e presenças.',
    ],
  ),
  _Section(
    'Motorista',
    {UserRole.driver},
    [
      'No primeiro acesso, troque a senha recebida da administração.',
      'Em Viagens, veja os trechos atribuídos a você, com rota e horários.',
      'No dia da viagem, abra a viagem e toque em "Abrir chamada".',
      'Marque cada passageiro como Presente ou Falta. Quem embarcou sem '
          'confirmar entra por "Adicionar passageiro sem confirmação".',
      'Encerre a chamada quando todos estiverem conferidos.',
    ],
  ),
  _Section(
    'Administração',
    {UserRole.admin},
    [
      'Em Gestão, cadastre faculdades, ônibus, motoristas e rotas.',
      'Crie as viagens de ida e volta e use "Repetir" para gerar a agenda das '
          'próximas semanas.',
      'Em Aprovações, revise os cadastros e aprove ou rejeite com motivo.',
      'Publique avisos em Gestão > Avisos.',
      'Acompanhe a frequência por estudante e exporte em CSV. Os pedidos de '
          'exclusão de dados aparecem no Painel.',
    ],
  ),
];

class _Faq extends StatelessWidget {
  const _Faq({required this.question, required this.answer});

  final String question;
  final String answer;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            question,
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(answer),
        ],
      ),
    );
  }
}
