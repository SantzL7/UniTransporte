import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../data/backend.dart';
import '../data/controller.dart';
import '../data/models.dart';
import '../data/store.dart';
import 'auth.dart';
import 'common.dart';
import 'widgets.dart';

class StudentHomeView extends ConsumerWidget {
  const StudentHomeView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    final user = controller.currentUser;
    if (user == null) return const SizedBox.shrink();
    final backend = controller.backend;
    final now = backend.clock.nowUtc();
    final today = isoDate(toBahia(now));

    if (user.status != AccountStatus.approved) {
      return _RegistrationStatusView(user: user);
    }

    final trips = backend.eligibleTrips(user.id);
    final todayTrips = trips
        .where((trip) => trip.serviceDate == today)
        .toList();
    final nextTrips = trips
        .where((trip) => trip.serviceDate != today)
        .take(2)
        .toList();
    final notices = backend.noticesFor(user).take(2).toList();
    final authorName = backend.noticeAuthorNames(user);

    return ScrollBody(
      children: [
        PageHeader(
          title: 'Olá, ${user.name.split(' ').first}',
          subtitle: formatDateLong(now),
        ),
        if (todayTrips.isEmpty)
          SectionCard(
            child: EmptyState(
              icon: Icons.event_busy_outlined,
              title: 'Nenhuma viagem para hoje',
              message:
                  'As próximas viagens confirmadas pela administração '
                  'aparecerão aqui.',
            ),
          )
        else ...[
          Text(
            'Viagens de hoje',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          ...todayTrips.map(
            (trip) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: StudentTripCard(trip: trip),
            ),
          ),
        ],
        if (nextTrips.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            'Próximas viagens',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          ...nextTrips.map(
            (trip) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: StudentTripCard(trip: trip, compact: true),
            ),
          ),
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                'Avisos recentes',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const DetailScaffold(
                    title: 'Avisos',
                    child: NoticesView(),
                  ),
                ),
              ),
              child: const Text('Ver todos'),
            ),
          ],
        ),
        if (notices.isEmpty)
          const SectionCard(
            child: EmptyState(
              icon: Icons.campaign_outlined,
              title: 'Sem avisos no momento',
              message: 'Comunicados da administração aparecerão aqui.',
            ),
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

class _RegistrationStatusView extends ConsumerWidget {
  const _RegistrationStatusView({required this.user});

  final UserAccount user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final backend = ref.watch(backendProvider);
    final docs = backend.documentsFor(requesterId: user.id, studentId: user.id);
    final rejected = user.status == AccountStatus.rejected;
    final theme = Theme.of(context);

    return ScrollBody(
      children: [
        PageHeader(
          title: 'Olá, ${user.name.split(' ').first}',
          subtitle: 'Acompanhe a análise do seu cadastro',
        ),
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: rejected
                          ? theme.colorScheme.errorContainer
                          : theme.colorScheme.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      rejected ? Icons.error_outline : Icons.hourglass_top,
                      color: rejected
                          ? theme.colorScheme.onErrorContainer
                          : theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          rejected
                              ? 'Cadastro rejeitado'
                              : 'Cadastro em análise',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          rejected
                              ? 'Corrija as informações e reenvie para análise.'
                              : 'As viagens serão liberadas após a aprovação.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (rejected && user.rejectionReason != null) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Motivo: ${user.rejectionReason}',
                    style: TextStyle(
                      color: theme.colorScheme.onErrorContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              if (docs.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Documentos',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              ...docs.map(
                (doc) => InfoLine(
                  icon: doc.status == DocumentStatus.approved
                      ? Icons.verified_outlined
                      : doc.status == DocumentStatus.rejected
                      ? Icons.error_outline
                      : Icons.schedule_outlined,
                  label: doc.type.label,
                  value:
                      '${switch (doc.status) {
                        DocumentStatus.approved => 'Aprovado',
                        DocumentStatus.rejected => 'Rejeitado',
                        DocumentStatus.pending => 'Em análise',
                      }} · ${doc.fileName}',
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SignupScreen(editingStudentId: user.id),
                  ),
                ),
                icon: const Icon(Icons.edit_note),
                label: Text(
                  rejected ? 'Corrigir e reenviar' : 'Atualizar dados',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const SectionCard(
          title: 'O que acontece depois?',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InfoLine(
                icon: Icons.fact_check_outlined,
                label: '1. Revisão',
                value: documentsEnabled
                    ? 'A administração confere seus dados e documentos.'
                    : 'A administração confere seus dados com a faculdade.',
              ),
              InfoLine(
                icon: Icons.notifications_active_outlined,
                label: '2. Resultado',
                value: 'A aprovação libera as viagens; a rejeição mostra o motivo.',
              ),
              InfoLine(
                icon: Icons.directions_bus_outlined,
                label: '3. Viagens',
                value: 'Com o cadastro aprovado, confirme ida e volta na Home.',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class StudentTripsView extends ConsumerStatefulWidget {
  const StudentTripsView({super.key});

  @override
  ConsumerState<StudentTripsView> createState() => _StudentTripsViewState();
}

class _StudentTripsViewState extends ConsumerState<StudentTripsView> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(appControllerProvider);
    final user = controller.currentUser;
    if (user == null) return const SizedBox.shrink();
    final backend = controller.backend;
    final approved = user.status == AccountStatus.approved;
    final upcoming = approved ? backend.eligibleTrips(user.id) : const <Trip>[];
    final history = approved
        ? backend.studentHistory(requesterId: user.id, studentId: user.id)
        : const <StudentHistoryEntry>[];

    return ScrollBody(
      children: [
        const PageHeader(
          title: 'Viagens',
          subtitle: 'Confirmações, presença e histórico',
        ),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(
              value: 0,
              label: Text('Próximas'),
              icon: Icon(Icons.event_available_outlined),
            ),
            ButtonSegment(
              value: 1,
              label: Text('Histórico'),
              icon: Icon(Icons.history),
            ),
          ],
          selected: {_tab},
          onSelectionChanged: (value) => setState(() => _tab = value.first),
        ),
        const SizedBox(height: 12),
        if (!approved)
          const SectionCard(
            child: EmptyState(
              icon: Icons.lock_outline,
              title: 'Viagens bloqueadas',
              message:
                  'A aprovação do cadastro é necessária para confirmar '
                  'ida e volta.',
            ),
          )
        else if (_tab == 0)
          ..._buildUpcoming(upcoming)
        else
          ..._buildHistory(history),
      ],
    );
  }

  List<Widget> _buildUpcoming(List<Trip> trips) {
    if (trips.isEmpty) {
      return const [
        SectionCard(
          child: EmptyState(
            icon: Icons.event_busy_outlined,
            title: 'Nenhuma viagem disponível',
            message:
                'A administração ainda não publicou viagens para a sua '
                'faculdade.',
          ),
        ),
      ];
    }
    final grouped = <String, List<Trip>>{};
    for (final trip in trips) {
      grouped.putIfAbsent(trip.serviceDate, () => []).add(trip);
    }
    return [
      for (final entry in grouped.entries) ...[
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 8),
          child: Text(
            formatServiceDateLong(entry.key),
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        ...entry.value.map(
          (trip) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: StudentTripCard(trip: trip),
          ),
        ),
      ],
    ];
  }

  List<Widget> _buildHistory(List<StudentHistoryEntry> history) {
    if (history.isEmpty) {
      return const [
        SectionCard(
          child: EmptyState(
            icon: Icons.history_toggle_off,
            title: 'Sem histórico ainda',
            message: 'Suas confirmações e presenças aparecerão aqui.',
          ),
        ),
      ];
    }
    return history
        .map(
          (entry) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _HistoryCard(entry: entry),
          ),
        )
        .toList();
  }
}

