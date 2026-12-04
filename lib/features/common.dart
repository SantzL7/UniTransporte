import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config.dart';
import '../core/format.dart';
import '../data/controller.dart';
import '../data/models.dart';
import '../data/store.dart';
import 'auth.dart';
import 'widgets.dart';

class NoticesView extends ConsumerWidget {
  const NoticesView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    final user = controller.currentUser;
    if (user == null) return const SizedBox.shrink();
    final backend = controller.backend;
    final notices = backend.noticesFor(user);
    final authorName = backend.noticeAuthorNames(user);

    return ScrollBody(
      children: [
        const PageHeader(
          title: 'Avisos',
          subtitle: 'Comunicados oficiais do transporte universitário',
        ),
        if (notices.isEmpty)
          const EmptyState(
            icon: Icons.campaign_outlined,
            title: 'Nenhum aviso publicado',
            message:
                'Quando a administração publicar comunicados, eles '
                'aparecerão aqui.',
          )
        else
          ...notices.map(
            (notice) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: NoticeCard(
                notice: notice,
                authorName: authorName[notice.authorId],
              ),
            ),
          ),
      ],
    );
  }
}

class ProfileView extends ConsumerWidget {
  const ProfileView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    final user = controller.currentUser;
    if (user == null) return const SizedBox.shrink();
    final backend = controller.backend;
    final college = backend.ownCollege(user.id);
    final driver = backend.ownDriverProfile(user.id);

