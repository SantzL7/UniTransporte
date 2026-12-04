import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/backend.dart';
import '../data/controller.dart';
import '../data/models.dart';
import '../data/store.dart';
import 'widgets.dart';

class DriverTripsView extends ConsumerWidget {
  const DriverTripsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    final user = controller.currentUser;
    if (user == null) return const SizedBox.shrink();
    final backend = controller.backend;
    List<Trip> trips;
    try {
      trips = backend.driverTrips(user.id);
    } on Object catch (error) {
      return ScrollBody(
        children: [
          const PageHeader(title: 'Minhas viagens'),
          SectionCard(
            child: EmptyState(
              icon: Icons.no_transfer_outlined,
              title: 'Acesso operacional indisponível',
              message: error is AppException
                  ? error.message
                  : 'Procure a administração para verificar seu vínculo.',
            ),
          ),
        ],
      );
    }

    final today = isoDate(toBahia(backend.clock.nowUtc()));
    final todayTrips = trips
        .where((trip) => trip.serviceDate == today)
        .toList();
    final otherTrips = trips
        .where((trip) => trip.serviceDate != today)
        .toList();
    final inboundToday = todayTrips.where(
      (trip) => trip.direction == TripDirection.inbound,
    );
    final theme = Theme.of(context);

    return ScrollBody(
      children: [
        const PageHeader(
          title: 'Minhas viagens',
          subtitle: 'Rotas, confirmados e chamada dos trechos atribuídos',
        ),
        if (inboundToday.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: warningColor.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: warningColor.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                const Icon(Icons.nightlight_outlined, color: warningColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Prioridade na volta: confira todos os passageiros '
                    'confirmados antes de retornar a Ipirá.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: warningColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        if (todayTrips.isEmpty)
          const SectionCard(
            child: EmptyState(
              icon: Icons.event_busy_outlined,
              title: 'Nenhuma viagem hoje',
              message: 'As viagens atribuídas a você aparecerão aqui.',
            ),
          )
        else ...[
          Text(
            'Hoje',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          ...todayTrips.map(
            (trip) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _DriverTripCard(trip: trip),
            ),
          ),
        ],
        if (otherTrips.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            'Próximas',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          ...otherTrips.map(
            (trip) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _DriverTripCard(trip: trip),
            ),
          ),
        ],
      ],
    );
  }
}

class _DriverTripCard extends ConsumerWidget {
  const _DriverTripCard({required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    final user = controller.currentUser;
    if (user == null) return const SizedBox.shrink();
    final backend = controller.backend;
    final info = backend.tripInfo(requesterId: user.id, tripId: trip.id);
    final route = info.route;
    final bus = info.bus;
    final rollCall = info.rollCall;
    final status = rollCall?.status ?? RollCallStatus.notStarted;
    final confirmed = info.confirmedCount;
    final theme = Theme.of(context);

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => DriverTripDetailScreen(tripId: trip.id),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                runSpacing: 6,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      DirectionBadge(direction: trip.direction),
                      if (trip.direction == TripDirection.inbound)
                        const StatusChip(
                          label: 'Conferir volta',
                          icon: Icons.priority_high,
                          tone: StatusTone.warning,
                        ),
                    ],
                  ),
                  StatusChip(
                    label: status.label,
                    icon: switch (status) {
                      RollCallStatus.closed => Icons.task_alt,
                      RollCallStatus.open => Icons.play_circle_outline,
                      RollCallStatus.notStarted => Icons.pending_outlined,
                    },
                    tone: toneForRollCall(status),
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
                '${formatServiceDate(trip.serviceDate)} · saída '
                '${trip.departureTime} · ${bus?.plate ?? ''}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    Icons.groups_outlined,
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$confirmed confirmado(s)',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (trip.status == TripStatus.cancelled) ...[
                    const SizedBox(width: 8),
                    const StatusChip(
                      label: 'Cancelada',
                      icon: Icons.block,
                      tone: StatusTone.danger,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DriverTripDetailScreen extends ConsumerWidget {
  const DriverTripDetailScreen({super.key, required this.tripId});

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
          message: 'Volte e atualize a lista.',
        ),
      );
    }
    final trip = info.trip;
    final route = info.route;
    final bus = info.bus;
    final college = info.college;
    final rollCall = info.rollCall;
    final status = rollCall?.status ?? RollCallStatus.notStarted;
    List<BoardingEntry> boarding;
    try {
      boarding = backend.boardingList(driverUserId: user.id, tripId: trip.id);
    } on Object {
      boarding = const [];
    }
    final pending = boarding
        .where((entry) => entry.attendanceStatus == AttendanceStatus.notChecked)
        .length;
    final present = boarding
        .where((entry) => entry.attendanceStatus == AttendanceStatus.present)
        .length;
    final theme = Theme.of(context);

