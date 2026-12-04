import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/config.dart';
import '../data/backend.dart';
import '../data/controller.dart';
import '../data/models.dart';
import '../data/seed.dart';
import '../data/store.dart';
import 'help.dart';
import 'widgets.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  bool _submitting = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    try {
      await ref
          .read(appControllerProvider.notifier)
          .signIn(_email.text.trim(), _password.text);
    } on Object catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _forgotPassword() async {
    final email = TextEditingController(text: _email.text.trim());
    final send = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Redefinir senha'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enviaremos um link para redefinir a senha, se houver uma '
              'conta com este e-mail.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'E-mail'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Voltar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Enviar link'),
          ),
        ],
      ),
    );
    final address = email.text.trim();
    email.dispose();
    if (send != true || !mounted) return;
    if (!address.contains('@')) {
      showErrorSnack(context, const AppException('Informe um e-mail válido.'));
      return;
    }
    try {
      await ref.read(appControllerProvider.notifier).sendPasswordReset(address);
      if (mounted) {
        showSuccessSnack(
          context,
          'Se houver conta com este e-mail, o link de redefinição foi enviado.',
        );
      }
    } on Object catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _signInWithGoogle() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      await ref.read(appControllerProvider).signInWithGoogle();
    } on Object catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// Só em builds de desenvolvimento: preenche as credenciais fictícias.
  void _fillDemo(UserAccount user) {
    if (!demoMode) return;
    _email.text = user.email;
    _password.text = demoPasswordFor(user.role);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final backend = ref.watch(backendProvider);
    final controller = ref.watch(appControllerProvider);
    // Vazio em release: o backend só expõe as contas fictícias em debug.
    final demoAccounts = demoMode
        ? backend.demoAccounts()
        : const <UserAccount>[];
    final demoUsers = demoAccounts
        .where((user) => user.role != UserRole.driver)
        .toList();
    final demoDrivers = demoAccounts
        .where((user) => user.role == UserRole.driver)
        .take(1);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: AppLogo(size: 76)),
                  const SizedBox(height: 18),
                  Text(
                    'UniTransporte',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Transporte universitário Ipirá · Feira de Santana',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 28),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Entrar',
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _email,
                              keyboardType: TextInputType.emailAddress,
                              autofillHints: const [AutofillHints.email],
                              decoration: const InputDecoration(
                                labelText: 'E-mail',
                                prefixIcon: Icon(Icons.alternate_email),
                              ),
                              validator: (value) {
                                final text = value?.trim() ?? '';
                                if (!text.contains('@') ||
                                    !text.contains('.')) {
                                  return 'Informe um e-mail válido.';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _password,
                              obscureText: _obscure,
                              autofillHints: const [AutofillHints.password],
                              onFieldSubmitted: (_) => _submit(),
                              decoration: InputDecoration(
                                labelText: 'Senha',
                                prefixIcon: const Icon(Icons.lock_outline),
                                suffixIcon: IconButton(
                                  tooltip: _obscure
                                      ? 'Mostrar senha'
                                      : 'Ocultar senha',
                                  onPressed: () =>
                                      setState(() => _obscure = !_obscure),
                                  icon: Icon(
                                    _obscure
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                ),
                              ),
                              validator: (value) => (value ?? '').length < 6
                                  ? 'A senha deve ter pelo menos 6 caracteres.'
                                  : null,
                            ),
                            const SizedBox(height: 18),
                            FilledButton.icon(
                              onPressed: _submitting ? null : _submit,
                              icon: _submitting
                                  ? const SizedBox.square(
                                      dimension: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.login),
                              label: Text(_submitting ? 'Entrando…' : 'Entrar'),
                            ),
                            if (controller.supportsGoogleSignIn) ...[
                              const SizedBox(height: 8),
                              OutlinedButton.icon(
                                onPressed: _submitting
                                    ? null
                                    : _signInWithGoogle,
                                icon: const Icon(Icons.account_circle_outlined),
                                label: const Text('Entrar com Google'),
                              ),
                            ],
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              children: [
                                TextButton.icon(
                                  onPressed: () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => const HelpScreen(),
                                    ),
                                  ),
                                  icon: const Icon(Icons.help_outline),
                                  label: const Text('Como funciona'),
                                ),
                                TextButton(
                                  onPressed: _forgotPassword,
                                  child: const Text('Esqueci minha senha'),
                                ),
                              ],
                            ),
                            OutlinedButton.icon(
                              onPressed: () => context.push('/cadastro'),
                              icon: const Icon(Icons.person_add_alt_1_outlined),
                              label: const Text('Criar conta de estudante'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (demoAccounts.isNotEmpty) const SizedBox(height: 16),
                  if (demoAccounts.isNotEmpty)
                    Card(
                      child: ExpansionTile(
                        shape: const Border(),
                        leading: Icon(
                          Icons.science_outlined,
                          color: theme.colorScheme.primary,
                        ),
                        title: const Text('Contas de demonstração'),
                        subtitle: const Text(
                          'Dados fictícios para testar os três perfis',
                        ),
                        childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                        children: [
                          ...demoUsers.map(
                            (user) => ListTile(
                              dense: true,
                              leading: Icon(_roleIcon(user.role)),
                              title: Text(user.name),
                              subtitle: Text(
                                '${user.role.label} · ${user.status.label}',
                              ),
                              trailing: const Icon(Icons.touch_app_outlined),
                              onTap: () => _fillDemo(user),
                            ),
                          ),
                          ...demoDrivers.map(
                            (user) => ListTile(
                              dense: true,
                              leading: Icon(_roleIcon(user.role)),
                              title: Text(user.name),
                              subtitle: Text(
                                '${user.role.label} · ${user.email}',
                              ),
                              trailing: const Icon(Icons.touch_app_outlined),
                              onTap: () => _fillDemo(user),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                            child: Text(
                              'Toque em uma conta para preencher o e-mail e a '
                              'senha. Depois confirme em Entrar.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  IconData _roleIcon(UserRole role) => switch (role) {
    UserRole.student => Icons.school_outlined,
    UserRole.driver => Icons.directions_bus_outlined,
    UserRole.admin => Icons.admin_panel_settings_outlined,
  };
}

class SignupScreen extends ConsumerStatefulWidget {
  const SignupScreen({super.key, this.editingStudentId});

  final String? editingStudentId;

  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends ConsumerState<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final Map<DocumentType, PickedDocument> _picked = {};
  bool _consent = false;
  String? _collegeId;
  bool _obscure = true;
  bool _submitting = false;
  bool _prefilled = false;

  bool get _editing => widget.editingStudentId != null;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  void _prefill(UserAccount student) {
    if (_prefilled) return;
    _prefilled = true;
    _name.text = student.name;
    _email.text = student.email;
    _phone.text = student.phone;
    _collegeId = student.collegeId;
  }

  Future<void> _pick(DocumentType type) async {
    try {
      final file = await FilePicker.pickFile();
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        throw const AppException('Não foi possível ler o arquivo selecionado.');
      }
      if (bytes.length > 2 * 1024 * 1024) {
        throw const AppException('O arquivo deve ter no máximo 2 MB.');
      }
      setState(() {
        _picked[type] = PickedDocument(
          type: type,
          fileName: file.name,
          mimeType: _mimeFor(file.extension),
          bytes: bytes,
        );
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      showErrorSnack(
        context,
        AppException(
          error.code == 'explorer_not_found'
              ? 'Nenhum app de arquivos disponível neste aparelho para '
                    'selecionar o documento.'
              : 'Não foi possível abrir o seletor de arquivos.',
        ),
      );
    } on Object catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  String _mimeFor(String? extension) {
    return switch ((extension ?? '').toLowerCase()) {
      'pdf' => 'application/pdf',
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      _ => 'application/octet-stream',
    };
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!_formKey.currentState!.validate()) return;
    if (_collegeId == null) {
      showErrorSnack(context, const AppException('Selecione sua faculdade.'));
      return;
    }
    setState(() => _submitting = true);
    final controller = ref.read(appControllerProvider.notifier);
    final backend = ref.read(backendProvider);
    try {
      if (_editing) {
        await controller.mutateAndPersist(
          () => backend.updateStudentRegistration(
            studentId: widget.editingStudentId!,
            name: _name.text,
            phone: _phone.text,
            collegeId: _collegeId!,
            documents: _picked.values.toList(),
          ),
          operationKey: this,
        );
        if (!context.mounted) return;
        if (mounted) {
          showSuccessSnack(
            context,
            'Cadastro atualizado e enviado para nova análise.',
          );
          Navigator.pop(context);
        }
      } else {
        await controller.registerStudent(
          name: _name.text,
          email: _email.text,
          phone: _phone.text,
          password: _password.text,
          collegeId: _collegeId!,
          documents: _picked.values.toList(),
          privacyConsent: _consent,
          operationKey: this,
        );
        if (mounted) {
          showSuccessSnack(
            context,
            'Cadastro enviado. Acompanhe a aprovação na tela inicial.',
          );
          context.go('/');
        }
      }
    } on Object catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final backend = ref.watch(backendProvider);
    final controller = ref.watch(appControllerProvider);
    if (_editing) {
      // Só o próprio titular corrige o cadastro: usa a conta da sessão.
      final student = controller.currentUser;
      if (student != null && student.id == widget.editingStudentId) {
        _prefill(student);
      }
    }
    final colleges = backend.publicColleges();
    final existingDocs = _editing
        ? backend.documentsFor(
            requesterId: widget.editingStudentId!,
            studentId: widget.editingStudentId!,
          )
        : const <StudentDocument>[];

    return Scaffold(
      appBar: AppBar(title: Text(_editing ? 'Corrigir cadastro' : 'Cadastro')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!_editing) ...[
                      Text(
                        'Solicitação de cadastro',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'O acesso às viagens é liberado após a aprovação da '
                        'administração.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                    PendingChangeFields(
                      operationKey: this,
                      child: SectionCard(
                        title: 'Dados pessoais',
                        child: Column(
                          children: [
                            TextFormField(
                              controller: _name,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                labelText: 'Nome completo',
                                prefixIcon: Icon(Icons.person_outline),
                              ),
                              validator: (value) =>
                                  (value?.trim().length ?? 0) < 3
                                  ? 'Informe o nome completo.'
                                  : null,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _email,
                              enabled: !_editing,
                              keyboardType: TextInputType.emailAddress,
                              decoration: const InputDecoration(
                                labelText: 'E-mail',
                                prefixIcon: Icon(Icons.alternate_email),
                              ),
                              validator: (value) {
                                final text = value?.trim() ?? '';
                                if (!text.contains('@') ||
                                    !text.contains('.')) {
                                  return 'Informe um e-mail válido.';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _phone,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                labelText: 'Telefone com DDD',
                                prefixIcon: Icon(Icons.phone_outlined),
                              ),
                              validator: (value) =>
                                  (value ?? '')
                                          .replaceAll(RegExp(r'\D'), '')
                                          .length <
                                      10
                                  ? 'Informe um telefone com DDD.'
                                  : null,
                            ),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              initialValue: _collegeId,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Faculdade',
                                prefixIcon: Icon(Icons.school_outlined),
                              ),
                              items: colleges
                                  .map(
                                    (college) => DropdownMenuItem(
                                      value: college.id,
                                      child: Text(
                                        '${college.name} · ${college.city}',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (value) =>
                                  setState(() => _collegeId = value),
                              validator: (value) => value == null
                                  ? 'Selecione sua faculdade.'
                                  : null,
                            ),
                            if (!_editing) ...[
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _password,
                                obscureText: _obscure,
                                decoration: InputDecoration(
                                  labelText: 'Senha (mínimo 6 caracteres)',
                                  prefixIcon: const Icon(Icons.lock_outline),
                                  suffixIcon: IconButton(
                                    tooltip: _obscure
                                        ? 'Mostrar senha'
                                        : 'Ocultar senha',
                                    onPressed: () =>
                                        setState(() => _obscure = !_obscure),
                                    icon: Icon(
                                      _obscure
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                    ),
                                  ),
                                ),
                                validator: (value) => (value ?? '').length < 6
                                    ? 'A senha deve ter pelo menos 6 caracteres.'
                                    : null,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (documentsEnabled) ...[
                      const SizedBox(height: 14),
                      PendingChangeFields(
                        operationKey: this,
                        child: SectionCard(
                          title: 'Documentos',
                          subtitle:
                              'Arquivos ficam privados: apenas você e a equipe de '
                              'revisão podem acessar.',
                          child: Column(
                            children: [
                              if (demoMode) const _DemoPrivacyNotice(),
                              ...DocumentType.values.map((type) {
                                final picked = _picked[type];
                                final matches = existingDocs
                                    .where((doc) => doc.type == type)
                                    .toList();
                                final existing = matches.isEmpty
                                    ? null
                                    : matches.first;
                                final fileName =
                                    picked?.fileName ?? existing?.fileName;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Row(
                                    children: [
                                      Icon(
                                        picked != null || existing != null
                                            ? Icons.check_circle_outline
                                            : Icons.upload_file_outlined,
                                        color:
                                            picked != null || existing != null
                                            ? theme.colorScheme.primary
                                            : theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              type.label,
                                              style: theme.textTheme.bodyMedium
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                            Text(
                                              fileName ??
                                                  'Nenhum arquivo anexado',
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color: theme
                                                        .colorScheme
                                                        .onSurfaceVariant,
                                                  ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      TextButton(
                                        onPressed: () => _pick(type),
                                        child: Text(
                                          picked != null || existing != null
                                              ? 'Trocar'
                                              : 'Anexar',
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                          ),
                        ),
                      ),
                    ],
                    if (!_editing) ...[
                      const SizedBox(height: 14),
                      PendingChangeFields(
                        operationKey: this,
                        child: _ConsentTile(
                          value: _consent,
                          onChanged: (value) =>
                              setState(() => _consent = value),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: _submitting || (!_editing && !_consent)
                          ? null
                          : _submit,
                      icon: _submitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(_editing ? Icons.save_outlined : Icons.send),
                      label: Text(
                        _editing ? 'Salvar e reenviar' : 'Enviar cadastro',
                      ),
                    ),
                    if (controller.currentUser?.status ==
                        AccountStatus.rejected) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Após o reenvio, o cadastro volta para a fila de '
                        'análise.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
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

/// Na demonstração, ninguém deve anexar documento pessoal real.
class _DemoPrivacyNotice extends StatelessWidget {
  const _DemoPrivacyNotice();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.privacy_tip_outlined,
            color: theme.colorScheme.onTertiaryContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Versão de demonstração: anexe arquivos fictícios (uma foto '
              'qualquer ou um PDF de teste). Não envie documentos pessoais '
              'reais.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onTertiaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Aceite do termo de uso e privacidade (LGPD): o cadastro só é enviado com
/// o aceite, e o momento do aceite fica registrado no cadastro.
class _ConsentTile extends StatelessWidget {
  const _ConsentTile({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CheckboxListTile(
            value: value,
            onChanged: (checked) => onChanged(checked ?? false),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text(
              'Li e aceito o termo de uso e privacidade do UniTransporte.',
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => showPrivacyTerms(context),
              icon: const Icon(Icons.description_outlined, size: 18),
              label: const Text('Ler o termo'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Termo de uso e privacidade (LGPD) apresentado no cadastro e no perfil.
Future<void> showPrivacyTerms(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('Termo de uso e privacidade'),
    content: SingleChildScrollView(child: Text(privacyTermsText)),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Fechar'),
      ),
    ],
  ),
);

/// Texto do termo. Versão em [LocalBackend.privacyTermsVersion].
String get privacyTermsText {
  final contact = privacyContactEmail.isEmpty
      ? 'pelo canal informado pela equipe do projeto'
      : 'pelo e-mail $privacyContactEmail';
  return """
Versão 2026-12 · Piloto do transporte universitário Ipirá – Feira de Santana

Responsável pelos dados (controlador): $privacyController.
Encarregado de dados e contato para dúvidas e pedidos: $contact.

1. Para que usamos seus dados
Para organizar o transporte: confirmar sua ida e volta, montar a lista de embarque do motorista, registrar a presença e avisar mudanças de viagem. Não usamos seus dados para outra finalidade, nem para publicidade, e não os vendemos nem compartilhamos com terceiros.

2. Quais dados guardamos
Nome, e-mail, telefone, faculdade, suas confirmações e presenças, e a data em que você aceitou este termo. No piloto não pedimos documentos pessoais. A senha fica com o serviço de autenticação e não é vista pela equipe.

3. Quem vê seus dados
Você vê os seus. A administração do transporte vê o cadastro completo para aprovar o acesso e organizar as viagens. O motorista vê apenas o seu nome na lista das viagens dele. Outros estudantes não veem seus dados.

4. Onde ficam
No Firebase (Google), em servidores no Brasil (São Paulo), com acesso protegido por regras de segurança.

5. Por quanto tempo
Durante o piloto e enquanto você usar o transporte. Ao fim do piloto, ou quando você pedir, o cadastro é excluído; o histórico de viagens pode ser mantido sem identificar você.

6. Seus direitos (LGPD, art. 18)
Você pode consultar e corrigir seus dados no Perfil, pedir a exclusão em Perfil > Meus dados, revogar este consentimento e tirar dúvidas $contact.

Base legal: consentimento (LGPD, art. 7º, I) e execução do serviço de transporte que você solicitou (art. 7º, V).
""";
}