    return ScrollBody(
      children: [
        PageHeader(
          title: 'Perfil',
          subtitle: 'Seus dados de acesso e vínculo operacional',
        ),
        SectionCard(
          child: Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                child: Text(
                  _initials(user.name),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.name,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      user.email,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        StatusChip(label: user.role.label),
                        StatusChip(
                          label: user.status.label,
                          icon: iconForAccount(user.status),
                          tone: toneForAccount(user.status),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Dados da conta',
          trailing: TextButton.icon(
            onPressed: () => _editContact(context, ref, user),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Editar'),
          ),
          child: Column(
            children: [
              InfoLine(
                icon: Icons.phone_outlined,
                label: 'Telefone',
                value: user.phone,
              ),
              if (college != null)
                InfoLine(
                  icon: Icons.school_outlined,
                  label: 'Faculdade',
                  value: '${college.name} · ${college.city}',
                ),
              if (driver != null)
                InfoLine(
                  icon: Icons.badge_outlined,
                  label: 'CNH / vínculo',
                  value:
                      '${driver.license} · ${driver.active ? "ativo" : "inativo"}',
                ),
              InfoLine(
                icon: Icons.calendar_today_outlined,
                label: 'Conta criada em',
                value: _date(controller, user.createdAtUtc),
              ),
            ],
          ),
        ),
        if (!controller.emailVerified) ...[
          const SizedBox(height: 12),
          SectionCard(
            title: 'Confirme seu e-mail',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Enviamos um link para ${user.email}. A confirmação protege '
                  'sua conta e ajuda a administração a validar o cadastro.',
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    TextButton.icon(
                      onPressed: () async {
                        try {
                          await ref
                              .read(appControllerProvider.notifier)
                              .resendEmailVerification();
                          if (!context.mounted) return;
                          showSuccessSnack(context, 'Link reenviado.');
                        } on Object catch (error) {
                          if (context.mounted) showErrorSnack(context, error);
                        }
                      },
                      icon: const Icon(Icons.mail_outline, size: 18),
                      label: const Text('Reenviar link'),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        try {
                          final verified = await ref
                              .read(appControllerProvider.notifier)
                              .refreshEmailVerification();
                          if (!context.mounted) return;
                          showSuccessSnack(
                            context,
                            verified
                                ? 'E-mail confirmado.'
                                : 'Ainda não consta como confirmado. Abra o '
                                      'link enviado e tente de novo.',
                          );
                        } on Object catch (error) {
                          if (context.mounted) showErrorSnack(context, error);
                        }
                      },
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Já confirmei'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
        if (user.role == UserRole.student) ...[
          const SizedBox(height: 12),
          _StudentDocumentsCard(user: user),
        ],
        const SizedBox(height: 12),
        SectionCard(
          title: 'Privacidade e acesso',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InfoLine(
                icon: Icons.lock_outline,
                label: 'Meus dados',
                value: documentsEnabled
                    ? 'Cadastro e comprovantes em área privada. Somente você e '
                          'a administração acessam; o motorista vê só o seu '
                          'nome na lista das viagens dele.'
                    : 'Somente você e a administração acessam o seu cadastro; '
                          'o motorista vê só o seu nome na lista das viagens '
                          'dele. Nenhum documento pessoal é guardado.',
              ),
              if (user.privacyConsentAtUtc != null)
                InfoLine(
                  icon: Icons.fact_check_outlined,
                  label: 'Termo de uso e privacidade',
                  value:
                      'Aceito em ${formatDateTime(user.privacyConsentAtUtc!)}',
                ),
              TextButton.icon(
                onPressed: () => showPrivacyTerms(context),
                icon: const Icon(Icons.description_outlined, size: 18),
                label: const Text('Ler o termo de uso e privacidade'),
              ),
              if (controller.telemetryAvailable)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Compartilhar dados de diagnóstico e uso'),
                  subtitle: const Text(
                    'Opcional. Envia eventos de uso, falhas e medições de '
                    'desempenho para melhorar o aplicativo. Você pode '
                    'desativar a qualquer momento.',
                  ),
                  value: controller.telemetryEnabled,
                  onChanged: controller.pendingWrites
                      ? null
                      : (enabled) async {
                          try {
                            await controller.setTelemetryConsent(enabled);
                            if (!context.mounted) return;
                            showSuccessSnack(
                              context,
                              enabled
                                  ? 'Compartilhamento autorizado.'
                                  : 'Compartilhamento desativado.',
                            );
                          } on Object catch (error) {
                            if (context.mounted) showErrorSnack(context, error);
                          }
                        },
                ),
              if (controller.canDeleteOwnAccount)
                TextButton.icon(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => const _DeleteAccountDialog(),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  icon: const Icon(Icons.person_remove_outlined, size: 18),
                  label: const Text('Excluir minha conta e meus dados'),
                )
              else if (user.role != UserRole.admin)
                user.deletionRequestedAtUtc != null
                    ? InfoLine(
                        icon: Icons.hourglass_top,
                        label: 'Exclusão dos dados',
                        value:
                            'Pedido enviado em '
                            '${formatDateTime(user.deletionRequestedAtUtc!)}. '
                            'A administração vai concluir a exclusão.',
                      )
                    : TextButton.icon(
                        onPressed: () async {
                          final confirmed = await confirmAction(
                            context,
                            title: 'Pedir exclusão dos dados',
                            message:
                                'A administração será avisada e excluirá seu '
                                'cadastro. Você perderá o acesso ao transporte '
                                'pelo app. Deseja continuar?',
                            confirmLabel: 'Pedir exclusão',
                            destructive: true,
                          );
                          if (!confirmed || !context.mounted) return;
                          try {
                            await ref
                                .read(appControllerProvider.notifier)
                                .requestDataDeletion();
                            if (!context.mounted) return;
                            showSuccessSnack(
                              context,
                              'Pedido de exclusão enviado à administração.',
                            );
                          } on Object catch (error) {
                            if (context.mounted) showErrorSnack(context, error);
                          }
                        },
                        icon: const Icon(
                          Icons.person_remove_outlined,
                          size: 18,
                        ),
                        label: const Text('Pedir exclusão dos meus dados'),
                      ),
              InfoLine(
                icon: Icons.verified_user_outlined,
                label: 'Permissões',
                value: useFirebase
                    ? 'Validadas pelo backend a cada operação. Login pelo '
                          'Firebase Auth e dados no Cloud Firestore, '
                          'sincronizados em tempo real.'
                    : 'Validadas no backend local a cada operação, não apenas '
                          'na interface.',
              ),
              const SizedBox(height: 12),
              if (controller.usesGoogleIdentity)
                const InfoLine(
                  icon: Icons.account_circle_outlined,
                  label: 'Acesso com Google',
                  value:
                      'Gerencie sua senha nas configurações da conta Google.',
                )
              else
                OutlinedButton.icon(
                  onPressed: () async {
                    final changed = await showDialog<bool>(
                      context: context,
                      builder: (_) => const PasswordDialog(),
                    );
                    if (changed == true && context.mounted) {
                      showSuccessSnack(context, 'Senha alterada.');
                    }
                  },
                  icon: const Icon(Icons.password),
                  label: const Text('Alterar senha'),
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final confirmed = await confirmAction(
                    context,
                    title: 'Sair da conta',
                    message: 'Deseja encerrar a sessão neste dispositivo?',
                    confirmLabel: 'Sair',
                    destructive: true,
                  );
                  if (!confirmed || !context.mounted) return;
                  try {
                    await ref.read(appControllerProvider.notifier).signOut();
                  } on Object catch (error) {
                    if (context.mounted) showErrorSnack(context, error);
                  }
                },
                icon: const Icon(Icons.logout),
                label: const Text('Sair da conta'),
              ),
              if (demoMode && user.role == UserRole.admin) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final confirmed = await confirmAction(
                      context,
                      title: 'Restaurar demonstração',
                      message:
                          'Recria os dados fictícios com as viagens de hoje. '
                          'Cadastros, confirmações e chamadas feitos na '
                          'demonstração serão apagados em todos os aparelhos.',
                      confirmLabel: 'Restaurar',
                      destructive: true,
                    );
                    if (!confirmed || !context.mounted) return;
                    try {
                      await ref
                          .read(appControllerProvider.notifier)
                          .resetDemo();
                      if (context.mounted) {
                        showSuccessSnack(
                          context,
                          'Dados de demonstração restaurados.',
                        );
                      }
                    } on Object catch (error) {
                      if (context.mounted) showErrorSnack(context, error);
                    }
                  },
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('Restaurar dados de demonstração'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Sobre o UniTransporte',
          child: Text(
            'Versão 1.0.0 · Flutter + Riverpod + go_router · '
            '${useFirebase ? 'Firebase Auth, Cloud Firestore (tempo real) e Cloud Storage' : 'armazenamento local'}'
            ' · contrato em docs/CONTRATO.md. Dados fictícios de '
            'demonstração, sem informações pessoais reais.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _editContact(
    BuildContext context,
    WidgetRef ref,
    UserAccount user,
  ) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _ContactDialog(user: user),
    );
    if (saved == true && context.mounted) {
      showSuccessSnack(context, 'Dados de contato atualizados.');
    }
  }
}

class _StudentDocumentsCard extends ConsumerWidget {
  const _StudentDocumentsCard({required this.user});

  final UserAccount user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final backend = ref.watch(backendProvider);
    final documents = backend.documentsFor(
      requesterId: user.id,
      studentId: user.id,
    );
    return SectionCard(
      title: 'Documentos enviados',
      subtitle: 'Visíveis apenas para você e para a revisão administrativa',
      trailing: user.status == AccountStatus.approved
          ? null
          : TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SignupScreen(editingStudentId: user.id),
                ),
              ),
              child: const Text('Corrigir'),
            ),
      child: Column(
        children: documents
            .map(
              (doc) => InfoLine(
                icon: doc.status == DocumentStatus.approved
                    ? Icons.verified_outlined
                    : doc.status == DocumentStatus.rejected
                    ? Icons.error_outline
                    : Icons.schedule_outlined,
                label: doc.type.label,
                valueWidget: Text(
                  '${doc.status.name == "approved"
                      ? "Aprovado"
                      : doc.status.name == "rejected"
                      ? "Rejeitado"
                      : "Em análise"}'
                  ' · ${doc.fileName}',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(fontWeight: FontWeight.w600),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}

class _ContactDialog extends ConsumerStatefulWidget {
  const _ContactDialog({required this.user});

  final UserAccount user;

  @override
  ConsumerState<_ContactDialog> createState() => _ContactDialogState();
}

class _ContactDialogState extends ConsumerState<_ContactDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(
    text: widget.user.name,
  );
  late final TextEditingController _phone = TextEditingController(
    text: widget.user.phone,
  );

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (ref.read(appControllerProvider).pendingWrites) return;
    if (!_formKey.currentState!.validate()) return;
    final controller = ref.read(appControllerProvider.notifier);
    try {
      await controller.mutateAndPersist(
        () => controller.backend.updateContact(
          userId: widget.user.id,
          name: _name.text,
          phone: _phone.text,
        ),
        operationKey: this,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } on Object catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Editar contato'),
      content: PendingChangeFields(
        operationKey: this,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Nome completo'),
                validator: (value) => (value?.trim().length ?? 0) < 3
                    ? 'Informe o nome completo.'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Telefone com DDD',
                ),
                validator: (value) =>
                    (value ?? '').replaceAll(RegExp(r'\D'), '').length < 10
                    ? 'Informe um telefone com DDD.'
                    : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: ref.watch(appControllerProvider).pendingWrites
              ? null
              : _save,
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}

String _initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.characters.first.toUpperCase();
  return '${parts.first.characters.first}${parts.last.characters.first}'
      .toUpperCase();
}

String _date(AppController controller, DateTime utc) {
  final local = utc.toUtc().subtract(const Duration(hours: 3));
  return '${local.day.toString().padLeft(2, '0')}/'
      '${local.month.toString().padLeft(2, '0')}/${local.year}';
}

class PasswordDialog extends ConsumerStatefulWidget {
  const PasswordDialog({super.key, this.firstAccess = false});

  /// Primeiro acesso com senha definida pela administração: não dá para
  /// voltar sem trocar.
  final bool firstAccess;

  @override
  ConsumerState<PasswordDialog> createState() => _PasswordDialogState();
}

/// Primeiro acesso de quem recebeu a senha da administração (motorista): o
/// app só libera as telas depois da troca.
class FirstAccessPasswordScreen extends ConsumerWidget {
  const FirstAccessPasswordScreen({super.key, required this.user});

  final UserAccount user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      Icons.password,
                      size: 40,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Olá, ${user.name.split(' ').first}',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Sua senha foi criada pela administração. Para '
                      'proteger sua conta, defina uma senha só sua antes de '
                      'continuar.',
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: () => showDialog<bool>(
                        context: context,
                        barrierDismissible: false,
                        builder: (_) => const PasswordDialog(firstAccess: true),
                      ),
                      icon: const Icon(Icons.lock_reset),
                      label: const Text('Definir minha senha'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () async {
                        try {
                          await ref
                              .read(appControllerProvider.notifier)
                              .signOut();
                        } on Object catch (error) {
                          if (context.mounted) showErrorSnack(context, error);
                        }
                      },
                      child: const Text('Sair'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PasswordDialogState extends ConsumerState<PasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _repeat = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _repeat.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (ref.read(appControllerProvider).pendingWrites) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(appControllerProvider.notifier)
          .changePassword(
            currentPassword: _current.text,
            newPassword: _next.text,
            operationKey: this,
          );
      if (mounted) Navigator.pop(context, true);
    } on Object catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Alterar senha'),
      content: PendingChangeFields(
        operationKey: this,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _current,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: widget.firstAccess
                        ? 'Senha recebida da administração'
                        : 'Senha atual',
                  ),
                  validator: (value) =>
                      (value ?? '').isEmpty ? 'Informe a senha atual.' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _next,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Nova senha'),
                  validator: (value) => (value ?? '').length < 6
                      ? 'Mínimo de 6 caracteres.'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _repeat,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Repita a nova senha',
                  ),
                  validator: (value) =>
                      value != _next.text ? 'As senhas não conferem.' : null,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Voltar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}

/// Exclusão da conta pelo próprio estudante: revoga o consentimento, apaga
/// os dados pessoais e a conta de acesso. Pede a senha para confirmar.
class _DeleteAccountDialog extends ConsumerStatefulWidget {
  const _DeleteAccountDialog();

  @override
  ConsumerState<_DeleteAccountDialog> createState() =>
      _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<_DeleteAccountDialog> {
  final _password = TextEditingController();
  bool _deleting = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_deleting) return;
    final controller = ref.read(appControllerProvider);
    if (!controller.usesGoogleIdentity && _password.text.isEmpty) {
      showErrorSnack(context, const AppException('Digite sua senha.'));
      return;
    }
    setState(() => _deleting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await controller.deleteOwnAccount(
        controller.usesGoogleIdentity ? '' : _password.text,
      );
      if (mounted) Navigator.pop(context);
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Conta excluída. Seus dados pessoais foram apagados e o '
            'consentimento foi revogado.',
          ),
        ),
      );
    } on Object catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final googleIdentity = ref.watch(appControllerProvider).usesGoogleIdentity;
    return AlertDialog(
      title: const Text('Excluir minha conta'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Isto revoga o seu consentimento e apaga nome, e-mail, '
              'telefone e a conta de acesso. Suas viagens antigas continuam '
              'no histórico do transporte, sem identificar você. Não dá para '
              'desfazer.',
            ),
            const SizedBox(height: 12),
            if (googleIdentity)
              const Text(
                'Confirme sua identidade na conta Google para continuar.',
              )
            else
              TextField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Sua senha, para confirmar',
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _deleting ? null : () => Navigator.pop(context),
          child: const Text('Voltar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: theme.colorScheme.error,
            foregroundColor: theme.colorScheme.onError,
          ),
          onPressed: _deleting ? null : _delete,
          child: const Text('Excluir conta'),
        ),
      ],
    );
  }
}