class _HistoryCard extends ConsumerWidget {
  const _HistoryCard({required this.entry});

  final StudentHistoryEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = entry.trip;
    final attendance = entry.attendance;
    final status = attendance?.status ?? AttendanceStatus.notChecked;
    final theme = Theme.of(context);

    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    DirectionBadge(direction: trip.direction),
                    StatusChip(
                      label: entry.confirmation.walkIn
                          ? 'Sem confirmação'
                          : entry.confirmation.status ==
                                ConfirmationStatus.confirmed
                          ? 'Confirmado'
                          : 'Cancelado',
                      icon:
                          entry.confirmation.status ==
                              ConfirmationStatus.confirmed
                          ? Icons.check_circle_outline
                          : Icons.remove_circle_outline,
                      tone:
                          entry.confirmation.status ==
                              ConfirmationStatus.confirmed
                          ? StatusTone.success
                          : StatusTone.neutral,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatServiceDate(trip.serviceDate),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            entry.routeName ?? 'Rota não encontrada',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Saída ${trip.departureTime}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              StatusChip(
                label: 'Presença: ${status.label}',
                icon: iconForAttendance(status),
                tone: toneForAttendance(status),
              ),
              if (trip.status == TripStatus.cancelled)
                const StatusChip(
                  label: 'Viagem cancelada',
                  icon: Icons.block,
                  tone: StatusTone.danger,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class StudentTripCard extends ConsumerWidget {
  const StudentTripCard({super.key, required this.trip, this.compact = false});

  final Trip trip;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    final user = controller.currentUser;
    if (user == null) return const SizedBox.shrink();
    final backend = controller.backend;
    final info = backend.tripInfo(requesterId: user.id, tripId: trip.id);
    final route = info.route;
    final bus = info.bus;
    final driver = info.driver;
    final college = info.college;
    final mine = backend.studentTripStatus(
      requesterId: user.id,
      tripId: trip.id,
      studentId: user.id,
    );
    final confirmation = mine.confirmation;
    final attendance = mine.attendance;
    final now = backend.clock.nowUtc();
    final theme = Theme.of(context);

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => StudentTripDetailScreen(tripId: trip.id),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Wrap: com texto ampliado, os selos descem para a linha de
              // baixo em vez de estourar a largura.
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  DirectionBadge(direction: trip.direction),
                  if (trip.status == TripStatus.cancelled)
                    const StatusChip(
                      label: 'Cancelada',
                      icon: Icons.block,
                      tone: StatusTone.danger,
                    ),
                  if (confirmation?.status == ConfirmationStatus.confirmed)
                    const StatusChip(
                      label: 'Confirmado',
                      icon: Icons.check_circle_outline,
                      tone: StatusTone.success,
                    )
                  else if (attendance != null)
                    StatusChip(
                      label: attendance.status.label,
                      icon: iconForAttendance(attendance.status),
                      tone: toneForAttendance(attendance.status),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                route?.name ?? 'Rota',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${formatServiceDateLong(trip.serviceDate)} · saída '
                '${trip.departureTime}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (!compact) ...[
                const SizedBox(height: 10),
                InfoLine(
                  icon: Icons.timer_outlined,
                  label: 'Limite para confirmar',
                  value:
                      '${formatDateTime(trip.boardingDeadlineUtc)} · '
                      '${deadlineLabel(trip.boardingDeadlineUtc, now)}',
                ),
                InfoLine(
                  icon: Icons.directions_bus_outlined,
                  label: 'Ônibus e motorista',
                  value: '${bus?.plate ?? '—'} · ${driver?.name ?? '—'}',
                ),
                InfoLine(
                  icon: Icons.event_seat_outlined,
                  label: 'Vagas',
                  value: _vacancyLabel(info.confirmedCount, trip.seatLimit),
                ),
                if (college != null)
                  InfoLine(
                    icon: Icons.school_outlined,
                    label: 'Faculdade atendida',
                    value: '${college.name} · ${college.city}',
                  ),
              ],
              if (trip.notes != null && trip.notes!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  trip.notes!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontStyle: FontStyle.italic,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              _StudentTripActions(trip: trip),
            ],
          ),
        ),
      ),
    );
  }
}

