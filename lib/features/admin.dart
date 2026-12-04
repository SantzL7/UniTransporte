import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/backend.dart';
import '../data/controller.dart';
import '../data/models.dart';
import 'admin_management.dart';
import 'widgets.dart';

class AdminDashboardView extends ConsumerWidget {
  const AdminDashboardView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    final user = controller.currentUser;
    if (user == null) return const SizedBox.shrink();
    final backend = controller.backend;
    final stats = backend.dashboardStats(user.id);
    final pending = backend.pendingStudents(user.id).take(3).toList();
    final today = isoDate(toBahia(backend.clock.nowUtc()));
    final todayTrips =
        adminCatalogOf(ref).trips
            .where(
              (trip) =>
                  trip.serviceDate == today &&
                  trip.status != TripStatus.cancelled,
            )
            .toList()
          ..sort((a, b) => a.departureTime.compareTo(b.departureTime));
    final audit = backend.auditEntries(user.id).take(3).toList();
    final theme = Theme.of(context);

    return ScrollBody(
      children: [
        PageHeader(
          title: 'Painel administrativo',
          subtitle: 'Pendências, viagens de hoje e indicadores',
          action: IconButton(
            tooltip: 'Atualizar',
            onPressed: controller.isRefreshing || controller.pendingWrites
                ? null
                : () async {
                    try {
                      await controller.refreshData();
                    } on Object catch (error) {
                      if (context.mounted) showErrorSnack(context, error);
                    }
                  },
            icon: const Icon(Icons.refresh),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: StatTile(
                label: 'Cadastros pendentes',
                value: '${stats.pendingStudents}',
                icon: Icons.pending_actions_outlined,
                tone: stats.pendingStudents > 0
                    ? StatusTone.warning
                    : StatusTone.success,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: StatTile(
                label: 'Estudantes aprovados',
                value: '${stats.approvedStudents}',
                icon: Icons.verified_outlined,
                tone: StatusTone.success,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: StatTile(
                label: 'Confirmados na ida hoje',
                value: '${stats.confirmedOutbound}',
                icon: Icons.wb_sunny_outlined,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: StatTile(
                label: 'Confirmados na volta hoje',
                value: '${stats.confirmedInbound}',
                icon: Icons.nightlight_outlined,
                tone: StatusTone.warning,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: StatTile(
                label: 'Presenças registradas hoje',
                value: '${stats.presentToday}',
                icon: Icons.how_to_reg_outlined,
                tone: StatusTone.success,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: StatTile(
                label: 'Faltas registradas hoje',
                value: '${stats.absentToday}',
                icon: Icons.person_off_outlined,
                tone: StatusTone.danger,
              ),
            ),
          ],
        ),
        if (backend.deletionRequests(user.id).isNotEmpty) ...[
          const SizedBox(height: 16),
          SectionCard(
            title: 'Pedidos de exclusão de dados (LGPD)',
            subtitle:
                'Atenda em até 15 dias: exclua o cadastro e mantenha só o '
                'que a instituição for obrigada a guardar.',
            child: Column(
              children: [
                for (final requester in backend.deletionRequests(user.id))
                  Row(
                    children: [
                      Expanded(
                        child: InfoLine(
                          icon: Icons.person_remove_outlined,
                          label: requester.name,
                          value:
                              '${requester.email} · pedido em '
                              '${formatDateTime(requester.deletionRequestedAtUtc!)}',
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          final confirmed = await confirmAction(
                            context,
                            title: 'Excluir dados de ${requester.name}?',
                            message:
                                'Nome, e-mail, telefone e comprovantes serão '
                                'apagados e o acesso será removido. O '
                                'histórico de viagens fica anônimo. Não dá '
                                'para desfazer. Depois, exclua também a conta '
                                'em Authentication, no console do Firebase.',
                            confirmLabel: 'Excluir dados',
                            destructive: true,
                          );
                          if (!confirmed || !context.mounted) return;
                          try {
                            await ref
                                .read(appControllerProvider.notifier)
                                .completeDataDeletion(requester.id);
                            if (!context.mounted) return;
                            showSuccessSnack(
                              context,
                              'Dados excluídos. Remova também a conta em '
                              'Authentication no console.',
                            );
                          } on Object catch (error) {
                            if (context.mounted) showErrorSnack(context, error);
                          }
                        },
                        child: const Text('Concluir exclusão'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        SectionCard(
          title: 'Fila de aprovação',
          subtitle: '${stats.pendingStudents} solicitação(ões) aguardando',
          trailing: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const DetailScaffold(
                  title: 'Aprovações',
                  child: ApprovalsView(),
                ),
              ),
            ),
            child: const Text('Abrir fila'),
          ),
          child: pending.isEmpty
              ? const EmptyState(
                  icon: Icons.task_alt,
                  title: 'Nenhuma pendência',
                  message: 'Todos os cadastros foram analisados.',
                )
              : Column(
                  children: pending
                      .map(
                        (student) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            child: Text(
                              student.name.characters.first.toUpperCase(),
                            ),
                          ),
                          title: Text(student.name),
                          subtitle: Text(
                            '${_collegeName(adminCatalogOf(ref), student.collegeId)} · '
                            '${formatDateTime(student.createdAtUtc)}',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  ApprovalDetailScreen(studentId: student.id),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Viagens de hoje',
          trailing: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const TripsAdminScreen()),
            ),
            child: const Text('Gerenciar'),
          ),
          child: todayTrips.isEmpty
              ? const EmptyState(
                  icon: Icons.event_busy_outlined,
                  title: 'Nenhuma viagem hoje',
                  message: 'Crie as viagens do dia na gestão de viagens.',
                )
              : Column(
                  children: todayTrips
                      .map((trip) => _TodayTripRow(trip: trip))
                      .toList(),
                ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Ações rápidas',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                avatar: const Icon(Icons.directions_bus_outlined, size: 18),
                label: const Text('Viagens'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const TripsAdminScreen(),
                  ),
                ),
              ),
              ActionChip(
                avatar: const Icon(Icons.campaign_outlined, size: 18),
                label: const Text('Avisos'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const NoticesAdminScreen(),
                  ),
                ),
              ),
              ActionChip(
                avatar: const Icon(Icons.assessment_outlined, size: 18),
                label: const Text('Consultas'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ReportsScreen(),
                  ),
                ),
              ),
              ActionChip(
                avatar: const Icon(Icons.manage_accounts_outlined, size: 18),
                label: const Text('Gestão'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AdminManagementScreen(),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Auditoria recente',
          subtitle: 'Ações administrativas com autor e horário',
          trailing: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const AuditScreen()),
            ),
            child: const Text('Ver tudo'),
          ),
          child: audit.isEmpty
              ? Text(
                  'Nenhuma ação registrada.',
                  style: theme.textTheme.bodySmall,
                )
              : Column(
                  children: audit
                      .map(
                        (entry) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          leading: const Icon(Icons.history, size: 20),
                          title: Text(entry.action),
                          subtitle: Text(
                            '${entry.actorName} · ${formatDateTime(entry.recordedAtUtc)}',
                          ),
                        ),
                      )
                      .toList(),
                ),
        ),
      ],
    );
  }

  String _collegeName(AdminCatalog data, String? collegeId) {
    if (collegeId == null) return 'Sem faculdade';
    for (final college in data.colleges) {
      if (college.id == collegeId) return college.name;
    }
    return 'Faculdade removida';
  }
}

class _TodayTripRow extends ConsumerWidget {
  const _TodayTripRow({required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    final info = controller.backend.tripInfo(
      requesterId: controller.currentUser!.id,
      tripId: trip.id,
    );
    final route = info.route;
    final confirmed = info.confirmedCount;
    final rollCall = info.rollCall;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          DirectionBadge(direction: trip.direction),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  route?.name ?? 'Rota',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${trip.departureTime} · $confirmed/${trip.seatLimit} '
                  'confirmados',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          StatusChip(
            label: (rollCall?.status ?? RollCallStatus.notStarted).label,
            tone: toneForRollCall(
              rollCall?.status ?? RollCallStatus.notStarted,
            ),
          ),
        ],
      ),
    );
  }
}

