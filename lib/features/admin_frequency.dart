import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import '../data/backend.dart';
import '../data/controller.dart';
import '../data/store.dart';
import 'export.dart';
import 'widgets.dart';

/// Frequência por estudante no período: confirmações, embarques, faltas
/// depois de confirmar e embarques sem confirmação. Base para a gestão
/// decidir sobre quem reserva e não usa a vaga.
class StudentFrequencyScreen extends ConsumerStatefulWidget {
  const StudentFrequencyScreen({super.key});

  @override
  ConsumerState<StudentFrequencyScreen> createState() =>
      _StudentFrequencyScreenState();
}

class _StudentFrequencyScreenState
    extends ConsumerState<StudentFrequencyScreen> {
  late DateTime _from;
  late DateTime _to;
  String? _collegeId;

  @override
  void initState() {
    super.initState();
    final now = ref.read(appControllerProvider).backend.clock.nowUtc();
    final today = parseIsoDate(isoDate(toBahia(now)));
    _to = today;
    _from = today.subtract(const Duration(days: 29));
  }

  Future<void> _pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(2100),
      initialDateRange: DateTimeRange(start: _from, end: _to),
      helpText: 'Período da frequência',
    );
    if (picked != null) {
      setState(() {
        _from = picked.start;
        _to = picked.end;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(appControllerProvider);
    final theme = Theme.of(context);
    final catalog = adminCatalogOf(ref);
    List<StudentFrequencyRow> rows;
    try {
      rows = controller.backend.studentFrequency(
        adminId: adminIdOf(ref),
        fromDate: isoDate(_from),
        toDate: isoDate(_to),
        collegeId: _collegeId,
      );
    } on Object catch (error) {
      return DetailScaffold(
        title: 'Frequência por estudante',
        child: EmptyState(
          icon: Icons.lock_outline,
          title: 'Consulta indisponível',
          message: error is AppException ? error.message : '$error',
        ),
      );
    }
    final period =
        '${formatServiceDate(isoDate(_from))} a ${formatServiceDate(isoDate(_to))}';

    return DetailScaffold(
      title: 'Frequência por estudante',
      actions: [
        IconButton(
          tooltip: 'Exportar CSV',
          icon: const Icon(Icons.download_outlined),
          onPressed: rows.isEmpty
              ? null
              : () => exportCsv(
                  context,
                  fileName: 'frequencia_${isoDate(_from)}_${isoDate(_to)}.csv',
                  rows: [
                    [
                      'Estudante',
                      'Faculdade',
                      'Confirmadas',
                      'Presenças',
                      'Faltas após confirmar',
                      'Sem conferência',
                      'Embarques sem confirmação',
                      'Faltas (%)',
                    ],
                    for (final row in rows)
                      [
                        row.name,
                        row.collegeName,
                        row.confirmed,
                        row.present,
                        row.absent,
                        row.notChecked,
                        row.walkIns,
                        row.absenceRate,
                      ],
                  ],
                ),
        ),
      ],
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          OutlinedButton.icon(
            onPressed: _pickRange,
            icon: const Icon(Icons.date_range),
            label: Text(period),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ChoiceChip(
                label: const Text('Todas as faculdades'),
                selected: _collegeId == null,
                onSelected: (_) => setState(() => _collegeId = null),
              ),
              for (final college in catalog.colleges)
                ChoiceChip(
                  label: Text(college.name),
                  selected: _collegeId == college.id,
                  onSelected: (_) => setState(() => _collegeId = college.id),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Ordenado por faltas depois de confirmar. Viagens canceladas não '
            'contam.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          if (rows.isEmpty)
            const EmptyState(
              icon: Icons.groups_outlined,
              title: 'Nenhum estudante aprovado',
              message: 'Não há estudantes aprovados para este filtro.',
            )
          else
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _FrequencyCard(row: row),
              ),
        ],
      ),
    );
  }
}

class _FrequencyCard extends StatelessWidget {
  const _FrequencyCard({required this.row});

  final StudentFrequencyRow row;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final warn = row.absent > 0;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      row.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      row.collegeName,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              StatusChip(
                label: warn
                    ? '${row.absent} falta(s) · ${row.absenceRate}%'
                    : 'Sem faltas',
                icon: warn ? Icons.warning_amber_outlined : Icons.check,
                tone: warn ? StatusTone.warning : StatusTone.success,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              Text('Confirmadas: ${row.confirmed}'),
              Text('Presenças: ${row.present}'),
              Text('Sem conferência: ${row.notChecked}'),
              if (row.walkIns > 0) Text('Sem confirmação: ${row.walkIns}'),
            ],
          ),
        ],
      ),
    );
  }
}