class _StudentTripActions extends ConsumerWidget {
  const _StudentTripActions({required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    final user = controller.currentUser;
    if (user == null) return const SizedBox.shrink();
    final backend = controller.backend;
    final confirmation = backend
        .studentTripStatus(
          requesterId: user.id,
          tripId: trip.id,
          studentId: user.id,
        )
        .confirmation;
    final now = backend.clock.nowUtc();
    final open = now.isBefore(trip.boardingDeadlineUtc);
    final isConfirmed = confirmation?.status == ConfirmationStatus.confirmed;

    if (trip.status == TripStatus.cancelled) {
      return Text(
        'Viagem cancelada pela administração. O histórico foi preservado.',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.error,
          fontWeight: FontWeight.w600,
        ),
      );
    }
    if (!open) {
      return Text(
        'Prazo encerrado. Alterações só podem ser feitas pela administração.',
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      );
    }

    Future<void> confirm() async {
      try {
        await controller.mutateAndPersist(
          () => backend.confirmTrip(studentId: user.id, tripId: trip.id),
          operationKey: 'confirm:${trip.id}:${user.id}',
        );
        if (!context.mounted) return;
        showSuccessSnack(context, '${trip.direction.label} confirmada.');
      } on Object catch (error) {
        if (context.mounted) showErrorSnack(context, error);
      }
    }

    Future<void> cancel() async {
      final confirmed = await confirmAction(
        context,
        title: 'Cancelar ${trip.direction.label.toLowerCase()}?',
        message:
            'A confirmação deste trecho será cancelada. O outro trecho, se '
            'confirmado, permanece inalterado.',
        confirmLabel: 'Cancelar confirmação',
        destructive: true,
      );
      if (!confirmed || !context.mounted) return;
      try {
        await controller.mutateAndPersist(
          () => backend.cancelConfirmation(studentId: user.id, tripId: trip.id),
          operationKey: 'cancel-confirmation:${trip.id}:${user.id}',
        );
        if (!context.mounted) return;
        showSuccessSnack(
          context,
          '${trip.direction.label} cancelada. Você pode reconfirmar dentro do prazo.',
        );
      } on Object catch (error) {
        if (context.mounted) showErrorSnack(context, error);
      }
    }

    if (isConfirmed) {
      return Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // Ícone embutido no texto: quebra a linha com texto ampliado.
          Text.rich(
            TextSpan(
              children: [
                const WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(
                    padding: EdgeInsets.only(right: 6),
                    child: Icon(
                      Icons.check_circle,
                      size: 18,
                      color: successColor,
                    ),
                  ),
                ),
                TextSpan(
                  text:
                      'Você confirmou esta '
                      '${trip.direction.label.toLowerCase()}.',
                ),
              ],
            ),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          TextButton(
            onPressed: controller.pendingWrites ? null : cancel,
            child: Text('Cancelar ${trip.direction.label.toLowerCase()}'),
          ),
        ],
      );
    }

    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: controller.pendingWrites ? null : confirm,
        icon: Icon(
          trip.direction == TripDirection.outbound
              ? Icons.wb_sunny_outlined
              : Icons.nightlight_outlined,
        ),
        label: Text('Confirmar ${trip.direction.label.toLowerCase()}'),
      ),
    );
  }
}