class ApprovalsView extends ConsumerWidget {
  const ApprovalsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    final user = controller.currentUser;
    if (user == null) return const SizedBox.shrink();
    final backend = controller.backend;
    final pending = backend.pendingStudents(user.id);
    final reviewed = backend.reviewedStudents(user.id).take(8).toList();
    final theme = Theme.of(context);

    return ScrollBody(
      children: [
        const PageHeader(
          title: 'Aprovações',
          subtitle: 'Revise dados e documentos antes de liberar o acesso',
        ),
        SectionCard(
          title: 'Aguardando análise',
          trailing: StatusChip(
            label: '${pending.length}',
            tone: pending.isEmpty ? StatusTone.success : StatusTone.warning,
          ),
          child: pending.isEmpty
              ? const EmptyState(
                  icon: Icons.task_alt,
                  title: 'Fila vazia',
                  message: 'Nenhum cadastro aguarda análise.',
                )
              : Column(
                  children: pending
                      .map(
                        (student) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Card(
                            color: theme.colorScheme.surfaceContainerLowest,
                            child: ListTile(
                              leading: CircleAvatar(
                                child: Text(
                                  student.name.characters.first.toUpperCase(),
                                ),
                              ),
                              title: Text(student.name),
                              subtitle: Text(
                                '${_college(adminCatalogOf(ref), student.collegeId)}'
                                '\n${formatDateTime(student.createdAtUtc)}',
                              ),
                              isThreeLine: true,
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => ApprovalDetailScreen(
                                    studentId: student.id,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Revisões recentes',
          child: reviewed.isEmpty
              ? const EmptyState(
                  icon: Icons.history,
                  title: 'Sem revisões',
                  message: 'As decisões aparecerão aqui.',
                )
              : Column(
                  children: reviewed
                      .map(
                        (student) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            student.status == AccountStatus.approved
                                ? Icons.verified_outlined
                                : Icons.error_outline,
                            color: student.status == AccountStatus.approved
                                ? successColor
                                : theme.colorScheme.error,
                          ),
                          title: Text(student.name),
                          subtitle: Text(
                            student.status == AccountStatus.rejected
                                ? student.rejectionReason ??
                                      'Rejeitado sem motivo registrado.'
                                : 'Aprovado em '
                                      '${formatDateTime(student.reviewedAtUtc ?? student.updatedAtUtc)}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: StatusChip(
                            label: student.status.label,
                            icon: iconForAccount(student.status),
                            tone: toneForAccount(student.status),
                          ),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  ApprovalDetailScreen(studentId: student.id),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
        ),
      ],
    );
  }

  String _college(AdminCatalog data, String? collegeId) {
    for (final college in data.colleges) {
      if (college.id == collegeId) return college.name;
    }
    return 'Sem faculdade';
  }
}

class ApprovalDetailScreen extends ConsumerWidget {
  const ApprovalDetailScreen({super.key, required this.studentId});

  final String studentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    final admin = controller.currentUser;
    if (admin == null) return const SizedBox.shrink();
    final backend = controller.backend;
    final students = adminCatalogOf(ref).users
        .where((user) => user.id == studentId)
        .toList();
    if (students.isEmpty) {
      return const DetailScaffold(
        title: 'Cadastro',
        child: EmptyState(
          icon: Icons.search_off,
          title: 'Cadastro não encontrado',
          message: 'Volte para a fila de aprovação.',
        ),
      );
    }
    final student = students.first;
    final college = adminCatalogOf(ref).colleges
        .where((item) => item.id == student.collegeId)
        .toList()
        .firstOrNull;
    final documents = backend.documentsFor(
      requesterId: admin.id,
      studentId: student.id,
    );
    final theme = Theme.of(context);
    final canReview = student.status == AccountStatus.pending;

    Future<void> approve() async {
      final confirmed = await confirmAction(
        context,
        title: 'Aprovar cadastro?',
        message:
            'O estudante passa a acessar as viagens da faculdade vinculada. '
            'A ação será registrada na auditoria.',
        confirmLabel: 'Aprovar',
      );
      if (!confirmed || !context.mounted) return;
      try {
        await controller.mutateAndPersist(
          () => backend.reviewStudent(
            adminId: admin.id,
            studentId: student.id,
            approve: true,
          ),
          operationKey: 'review:${student.id}:approve',
        );
        if (!context.mounted) return;
        if (context.mounted) {
          showSuccessSnack(context, 'Cadastro aprovado.');
          Navigator.pop(context);
        }
      } on Object catch (error) {
        if (context.mounted) showErrorSnack(context, error);
      }
    }

    Future<void> reject() async {
      final reason = await showDialog<String>(
        context: context,
        builder: (context) => const _RejectionDialog(),
      );
      if (reason == null || !context.mounted) return;
      try {
        await controller.mutateAndPersist(
          () => backend.reviewStudent(
            adminId: admin.id,
            studentId: student.id,
            approve: false,
            reason: reason,
          ),
          operationKey: 'review:${student.id}:reject:$reason',
        );
        if (!context.mounted) return;
        if (context.mounted) {
          showSuccessSnack(context, 'Cadastro rejeitado com motivo.');
          Navigator.pop(context);
        }
      } on Object catch (error) {
        if (context.mounted) showErrorSnack(context, error);
      }
    }

    return DetailScaffold(
      title: 'Revisão de cadastro',
      bottomBar: canReview
          ? Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: controller.pendingWrites ? null : reject,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: theme.colorScheme.error,
                    ),
                    icon: const Icon(Icons.close),
                    label: const Text('Rejeitar'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: controller.pendingWrites ? null : approve,
                    icon: const Icon(Icons.check),
                    label: const Text('Aprovar'),
                  ),
                ),
              ],
            )
          : null,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          SectionCard(
            child: Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  child: Text(student.name.characters.first.toUpperCase()),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        student.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        student.email,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      StatusChip(
                        label: student.status.label,
                        icon: iconForAccount(student.status),
                        tone: toneForAccount(student.status),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (student.status == AccountStatus.rejected &&
              student.rejectionReason != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Motivo da rejeição: ${student.rejectionReason}',
                style: TextStyle(
                  color: theme.colorScheme.onErrorContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          SectionCard(
            title: 'Dados do cadastro',
            child: Column(
              children: [
                InfoLine(
                  icon: Icons.phone_outlined,
                  label: 'Telefone',
                  value: student.phone,
                ),
                InfoLine(
                  icon: Icons.school_outlined,
                  label: 'Faculdade',
                  value: college == null
                      ? 'Sem faculdade'
                      : '${college.name} · ${college.city}',
                ),
                InfoLine(
                  icon: Icons.calendar_today_outlined,
                  label: 'Solicitado em',
                  value: formatDateTime(student.createdAtUtc),
                ),
                InfoLine(
                  icon: Icons.verified_user_outlined,
                  label: 'Revisado por',
                  value: student.reviewedBy == null
                      ? 'Ainda não revisado'
                      : '${_nameOf(adminCatalogOf(ref), student.reviewedBy!)}'
                            ' · ${student.reviewedAtUtc == null ? '' : formatDateTime(student.reviewedAtUtc!)}',
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Documentos',
            subtitle: 'Acesso privado: titular e revisão administrativa',
            child: documents.isEmpty
                ? const EmptyState(
                    icon: Icons.folder_off_outlined,
                    title: 'Sem documentos',
                    message: 'O estudante ainda não anexou arquivos.',
                  )
                : Column(
                    children: documents
                        .map(
                          (doc) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              doc.status == DocumentStatus.approved
                                  ? Icons.verified_outlined
                                  : doc.status == DocumentStatus.rejected
                                  ? Icons.error_outline
                                  : Icons.description_outlined,
                              color: doc.status == DocumentStatus.approved
                                  ? successColor
                                  : doc.status == DocumentStatus.rejected
                                  ? theme.colorScheme.error
                                  : theme.colorScheme.primary,
                            ),
                            title: Text(doc.type.label),
                            subtitle: Text(
                              '${doc.fileName} · '
                              '${(doc.sizeBytes / 1024).toStringAsFixed(0)} KB',
                            ),
                            trailing: const Icon(Icons.open_in_new, size: 18),
                            onTap: () => _viewDocument(
                              context,
                              backend.documentContent(
                                requesterId: admin.id,
                                documentId: doc.id,
                              ),
                              doc,
                            ),
                          ),
                        )
                        .toList(),
                  ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Critérios de aprovação',
            child: Text(
              'Confirme que o documento com foto corresponde ao titular, que '
              'o comprovante de matrícula é da faculdade selecionada e que o '
              'comprovante de residência está legível. Em caso de dúvida, '
              'rejeite informando o motivo — ele ficará visível ao estudante.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _nameOf(AdminCatalog data, String userId) {
    for (final user in data.users) {
      if (user.id == userId) return user.name;
    }
    return 'Administração';
  }

  Future<void> _viewDocument(
    BuildContext context,
    Future<List<int>> content,
    StudentDocument document,
  ) async {
    final List<int> raw;
    try {
      raw = await content;
    } on Object catch (error) {
      if (context.mounted) showErrorSnack(context, error);
      return;
    }
    if (!context.mounted) return;
    final bytes = Uint8List.fromList(raw);
    final isImage = document.mimeType.startsWith('image/');
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(document.type.label),
        content: SizedBox(
          width: 420,
          child: isImage
              ? Image.memory(bytes, fit: BoxFit.contain)
              : SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${document.fileName}\n'
                        '${document.mimeType} · '
                        '${(document.sizeBytes / 1024).toStringAsFixed(1)} KB',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        utf8.decode(bytes, allowMalformed: true),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
  }
}

class _RejectionDialog extends StatefulWidget {
  const _RejectionDialog();

  @override
  State<_RejectionDialog> createState() => _RejectionDialogState();
}

class _RejectionDialogState extends State<_RejectionDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.length < 5) {
      setState(() => _error = 'Descreva o motivo com pelo menos 5 caracteres.');
      return;
    }
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Rejeitar cadastro'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'O motivo ficará visível ao estudante e será registrado na '
            'auditoria.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            maxLines: 3,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Motivo da rejeição',
              errorText: _error,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: _submit,
          child: const Text('Rejeitar'),
        ),
      ],
    );
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
