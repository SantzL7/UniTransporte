import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/controller.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../core/theme.dart';

enum StatusTone { success, warning, danger, neutral, info }

class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    this.icon,
    this.tone = StatusTone.neutral,
  });

  final String label;
  final IconData? icon;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (background, foreground) = switch (tone) {
      StatusTone.success => (
        successColor.withValues(alpha: 0.12),
        successColor,
      ),
      StatusTone.warning => (
        warningColor.withValues(alpha: 0.12),
        warningColor,
      ),
      StatusTone.danger => (scheme.errorContainer, scheme.onErrorContainer),
      StatusTone.info => (scheme.primaryContainer, scheme.onPrimaryContainer),
      StatusTone.neutral => (
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: foreground),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: foreground,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

StatusTone toneForAccount(AccountStatus status) => switch (status) {
  AccountStatus.approved => StatusTone.success,
  AccountStatus.pending => StatusTone.warning,
  AccountStatus.rejected => StatusTone.danger,
};

IconData iconForAccount(AccountStatus status) => switch (status) {
  AccountStatus.approved => Icons.verified_outlined,
  AccountStatus.pending => Icons.hourglass_top,
  AccountStatus.rejected => Icons.error_outline,
};

StatusTone toneForAttendance(AttendanceStatus status) => switch (status) {
  AttendanceStatus.present => StatusTone.success,
  AttendanceStatus.absent => StatusTone.danger,
  AttendanceStatus.notChecked => StatusTone.warning,
};

IconData iconForAttendance(AttendanceStatus status) => switch (status) {
  AttendanceStatus.present => Icons.check_circle_outline,
  AttendanceStatus.absent => Icons.cancel_outlined,
  AttendanceStatus.notChecked => Icons.help_outline,
};

StatusTone toneForRollCall(RollCallStatus status) => switch (status) {
  RollCallStatus.closed => StatusTone.success,
  RollCallStatus.open => StatusTone.info,
  RollCallStatus.notStarted => StatusTone.neutral,
};

class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    this.title,
    this.subtitle,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final String? title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title!,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  ?trailing,
                ],
              ),
            if (title != null) const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 12),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 30, color: theme.colorScheme.primary),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}

class InfoLine extends StatelessWidget {
  const InfoLine({
    super.key,
    required this.icon,
    required this.label,
    this.value,
    this.valueWidget,
  });

  final IconData icon;
  final String label;
  final String? value;
  final Widget? valueWidget;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                valueWidget ??
                    Text(
                      value ?? '—',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
  });

  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.tone = StatusTone.info,
  });

  final String label;
  final String value;
  final IconData icon;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = switch (tone) {
      StatusTone.success => successColor,
      StatusTone.warning => warningColor,
      StatusTone.danger => theme.colorScheme.error,
      StatusTone.info => theme.colorScheme.primary,
      StatusTone.neutral => theme.colorScheme.onSurfaceVariant,
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color),
            const SizedBox(height: 10),
            Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.onSurface,
              ),
            ),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DirectionBadge extends StatelessWidget {
  const DirectionBadge({super.key, required this.direction});

  final TripDirection direction;

  @override
  Widget build(BuildContext context) {
    final isOutbound = direction == TripDirection.outbound;
    return StatusChip(
      label: direction.label,
      icon: isOutbound ? Icons.wb_sunny_outlined : Icons.nightlight_outlined,
      tone: isOutbound ? StatusTone.info : StatusTone.warning,
    );
  }
}

void showErrorSnack(BuildContext context, Object error) {
  if (!context.mounted) return;
  final message = error is AppException
      ? error.message
      : 'Não foi possível concluir a ação. Tente novamente.';
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
}