class StudentTripDetailScreen extends ConsumerWidget {
  const StudentTripDetailScreen({super.key, required this.tripId});

  final String tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    final user = controller.currentUser;
    if (user == null) return const SizedBox.shrink();
    final backend = controller.backend;
    TripInfo? info;
    try {
      info = backend.tripInfo(requesterId: user.id, tripId: tripId);
    } on AppException {
      info = null;
    }
    if (info == null) {
      return const DetailScaffold(
        title: 'Viagem',
        child: EmptyState(
          icon: Icons.search_off,
          title: 'Viagem não encontrada',
          message: 'Atualize a lista e tente novamente.',
        ),
      );
    }
    final trip = info.trip;
    final route = info.route;
    final bus = info.bus;
    final driver = info.driver;
    final college = info.college;
    final now = backend.clock.nowUtc();
    final theme = Theme.of(context);

    return DetailScaffold(
      title: '${trip.direction.label} · ${formatServiceDate(trip.serviceDate)}',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Wrap: com texto ampliado, o selo desce para a linha de baixo.
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    DirectionBadge(direction: trip.direction),
                    StatusChip(
                      label: trip.status.label,
                      tone: trip.status == TripStatus.cancelled
                          ? StatusTone.danger
                          : StatusTone.info,
                      icon: trip.status == TripStatus.cancelled
                          ? Icons.block
                          : Icons.event_available_outlined,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  route?.name ?? 'Rota',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  formatServiceDateLong(trip.serviceDate),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                InfoLine(
                  icon: Icons.schedule,
                  label: 'Saída',
                  value: trip.departureTime,
                ),
                InfoLine(
                  icon: Icons.timer_outlined,
                  label: 'Limite para confirmar',
                  value:
                      '${formatDateTime(trip.boardingDeadlineUtc)} · '
                      '${deadlineLabel(trip.boardingDeadlineUtc, now)}',
                ),
                InfoLine(
                  icon: Icons.directions_bus_outlined,
                  label: 'Ônibus',
                  value: '${bus?.plate ?? '—'} · ${bus?.model ?? ''}',
                ),
                InfoLine(
                  icon: Icons.person_outline,
                  label: 'Motorista',
                  value: '${driver?.name ?? '—'} · ${driver?.phone ?? ''}',
                ),
                if (college != null)
                  InfoLine(
                    icon: Icons.school_outlined,
                    label: 'Faculdade',
                    value: '${college.name} · ${college.city}',
                  ),
                if (trip.notes != null && trip.notes!.isNotEmpty)
                  InfoLine(
                    icon: Icons.sticky_note_2_outlined,
                    label: 'Observação',
                    value: trip.notes,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Pontos e horários de referência',
            child: Column(
              children: [
                if (route != null)
                  ...route.stops.map(
                    (stop) => InfoLine(
                      icon: Icons.place_outlined,
                      label: 'Ponto ${stop.order}',
                      value: _stopLabel(stop, route, trip),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _StudentTripActions(trip: trip),
        ],
      ),
    );
  }
}

String _stopLabel(Stop stop, BusRoute route, Trip trip) {
  final time = stopTimeForTrip(
    stopTime: stop.time,
    firstStopTime: route.stops.isEmpty ? null : route.stops.first.time,
    departureTime: trip.departureTime,
  );
  return time == null ? stop.name : '${stop.name} · $time';
}

String _vacancyLabel(int confirmed, int limit) {
  final free = limit - confirmed;
  if (free <= 0) return 'Lotada · $confirmed de $limit lugares confirmados';
  return '$free livre(s) · $confirmed de $limit lugares confirmados';
}