    return DetailScaffold(
      title: '${trip.direction.label} · ${formatServiceDate(trip.serviceDate)}',
      bottomBar: trip.status == TripStatus.cancelled
          ? null
          : FilledButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => RollCallScreen(tripId: trip.id),
                ),
              ),
              icon: Icon(
                status == RollCallStatus.notStarted
                    ? Icons.play_arrow
                    : Icons.fact_check_outlined,
              ),
              label: Text(
                status == RollCallStatus.notStarted
                    ? 'Abrir chamada'
                    : status == RollCallStatus.open
                    ? 'Continuar chamada'
                    : 'Ver chamada encerrada',
              ),
            ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (trip.status == TripStatus.cancelled)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Viagem cancelada pela administração. A lista permanece '
                'disponível apenas para consulta do histórico.',
                style: TextStyle(
                  color: theme.colorScheme.onErrorContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    DirectionBadge(direction: trip.direction),
                    StatusChip(
                      label: status.label,
                      icon: Icons.fact_check_outlined,
                      tone: toneForRollCall(status),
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
                const SizedBox(height: 10),
                InfoLine(
                  icon: Icons.schedule,
                  label: 'Saída',
                  value:
                      '${trip.departureTime} · ${formatServiceDate(trip.serviceDate)}',
                ),
                InfoLine(
                  icon: Icons.timer_outlined,
                  label: 'Limite de confirmação',
                  value: formatDateTime(trip.boardingDeadlineUtc),
                ),
                InfoLine(
                  icon: Icons.directions_bus_outlined,
                  label: 'Ônibus',
                  value: '${bus?.plate ?? '—'} · ${bus?.model ?? ''}',
                ),
                if (college != null)
                  InfoLine(
                    icon: Icons.school_outlined,
                    label: 'Faculdade',
                    value: college.name,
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
            title: 'Resumo da chamada',
            subtitle: '${boarding.length} passageiro(s) confirmado(s)',
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _MiniStat(
                        label: 'Presentes',
                        value: '$present',
                        color: successColor,
                      ),
                    ),
                    Expanded(
                      child: _MiniStat(
                        label: 'Pendentes',
                        value: '$pending',
                        color: warningColor,
                      ),
                    ),
                    Expanded(
                      child: _MiniStat(
                        label: 'Faltas',
                        value: '${boarding.length - present - pending}',
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ],
                ),
                if (pending > 0) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        color: warningColor,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '$pending passageiro(s) ainda sem conferência.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: warningColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Rota e pontos',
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
          SectionCard(
            title: 'Confirmados',
            trailing: Text(
              '${boarding.length}',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            child: boarding.isEmpty
                ? const EmptyState(
                    icon: Icons.groups_outlined,
                    title: 'Nenhum passageiro confirmado',
                    message:
                        'A lista é montada pelas confirmações dos '
                        'estudantes dentro do prazo.',
                  )
                : Column(
                    children: boarding
                        .map(
                          (entry) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 16,
                                  child: Text(
                                    entry.name.characters.first.toUpperCase(),
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    entry.name,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                StatusChip(
                                  label: entry.attendanceStatus.label,
                                  icon: iconForAttendance(
                                    entry.attendanceStatus,
                                  ),
                                  tone: toneForAttendance(
                                    entry.attendanceStatus,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                        .toList(),
                  ),
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800, color: color),
        ),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class RollCallScreen extends ConsumerWidget {
  const RollCallScreen({super.key, required this.tripId});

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
        title: 'Chamada',
        child: EmptyState(
          icon: Icons.search_off,
          title: 'Viagem não encontrada',
          message: 'Volte e tente novamente.',
        ),
      );
    }
    final trip = info.trip;
    final route = info.route;
    final rollCall = info.rollCall;
    final status = rollCall?.status ?? RollCallStatus.notStarted;
    List<BoardingEntry> entries;
    try {
      entries = backend.boardingList(driverUserId: user.id, tripId: trip.id);
    } on Object catch (error) {
      return DetailScaffold(
        title: 'Chamada',
        child: EmptyState(
          icon: Icons.lock_outline,
          title: 'Acesso indisponível',
          message: error is AppException
              ? error.message
              : 'Viagem não atribuída a você.',
        ),
      );
    }
    final present = entries
        .where((entry) => entry.attendanceStatus == AttendanceStatus.present)
        .length;
    final absent = entries
        .where((entry) => entry.attendanceStatus == AttendanceStatus.absent)
        .length;
    final pending = entries.length - present - absent;
    final theme = Theme.of(context);
    final closed = status == RollCallStatus.closed;
    final cancelled = trip.status == TripStatus.cancelled;

    Future<void> openCall() async {
      try {
        await controller.mutateAndPersist(
          () => backend.openRollCall(driverUserId: user.id, tripId: trip.id),
          operationKey: 'open-call:${trip.id}',
        );
        if (!context.mounted) return;
        showSuccessSnack(context, 'Chamada aberta.');
      } on Object catch (error) {
        if (context.mounted) showErrorSnack(context, error);
      }
    }

    Future<void> closeCall() async {
      final confirmed = await confirmAction(
        context,
        title: 'Encerrar chamada?',
        message:
            'Todos os ${entries.length} confirmados precisam estar '
            'conferidos. Depois de encerrar, só a administração poderá '
            'corrigir presenças.',
        confirmLabel: 'Encerrar',
      );
      if (!confirmed || !context.mounted) return;
      try {
        await controller.mutateAndPersist(
          () => backend.closeRollCall(driverUserId: user.id, tripId: trip.id),
          operationKey: 'close-call:${trip.id}',
        );
        if (!context.mounted) return;
        showSuccessSnack(context, 'Chamada encerrada.');
      } on Object catch (error) {
        if (context.mounted) showErrorSnack(context, error);
      }
    }

    return DetailScaffold(
      title: 'Chamada · ${trip.direction.label}',
      bottomBar: cancelled
          ? null
          : closed
          ? null
          : status == RollCallStatus.notStarted
          ? FilledButton.icon(
              onPressed: controller.pendingWrites ? null : openCall,
              icon: const Icon(Icons.play_arrow),
              label: const Text('Abrir chamada'),
            )
          : FilledButton.icon(
              onPressed: controller.pendingWrites ? null : closeCall,
              icon: const Icon(Icons.task_alt),
              label: const Text('Encerrar chamada'),
            ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    DirectionBadge(direction: trip.direction),
                    StatusChip(
                      label: status.label,
                      icon: Icons.fact_check_outlined,
                      tone: toneForRollCall(status),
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
                Text(
                  '${formatServiceDate(trip.serviceDate)} · saída '
                  '${trip.departureTime}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (cancelled) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Viagem cancelada: chamada bloqueada e histórico preservado.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ] else if (closed) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Encerrada em '
                    '${rollCall?.closedAtUtc == null ? '—' : formatDateTime(rollCall!.closedAtUtc!)}'
                    '. Correções posteriores apenas pela administração.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: successColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _MiniStat(
                        label: 'Presentes',
                        value: '$present',
                        color: successColor,
                      ),
                    ),
                    Expanded(
                      child: _MiniStat(
                        label: 'Pendentes',
                        value: '$pending',
                        color: warningColor,
                      ),
                    ),
                    Expanded(
                      child: _MiniStat(
                        label: 'Faltas',
                        value: '$absent',
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ],
                ),
                if (entries.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  // O leitor de tela anuncia o progresso por extenso, em vez
                  // do valor solto da barra ("100,").
                  Semantics(
                    label:
                        'Chamada: ${present + absent} de ${entries.length} '
                        'conferidos',
                    excludeSemantics: true,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: entries.isEmpty
                            ? 0
                            : (present + absent) / entries.length,
                        minHeight: 8,
                        backgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (entries.isEmpty)
            const SectionCard(
              child: EmptyState(
                icon: Icons.groups_outlined,
                title: 'Nenhum passageiro confirmado',
                message: 'Não há chamada a realizar neste trecho.',
              ),
            )
          else
            ...entries.map(
              (entry) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _RollCallEntry(
                  trip: trip,
                  entry: entry,
                  enabled:
                      !closed && !cancelled && status == RollCallStatus.open,
                ),
              ),
            ),
          if (!closed && !cancelled && status == RollCallStatus.open)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 8),
              child: OutlinedButton.icon(
                onPressed: () => _addWalkIn(context, ref, trip.id),
                icon: const Icon(Icons.person_add_alt_1_outlined),
                label: const Text('Adicionar passageiro sem confirmação'),
              ),
            ),
          if (!closed &&
              !cancelled &&
              status == RollCallStatus.notStarted &&
              entries.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Abra a chamada para registrar presença ou falta.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RollCallEntry extends ConsumerWidget {
  const _RollCallEntry({
    required this.trip,
    required this.entry,
    required this.enabled,
  });

  final Trip trip;
  final BoardingEntry entry;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    final user = controller.currentUser;
    if (user == null) return const SizedBox.shrink();
    final backend = controller.backend;
    final pending = entry.attendanceStatus == AttendanceStatus.notChecked;
    final theme = Theme.of(context);

    Future<void> mark(AttendanceStatus status) async {
      try {
        await controller.mutateAndPersist(
          () => backend.markAttendance(
            driverUserId: user.id,
            tripId: trip.id,
            studentId: entry.studentId,
            status: status,
          ),
          operationKey:
              'attendance:${trip.id}:${entry.studentId}:${status.name}',
        );
        if (!context.mounted) return;
      } on Object catch (error) {
        if (context.mounted) showErrorSnack(context, error);
      }
    }

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: pending
              ? warningColor.withValues(alpha: 0.5)
              : theme.colorScheme.outlineVariant,
          width: pending ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 19,
                  backgroundColor: pending
                      ? warningColor.withValues(alpha: 0.12)
                      : theme.colorScheme.surfaceContainerHighest,
                  child: Text(
                    entry.name.characters.first.toUpperCase(),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: pending
                          ? warningColor
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.name,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        entry.walkIn
                            ? 'Embarcou sem confirmação'
                            : pending
                            ? 'Confirmado · ainda sem conferência'
                            : 'Confirmado · conferido',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: pending
                              ? warningColor
                              : theme.colorScheme.onSurfaceVariant,
                          fontWeight: pending ? FontWeight.w600 : null,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusChip(
                  label: entry.attendanceStatus.label,
                  icon: iconForAttendance(entry.attendanceStatus),
                  tone: toneForAttendance(entry.attendanceStatus),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: enabled && !controller.pendingWrites
                        ? () => mark(AttendanceStatus.present)
                        : null,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: successColor,
                      side: BorderSide(
                        color:
                            entry.attendanceStatus == AttendanceStatus.present
                            ? successColor
                            : theme.colorScheme.outlineVariant,
                      ),
                      backgroundColor:
                          entry.attendanceStatus == AttendanceStatus.present
                          ? successColor.withValues(alpha: 0.10)
                          : null,
                    ),
                    icon: const Icon(Icons.check_circle_outline, size: 18),
                    label: const Text('Presente'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: enabled && !controller.pendingWrites
                        ? () => mark(AttendanceStatus.absent)
                        : null,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: theme.colorScheme.error,
                      side: BorderSide(
                        color: entry.attendanceStatus == AttendanceStatus.absent
                            ? theme.colorScheme.error
                            : theme.colorScheme.outlineVariant,
                      ),
                      backgroundColor:
                          entry.attendanceStatus == AttendanceStatus.absent
                          ? theme.colorScheme.error.withValues(alpha: 0.08)
                          : null,
                    ),
                    icon: const Icon(Icons.cancel_outlined, size: 18),
                    label: const Text('Falta'),
                  ),
                ),
              ],
            ),
            if (entry.walkIn && enabled)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () async {
                    try {
                      await controller.mutateAndPersist(
                        () => backend.removeWalkIn(
                          driverUserId: user.id,
                          tripId: trip.id,
                          studentId: entry.studentId,
                        ),
                        operationKey:
                            'remove-walk-in:${trip.id}:${entry.studentId}',
                      );
                      if (!context.mounted) return;
                      showSuccessSnack(context, '${entry.name} removido(a).');
                    } on Object catch (error) {
                      if (context.mounted) showErrorSnack(context, error);
                    }
                  },
                  icon: const Icon(Icons.undo, size: 18),
                  label: const Text('Remover (incluído por engano)'),
                ),
              ),
            if (entry.attendanceUpdatedAtUtc != null) ...[
              const SizedBox(height: 6),
              Text(
                'Atualizado em ${formatDateTime(entry.attendanceUpdatedAtUtc!)}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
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

/// Escolhe um estudante aprovado da faculdade da viagem que embarcou sem ter
/// confirmado. A busca filtra pelo nome.
Future<void> _addWalkIn(
  BuildContext context,
  WidgetRef ref,
  String tripId,
) async {
  final controller = ref.read(appControllerProvider);
  final user = controller.currentUser;
  if (user == null) return;
  final List<({String id, String name})> candidates;
  try {
    candidates = controller.backend.walkInCandidates(
      driverUserId: user.id,
      tripId: tripId,
    );
  } on Object catch (error) {
    if (context.mounted) showErrorSnack(context, error);
    return;
  }
  final chosen = await showModalBottomSheet<({String id, String name})>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _WalkInPicker(candidates: candidates),
  );
  if (chosen == null || !context.mounted) return;
  try {
    await controller.mutateAndPersist(
      () => controller.backend.addWalkIn(
        driverUserId: user.id,
        tripId: tripId,
        studentId: chosen.id,
      ),
      operationKey: 'walk-in:$tripId:${chosen.id}',
    );
    if (!context.mounted) return;
    showSuccessSnack(context, '${chosen.name} incluído(a) como presente.');
  } on Object catch (error) {
    if (context.mounted) showErrorSnack(context, error);
  }
}

class _WalkInPicker extends StatefulWidget {
  const _WalkInPicker({required this.candidates});

  final List<({String id, String name})> candidates;

  @override
  State<_WalkInPicker> createState() => _WalkInPickerState();
}

class _WalkInPickerState extends State<_WalkInPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final visible = widget.candidates
        .where((item) => item.name.toLowerCase().contains(query))
        .toList();
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Passageiro sem confirmação',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'Estudantes aprovados desta faculdade que não confirmaram. '
            'O embarque fica registrado como presente.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            autofocus: true,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              labelText: 'Buscar pelo nome',
            ),
            onChanged: (value) => setState(() => _query = value),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.45,
            ),
            child: visible.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Nenhum estudante encontrado.',
                      textAlign: TextAlign.center,
                    ),
                  )
                : ListView(
                    shrinkWrap: true,
                    children: [
                      for (final item in visible)
                        ListTile(
                          leading: const Icon(Icons.person_outline),
                          title: Text(item.name),
                          onTap: () => Navigator.pop(context, item),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