void showSuccessSnack(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Mantém o salvamento visível até a confirmação do armazenamento, inclusive
/// em diálogos. O controller também recusa mutações concorrentes.
class PersistenceBoundary extends ConsumerWidget {
  const PersistenceBoundary({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    return Column(
      children: [
        const DataStatusBanner(),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: ExcludeFocus(
                  excluding: controller.pendingWrites,
                  child: ExcludeSemantics(
                    excluding: controller.pendingWrites,
                    child: child,
                  ),
                ),
              ),
              if (controller.pendingWrites) ...[
                const ModalBarrier(dismissible: false, color: Colors.black26),
                Center(
                  child: Semantics(
                    liveRegion: true,
                    excludeSemantics: true,
                    label: 'Salvando alteração. Aguarde a confirmação.',
                    child: const Card(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(),
                            SizedBox(height: 16),
                            Text('Salvando alteração…'),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Uma alteração sem confirmação mantém os valores originais até a tentativa
/// seguinte. Assim, confirmar um comando anterior não descarta novas edições.
class PendingChangeFields extends ConsumerWidget {
  const PendingChangeFields({
    super.key,
    required this.child,
    this.operationKey,
  });

  final Widget child;
  final Object? operationKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    final locked =
        controller.hasUnconfirmedChanges ||
        (operationKey != null &&
            controller.hasRecoveredResultFor(operationKey!));
    return ExcludeFocus(
      excluding: locked,
      child: AbsorbPointer(absorbing: locked, child: child),
    );
  }
}

/// Exibe os metadados reais da fonte de dados; a demonstração local não indica
/// sincronização com o Firebase.
class DataStatusBanner extends ConsumerWidget {
  const DataStatusBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    final scheme = Theme.of(context).colorScheme;
    final String message;
    final IconData icon;
    String? actionLabel;
    Future<void> Function()? action;
    final retryingSave = controller.lastPersistenceError != null;
    final failed =
        controller.lastLoadError != null ||
        controller.lastPersistenceError != null;
    if (controller.isRefreshing) {
      message = 'Atualizando dados…';
      icon = Icons.sync;
    } else if (controller.lastPersistenceError != null) {
      message =
          'Não foi possível confirmar o salvamento. '
          'Tente salvar novamente antes de continuar a edição.';
      icon = Icons.error_outline;
      actionLabel = 'Tentar salvar';
      action = controller.retryPersistence;
    } else if (controller.lastLoadError != null) {
      message =
          'Não foi possível atualizar os dados. '
          'Os dados já carregados continuam disponíveis.';
      icon = Icons.cloud_off_outlined;
      actionLabel = 'Atualizar';
      action = controller.refreshData;
    } else if (controller.hasPendingSync) {
      message = 'Há alterações aguardando sincronização com o servidor.';
      icon = Icons.cloud_upload_outlined;
    } else if (controller.isFromCache) {
      message =
          'Exibindo dados salvos neste aparelho. '
          'Aguardando conexão com o servidor.';
      icon = Icons.cloud_off_outlined;
    } else {
      return const SizedBox.shrink();
    }
    return Material(
      color: failed ? scheme.errorContainer : scheme.secondaryContainer,
      child: SafeArea(
        bottom: false,
        child: Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (controller.isRefreshing)
                      const SizedBox.square(
                        dimension: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      Icon(
                        icon,
                        color: failed
                            ? scheme.onErrorContainer
                            : scheme.onSecondaryContainer,
                      ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        message,
                        style: TextStyle(
                          color: failed
                              ? scheme.onErrorContainer
                              : scheme.onSecondaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
                if (action != null)
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      onPressed: controller.pendingWrites
                          ? null
                          : () async {
                              try {
                                await action!();
                                if (retryingSave && context.mounted) {
                                  ScaffoldMessenger.maybeOf(context)
                                      ?.showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Alteração salva e confirmada.',
                                          ),
                                        ),
                                      );
                                }
                              } on Object {
                                // O controller mantém a falha para este aviso.
                              }
                            },
                      child: Text(actionLabel!),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirmar',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Voltar'),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                )
              : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 64});

  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [scheme.primary, scheme.primary.withValues(alpha: 0.72)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: Icon(
        Icons.directions_bus_filled_rounded,
        color: scheme.onPrimary,
        size: size * 0.52,
      ),
    );
  }
}

class NoticeCard extends StatelessWidget {
  const NoticeCard({super.key, required this.notice, this.authorName});

  final Notice notice;
  final String? authorName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.campaign_outlined,
                color: theme.colorScheme.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  notice.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(notice.body, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 10),
          Text(
            [
              ?authorName,
              notice.audience.label,
              _shortDate(context, notice.publishedAtUtc),
            ].join(' · '),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

String _shortDate(BuildContext context, DateTime utc) {
  final local = utc.toUtc().subtract(const Duration(hours: 3));
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$day/$month $hour:$minute';
}

class LabeledField extends StatelessWidget {
  const LabeledField({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}

/// Scaffold padrão para telas empilhadas (detalhes, formulários e chamada).
class DetailScaffold extends ConsumerWidget {
  const DetailScaffold({
    super.key,
    required this.title,
    required this.child,
    this.actions,
    this.bottomBar,
    this.floatingActionButton,
    this.operationKey,
  });

  final String title;
  final Widget child;
  final List<Widget>? actions;
  final Widget? bottomBar;
  final Widget? floatingActionButton;
  final Object? operationKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saving = ref.watch(appControllerProvider).pendingWrites;
    return PopScope(
      canPop: !saving,
      child: Scaffold(
        appBar: AppBar(title: Text(title), actions: actions),
        body: SafeArea(
          child: PendingChangeFields(operationKey: operationKey, child: child),
        ),
        floatingActionButton: floatingActionButton,
        bottomNavigationBar: bottomBar == null
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: bottomBar,
                ),
              ),
      ),
    );
  }
}

class ScrollBody extends StatelessWidget {
  const ScrollBody({super.key, required this.children, this.padding});

  final List<Widget> children;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: padding ?? const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: children,
    );
  }
}
