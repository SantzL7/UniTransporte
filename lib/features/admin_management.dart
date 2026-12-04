import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import '../data/backend.dart';
import '../data/controller.dart';
import '../data/models.dart';
import '../data/store.dart';
import 'admin_frequency.dart';
import 'export.dart';
import 'widgets.dart';

class AdminManagementScreen extends StatelessWidget {
  const AdminManagementScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const DetailScaffold(title: 'Gestão', child: AdminManagementView());
  }
}

class AdminManagementView extends StatelessWidget {
  const AdminManagementView({super.key});

  @override
  Widget build(BuildContext context) {
    final items = <_ManagementItem>[
      _ManagementItem(
        icon: Icons.school_outlined,
        title: 'Faculdades',
        subtitle: 'Cadastro e desativação das instituições atendidas',
        builder: (_) => const CollegesAdminScreen(),
      ),
      _ManagementItem(
        icon: Icons.directions_bus_outlined,
        title: 'Ônibus',
        subtitle: 'Frota, placas e capacidade de lugares',
        builder: (_) => const BusesAdminScreen(),
      ),
      _ManagementItem(
        icon: Icons.badge_outlined,
        title: 'Motoristas',
        subtitle: 'Vínculo de contas, CNH e contato operacional',
        builder: (_) => const DriversAdminScreen(),
      ),
      _ManagementItem(
        icon: Icons.alt_route_outlined,
        title: 'Rotas e pontos',
        subtitle: 'Trajetos, ordem dos pontos e horários de referência',
        builder: (_) => const RoutesAdminScreen(),
      ),
      _ManagementItem(
        icon: Icons.event_note_outlined,
        title: 'Viagens',
        subtitle: 'Ida e volta independentes, limites e cancelamento',
        builder: (_) => const TripsAdminScreen(),
      ),
      _ManagementItem(
        icon: Icons.campaign_outlined,
        title: 'Avisos',
        subtitle: 'Publicação e edição de comunicados',
        builder: (_) => const NoticesAdminScreen(),
      ),
      _ManagementItem(
        icon: Icons.assessment_outlined,
        title: 'Consultas e frequência',
        subtitle: 'Confirmados, presenças e correções por viagem',
        builder: (_) => const ReportsScreen(),
      ),
      _ManagementItem(
        icon: Icons.groups_outlined,
        title: 'Frequência por estudante',
        subtitle: 'Presenças e faltas no período, com exportação em CSV',
        builder: (_) => const StudentFrequencyScreen(),
      ),
      _ManagementItem(
        icon: Icons.history,
        title: 'Auditoria',
        subtitle: 'Ações administrativas com autor e horário',
        builder: (_) => const AuditScreen(),
      ),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Text(
          'Configurações operacionais do transporte. Dados históricos são '
          'preservados ao desativar faculdades, ônibus, motoristas ou rotas.',
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        ...items.map(
          (item) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Theme.of(context)
                      .colorScheme
                      .primaryContainer,
                  child: Icon(
                    item.icon,
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                ),
                title: Text(
                  item.title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(item.subtitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    Navigator.of(context)
                        .push(MaterialPageRoute<void>(builder: item.builder)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ManagementItem {
  const _ManagementItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.builder,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final WidgetBuilder builder;
}

// -----------------------------------------------------------------------------
// Faculdades
// -----------------------------------------------------------------------------

class CollegesAdminScreen extends ConsumerWidget {
  const CollegesAdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(appControllerProvider);
    final colleges = adminCatalogOf(ref).colleges;
    return DetailScaffold(
      title: 'Faculdades',
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const _CollegeFormScreen()),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Nova'),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
        children: [
          if (colleges.isEmpty)
            const EmptyState(
              icon: Icons.school_outlined,
              title: 'Nenhuma faculdade',
              message: 'Cadastre as instituições atendidas pelas rotas.',
            )
          else
            ...colleges.map(
              (college) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    leading: Icon(
                      Icons.account_balance_outlined,
                      color: college.active
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).disabledColor,
                    ),
                    title: Text(college.name),
                    subtitle: Text(college.city),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        StatusChip(
                          label: college.active ? 'Ativa' : 'Inativa',
                          tone: college.active
                              ? StatusTone.success
                              : StatusTone.neutral,
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.chevron_right),
                      ],
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => _CollegeFormScreen(college: college),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CollegeFormScreen extends ConsumerStatefulWidget {
  const _CollegeFormScreen({this.college});

  final College? college;

  @override
  ConsumerState<_CollegeFormScreen> createState() => _CollegeFormScreenState();
}

class _CollegeFormScreenState extends ConsumerState<_CollegeFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(
    text: widget.college?.name,
  );
  late final TextEditingController _city = TextEditingController(
    text: widget.college?.city,
  );
  late bool _active = widget.college?.active ?? true;

  @override
  void dispose() {
    _name.dispose();
    _city.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (ref.read(appControllerProvider).pendingWrites) return;
    if (!_formKey.currentState!.validate()) return;
    final controller = ref.read(appControllerProvider.notifier);
    try {
      await controller.mutateAndPersist(
        () => controller.backend.saveCollege(
          adminId: controller.currentUser!.id,
          id: widget.college?.id,
          name: _name.text,
          city: _city.text,
          active: _active,
        ),
        operationKey: this,
      );
      if (!mounted) return;
      showSuccessSnack(context, 'Faculdade salva.');
      Navigator.pop(context);
    } on Object catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DetailScaffold(
      title: widget.college == null ? 'Nova faculdade' : 'Editar faculdade',
      operationKey: this,
      bottomBar: FilledButton.icon(
        onPressed: ref.watch(appControllerProvider).pendingWrites
            ? null
            : _save,
        icon: const Icon(Icons.save_outlined),
        label: const Text('Salvar'),
      ),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Form(
            key: _formKey,
            child: Column(
              children: [
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Nome'),
                  validator: (value) => (value?.trim().length ?? 0) < 3
                      ? 'Informe o nome da faculdade.'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _city,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Cidade'),
                  validator: (value) => (value?.trim().length ?? 0) < 2
                      ? 'Informe a cidade.'
                      : null,
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Faculdade ativa'),
                  subtitle: const Text(
                    'Inativa permanece no histórico, mas não recebe novos '
                    'cadastros nem viagens.',
                  ),
                  value: _active,
                  onChanged: (value) => setState(() => _active = value),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Ônibus
// -----------------------------------------------------------------------------

class BusesAdminScreen extends ConsumerWidget {
  const BusesAdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(appControllerProvider);
    final buses = adminCatalogOf(ref).buses;
    return DetailScaffold(
      title: 'Ônibus',
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const _BusFormScreen())),
        icon: const Icon(Icons.add),
        label: const Text('Novo'),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
        children: [
          if (buses.isEmpty)
            const EmptyState(
              icon: Icons.directions_bus_outlined,
              title: 'Nenhum ônibus',
              message: 'Cadastre a frota utilizada nas viagens.',
            )
          else
            ...buses.map(
              (bus) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    leading: Icon(
                      Icons.directions_bus_filled_outlined,
                      color: bus.active
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).disabledColor,
                    ),
                    title: Text('${bus.plate} · ${bus.model}'),
                    subtitle: Text('${bus.capacity} lugares'),
                    trailing: StatusChip(
                      label: bus.active ? 'Ativo' : 'Inativo',
                      tone: bus.active
                          ? StatusTone.success
                          : StatusTone.neutral,
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => _BusFormScreen(bus: bus),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BusFormScreen extends ConsumerStatefulWidget {
  const _BusFormScreen({this.bus});

  final Bus? bus;

  @override
  ConsumerState<_BusFormScreen> createState() => _BusFormScreenState();
}

class _BusFormScreenState extends ConsumerState<_BusFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _plate = TextEditingController(
    text: widget.bus?.plate,
  );
  late final TextEditingController _model = TextEditingController(
    text: widget.bus?.model,
  );
  late final TextEditingController _capacity = TextEditingController(
    text: widget.bus?.capacity.toString(),
  );
  late bool _active = widget.bus?.active ?? true;

  @override
  void dispose() {
    _plate.dispose();
    _model.dispose();
    _capacity.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (ref.read(appControllerProvider).pendingWrites) return;
    if (!_formKey.currentState!.validate()) return;
    final controller = ref.read(appControllerProvider.notifier);
    try {
      await controller.mutateAndPersist(
        () => controller.backend.saveBus(
          adminId: controller.currentUser!.id,
          id: widget.bus?.id,
          plate: _plate.text,
          model: _model.text,
          capacity: int.parse(_capacity.text.trim()),
          active: _active,
        ),
        operationKey: this,
      );
      if (!mounted) return;
      showSuccessSnack(context, 'Ônibus salvo.');
      Navigator.pop(context);
    } on Object catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DetailScaffold(
      title: widget.bus == null ? 'Novo ônibus' : 'Editar ônibus',
      operationKey: this,
      bottomBar: FilledButton.icon(
        onPressed: ref.watch(appControllerProvider).pendingWrites
            ? null
            : _save,
        icon: const Icon(Icons.save_outlined),
        label: const Text('Salvar'),
      ),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Form(
            key: _formKey,
            child: Column(
              children: [
                TextFormField(
                  controller: _plate,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Placa',
                    hintText: 'ABC-1D23',
                  ),
                  validator: (value) => (value?.trim().length ?? 0) < 5
                      ? 'Informe a placa.'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _model,
                  decoration: const InputDecoration(labelText: 'Modelo'),
                  validator: (value) => (value?.trim().length ?? 0) < 2
                      ? 'Informe o modelo.'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _capacity,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Capacidade de lugares',
                  ),
                  validator: (value) {
                    final number = int.tryParse(value?.trim() ?? '');
                    if (number == null || number <= 0) {
                      return 'Informe um número maior que zero.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Ônibus ativo'),
                  value: _active,
                  onChanged: (value) => setState(() => _active = value),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Motoristas
// -----------------------------------------------------------------------------

class DriversAdminScreen extends ConsumerWidget {
  const DriversAdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(appControllerProvider);
    final drivers = adminCatalogOf(ref).drivers;
    String? emailFor(String driverId) {
      for (final user in adminCatalogOf(ref).users) {
        if (user.driverId == driverId) return user.email;
      }
      return null;
    }

    return DetailScaffold(
      title: 'Motoristas',
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const _DriverFormScreen()),
        ),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Novo'),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
        children: [
          Text(
            'O cadastro cria a conta de acesso do motorista (perfil aprovado) '
            'e o vínculo operacional usado para atribuir viagens.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          if (drivers.isEmpty)
            const EmptyState(
              icon: Icons.badge_outlined,
              title: 'Nenhum motorista',
              message: 'Cadastre os motoristas que operam as rotas.',
            )
          else
            ...drivers.map(
              (driver) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    leading: Icon(
                      Icons.person_outline,
                      color: driver.active
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).disabledColor,
                    ),
                    title: Text(driver.name),
                    subtitle: Text(
                      '${driver.phone} · CNH ${driver.license}\n'
                      '${emailFor(driver.id) ?? 'Sem conta vinculada'}',
                    ),
                    isThreeLine: true,
                    trailing: StatusChip(
                      label: driver.active ? 'Ativo' : 'Inativo',
                      tone: driver.active
                          ? StatusTone.success
                          : StatusTone.neutral,
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => _DriverFormScreen(driver: driver),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DriverFormScreen extends ConsumerStatefulWidget {
  const _DriverFormScreen({this.driver});

  final Driver? driver;

  @override
  ConsumerState<_DriverFormScreen> createState() => _DriverFormScreenState();
}

class _DriverFormScreenState extends ConsumerState<_DriverFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(
    text: widget.driver?.name,
  );
  late final TextEditingController _phone = TextEditingController(
    text: widget.driver?.phone,
  );
  late final TextEditingController _license = TextEditingController(
    text: widget.driver?.license,
  );
  final _email = TextEditingController();
  final _password = TextEditingController();
  late bool _active = widget.driver?.active ?? true;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _license.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (ref.read(appControllerProvider).pendingWrites) return;
    if (!_formKey.currentState!.validate()) return;
    final controller = ref.read(appControllerProvider.notifier);
    final backend = controller.backend;
    final adminId = controller.currentUser!.id;
    try {
      if (widget.driver == null) {
        await controller.createDriver(
          name: _name.text,
          phone: _phone.text,
          license: _license.text,
          email: _email.text,
          password: _password.text,
          active: _active,
          operationKey: this,
        );
      } else {
        await controller.mutateAndPersist(
          () => backend.saveDriver(
            adminId: adminId,
            driverId: widget.driver!.id,
            name: _name.text,
            phone: _phone.text,
            license: _license.text,
            active: _active,
          ),
          operationKey: this,
        );
        if (!mounted) return;
      }
      if (!mounted) return;
      showSuccessSnack(context, 'Motorista salvo.');
      Navigator.pop(context);
    } on Object catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final creating = widget.driver == null;
    return DetailScaffold(
      title: creating ? 'Novo motorista' : 'Editar motorista',
      operationKey: this,
      bottomBar: FilledButton.icon(
        onPressed: ref.watch(appControllerProvider).pendingWrites
            ? null
            : _save,
        icon: const Icon(Icons.save_outlined),
        label: const Text('Salvar'),
      ),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Form(
            key: _formKey,
            child: Column(
              children: [
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Nome'),
                  validator: (value) => (value?.trim().length ?? 0) < 3
                      ? 'Informe o nome.'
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
                const SizedBox(height: 12),
                TextFormField(
                  controller: _license,
                  decoration: const InputDecoration(labelText: 'CNH'),
                  validator: (value) =>
                      (value?.trim().length ?? 0) < 3 ? 'Informe a CNH.' : null,
                ),
                if (creating) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'E-mail de acesso',
                    ),
                    validator: (value) {
                      final text = value?.trim() ?? '';
                      if (!text.contains('@') || !text.contains('.')) {
                        return 'Informe um e-mail válido.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _password,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Senha inicial (mínimo 6 caracteres)',
                    ),
                    validator: (value) => (value ?? '').length < 6
                        ? 'A senha deve ter pelo menos 6 caracteres.'
                        : null,
                  ),
                ],
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Motorista ativo'),
                  subtitle: const Text(
                    'Inativo mantém o histórico, mas perde o acesso operacional.',
                  ),
                  value: _active,
                  onChanged: (value) => setState(() => _active = value),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Rotas e pontos
// -----------------------------------------------------------------------------

class RoutesAdminScreen extends ConsumerWidget {
  const RoutesAdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(appControllerProvider);
    final routes = adminCatalogOf(ref).routes;
    return DetailScaffold(
      title: 'Rotas e pontos',
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const _RouteFormScreen()),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Nova'),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
        children: [
          if (routes.isEmpty)
            const EmptyState(
              icon: Icons.alt_route_outlined,
              title: 'Nenhuma rota',
              message: 'Cadastre os trajetos e seus pontos de embarque.',
            )
          else
            ...routes.map(
              (route) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    leading: Icon(
                      Icons.alt_route,
                      color: route.active
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).disabledColor,
                    ),
                    title: Text(route.name),
                    subtitle: Text(
                      '${route.origin} → ${route.destination}\n'
                      '${_collegeName(adminCatalogOf(ref), route.collegeId)} · '
                      '${route.stops.length} ponto(s)',
                    ),
                    isThreeLine: true,
                    trailing: StatusChip(
                      label: route.active ? 'Ativa' : 'Inativa',
                      tone: route.active
                          ? StatusTone.success
                          : StatusTone.neutral,
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => _RouteFormScreen(route: route),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _StopDraft {
  _StopDraft({required this.id, String name = '', String time = ''})
    : nameController = TextEditingController(text: name),
      timeController = TextEditingController(text: time);

  final String id;
  final TextEditingController nameController;
  final TextEditingController timeController;

  void dispose() {
    nameController.dispose();
    timeController.dispose();
  }
}

class _RouteFormScreen extends ConsumerStatefulWidget {
  const _RouteFormScreen({this.route});

  final BusRoute? route;

  @override
  ConsumerState<_RouteFormScreen> createState() => _RouteFormScreenState();
}

class _RouteFormScreenState extends ConsumerState<_RouteFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(
    text: widget.route?.name,
  );
  late final TextEditingController _origin = TextEditingController(
    text: widget.route?.origin,
  );
  late final TextEditingController _destination = TextEditingController(
    text: widget.route?.destination,
  );
  late String? _collegeId = widget.route?.collegeId;
  late bool _active = widget.route?.active ?? true;
  late final List<_StopDraft>
  _stops = (widget.route?.stops ?? [Stop(id: '', name: '', order: 1)])
      .map(
        (stop) => _StopDraft(
          id: stop.id.isEmpty
              ? 'stop-${DateTime.now().microsecondsSinceEpoch}-${stop.order}'
              : stop.id,
          name: stop.name,
          time: stop.time ?? '',
        ),
      )
      .toList();
  int _stopSequence = 0;

  @override
  void initState() {
    super.initState();
    _collegeId ??= adminCatalogOf(ref).colleges
        .where((college) => college.active)
        .map((college) => college.id)
        .firstOrNull;
  }

  @override
  void dispose() {
    _name.dispose();
    _origin.dispose();
    _destination.dispose();
    for (final stop in _stops) {
      stop.dispose();
    }
    super.dispose();
  }

  void _addStop() {
    setState(() {
      _stops.add(
        _StopDraft(
          id: 'stop-${DateTime.now().microsecondsSinceEpoch}-${_stopSequence++}',
        ),
      );
    });
  }

  Future<void> _save() async {
    if (ref.read(appControllerProvider).pendingWrites) return;
    if (!_formKey.currentState!.validate()) return;
    if (_collegeId == null) {
      showErrorSnack(context, const AppException('Selecione a faculdade.'));
      return;
    }
    final controller = ref.read(appControllerProvider.notifier);
    final backend = controller.backend;
    try {
      await controller.mutateAndPersist(
        () => backend.saveRoute(
          adminId: controller.currentUser!.id,
          id: widget.route?.id,
          name: _name.text,
          origin: _origin.text,
          destination: _destination.text,
          collegeId: _collegeId!,
          stops: [
            for (var i = 0; i < _stops.length; i++)
              Stop(
                id: _stops[i].id,
                name: _stops[i].nameController.text,
                order: i + 1,
                time: _stops[i].timeController.text.trim().isEmpty
                    ? null
                    : _stops[i].timeController.text.trim(),
              ),
          ],
          active: _active,
        ),
        operationKey: this,
      );
      if (!mounted) return;
      showSuccessSnack(context, 'Rota salva.');
      Navigator.pop(context);
    } on Object catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colleges = adminCatalogOf(ref).colleges;
    return DetailScaffold(
      title: widget.route == null ? 'Nova rota' : 'Editar rota',
      operationKey: this,
      bottomBar: FilledButton.icon(
        onPressed: ref.watch(appControllerProvider).pendingWrites
            ? null
            : _save,
        icon: const Icon(Icons.save_outlined),
        label: const Text('Salvar'),
      ),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Form(
            key: _formKey,
            child: Column(
              children: [
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(
                    labelText: 'Nome da rota',
                    hintText: 'Ipirá → Faculdade',
                  ),
                  validator: (value) => (value?.trim().length ?? 0) < 3
                      ? 'Informe o nome da rota.'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _origin,
                  decoration: const InputDecoration(labelText: 'Origem'),
                  validator: (value) => (value?.trim().isEmpty ?? true)
                      ? 'Informe a origem.'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _destination,
                  decoration: const InputDecoration(labelText: 'Destino'),
                  validator: (value) => (value?.trim().isEmpty ?? true)
                      ? 'Informe o destino.'
                      : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _collegeId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Faculdade atendida',
                  ),
                  items: colleges
                      .map(
                        (college) => DropdownMenuItem(
                          value: college.id,
                          child: Text(
                            college.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setState(() => _collegeId = value),
                  validator: (value) =>
                      value == null ? 'Selecione a faculdade.' : null,
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Rota ativa'),
                  value: _active,
                  onChanged: (value) => setState(() => _active = value),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Pontos de embarque',
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              TextButton.icon(
                onPressed: _addStop,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Adicionar'),
              ),
            ],
          ),
          ...List.generate(_stops.length, (index) {
            final stop = _stops[index];
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 14, right: 8),
                    child: Text('${index + 1}º'),
                  ),
                  Expanded(
                    child: TextFormField(
                      controller: stop.nameController,
                      decoration: const InputDecoration(labelText: 'Ponto'),
                      validator: (value) => (value?.trim().isEmpty ?? true)
                          ? 'Informe o ponto.'
                          : null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 92,
                    child: TextFormField(
                      controller: stop.timeController,
                      decoration: const InputDecoration(
                        labelText: 'Hora',
                        hintText: '06:30',
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remover ponto',
                    onPressed: _stops.length == 1
                        ? null
                        : () {
                            setState(() {
                              _stops.removeAt(index);
                              stop.dispose();
                            });
                          },
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Viagens
// -----------------------------------------------------------------------------

class TripsAdminScreen extends ConsumerWidget {
  const TripsAdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    final backend = controller.backend;
    final trips = adminCatalogOf(ref).trips.toList()
      ..sort((a, b) {
        final byDate = b.serviceDate.compareTo(a.serviceDate);
        if (byDate != 0) return byDate;
        return a.departureTime.compareTo(b.departureTime);
      });
    final today = isoDate(toBahia(backend.clock.nowUtc()));

    return DetailScaffold(
      title: 'Viagens',
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const _TripFormScreen()),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Nova'),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
        children: [
          Text(
            'Cada trecho é uma viagem independente. Cancelar uma viagem '
            'preserva confirmações, presenças e histórico.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          if (trips.isEmpty)
            const EmptyState(
              icon: Icons.event_busy_outlined,
              title: 'Nenhuma viagem',
              message: 'Crie os trechos de ida e volta para as faculdades.',
            )
          else
            ...trips.map(
              (trip) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _AdminTripCard(
                  trip: trip,
                  isToday: trip.serviceDate == today,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AdminTripCard extends ConsumerWidget {
  const _AdminTripCard({required this.trip, required this.isToday});

  final Trip trip;
  final bool isToday;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    final backend = controller.backend;
    final route = adminCatalogOf(ref).routes
        .where((item) => item.id == trip.routeId)
        .toList()
        .firstOrNull;
    final bus = adminCatalogOf(ref).buses
        .where((item) => item.id == trip.busId)
        .toList()
        .firstOrNull;
    final driver = adminCatalogOf(ref).drivers
        .where((item) => item.id == trip.driverId)
        .toList()
        .firstOrNull;
    final confirmed = backend
        .tripInfo(requesterId: adminIdOf(ref), tripId: trip.id)
        .confirmedCount;
    final theme = Theme.of(context);

    Future<void> cancel() async {
      final reason = await showDialog<String>(
        context: context,
        builder: (context) => const _ReasonDialog(
          title: 'Cancelar viagem',
          label: 'Motivo do cancelamento',
          confirmLabel: 'Cancelar viagem',
        ),
      );
      if (reason == null || !context.mounted) return;
      try {
        await controller.mutateAndPersist(
          () => backend.cancelTrip(
            adminId: controller.currentUser!.id,
            tripId: trip.id,
            reason: reason,
          ),
          operationKey: 'cancel-trip:${trip.id}',
        );
        if (!context.mounted) return;
        if (context.mounted) showSuccessSnack(context, 'Viagem cancelada.');
      } on Object catch (error) {
        if (context.mounted) showErrorSnack(context, error);
      }
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                DirectionBadge(direction: trip.direction),
                if (isToday) ...[
                  const SizedBox(width: 6),
                  const StatusChip(label: 'Hoje', tone: StatusTone.info),
                ],
                const Spacer(),
                StatusChip(
                  label: trip.status.label,
                  tone: trip.status == TripStatus.cancelled
                      ? StatusTone.danger
                      : StatusTone.success,
                  icon: trip.status == TripStatus.cancelled
                      ? Icons.block
                      : Icons.event_available_outlined,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              route?.name ?? 'Rota',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              '${formatServiceDate(trip.serviceDate)} · ${trip.departureTime}'
              ' · ${bus?.plate ?? '—'} · ${driver?.name ?? '—'}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '$confirmed/${trip.seatLimit} confirmados · limite '
              '${formatDateTime(trip.boardingDeadlineUtc)}',
              style: theme.textTheme.bodySmall,
            ),
            if (trip.notes != null && trip.notes!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                trip.notes!,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontStyle: FontStyle.italic,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 4,
              children: [
                TextButton.icon(
                  onPressed: trip.status == TripStatus.scheduled
                      ? () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => _TripFormScreen(trip: trip),
                          ),
                        )
                      : null,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Editar'),
                ),
                if (trip.status == TripStatus.scheduled)
                  TextButton.icon(
                    onPressed: controller.pendingWrites ? null : cancel,
                    style: TextButton.styleFrom(
                      foregroundColor: theme.colorScheme.error,
                    ),
                    icon: const Icon(Icons.block, size: 18),
                    label: const Text('Cancelar'),
                  ),
                TextButton.icon(
                  onPressed: () => _repeatTrip(context, ref, trip),
                  icon: const Icon(Icons.event_repeat, size: 18),
                  label: const Text('Repetir'),
                ),
                TextButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ReportsScreen(initialTripId: trip.id),
                    ),
                  ),
                  icon: const Icon(Icons.assessment_outlined, size: 18),
                  label: const Text('Lista'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TripFormScreen extends ConsumerStatefulWidget {
  const _TripFormScreen({this.trip});

  final Trip? trip;

  @override
  ConsumerState<_TripFormScreen> createState() => _TripFormScreenState();
}

class _TripFormScreenState extends ConsumerState<_TripFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late String _serviceDate;
  late TripDirection _direction;
  String? _routeId;
  String? _busId;
  String? _driverId;
  late String _departureTime;
  late String _deadlineTime;
  late final TextEditingController _seatLimit;
  late final TextEditingController _notes;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    final backend = ref.read(backendProvider);
    final now = backend.clock.nowUtc();
    _serviceDate = widget.trip?.serviceDate ?? isoDate(toBahia(now));
    _direction = widget.trip?.direction ?? TripDirection.outbound;
    _departureTime = widget.trip?.departureTime ?? '06:30';
    _deadlineTime = widget.trip == null
        ? '05:45'
        : _timeOfDayString(formatTime(widget.trip!.boardingDeadlineUtc));
    _seatLimit = TextEditingController(
      text: widget.trip?.seatLimit.toString() ?? '32',
    );
    _notes = TextEditingController(text: widget.trip?.notes);
    _routeId =
        widget.trip?.routeId ??
        adminCatalogOf(ref).routes
            .where((route) => route.active)
            .map((route) => route.id)
            .firstOrNull;
    _busId =
        widget.trip?.busId ??
        adminCatalogOf(ref).buses
            .where((bus) => bus.active)
            .map((bus) => bus.id)
            .firstOrNull;
    _driverId =
        widget.trip?.driverId ??
        adminCatalogOf(ref).drivers
            .where((driver) => driver.active)
            .map((driver) => driver.id)
            .firstOrNull;
    _initialized = true;
  }

  @override
  void dispose() {
    _seatLimit.dispose();
    _notes.dispose();
    super.dispose();
  }

  String _timeOfDayString(String value) => value;

  TimeOfDay _parse(String value) {
    final parts = value.split(':');
    return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
  }

  String _format(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}';

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: parseIsoDate(_serviceDate),
      firstDate: DateTime(2024),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() => _serviceDate = isoDate(picked));
    }
  }

  Future<void> _pickDeparture() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _parse(_departureTime),
    );
    if (picked != null) {
      setState(() {
        _departureTime = _format(picked);
        final deadline = _parse(_departureTime);
        final total = deadline.hour * 60 + deadline.minute - 45;
        final adjusted = total < 0 ? total + 24 * 60 : total;
        _deadlineTime =
            '${(adjusted ~/ 60).toString().padLeft(2, '0')}:'
            '${(adjusted % 60).toString().padLeft(2, '0')}';
      });
    }
  }

  Future<void> _pickDeadline() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _parse(_deadlineTime),
    );
    if (picked != null) {
      setState(() => _deadlineTime = _format(picked));
    }
  }

  Future<void> _save() async {
    if (ref.read(appControllerProvider).pendingWrites) return;
    if (!_formKey.currentState!.validate()) return;
    if (_routeId == null || _busId == null || _driverId == null) {
      showErrorSnack(
        context,
        const AppException('Selecione rota, ônibus e motorista.'),
      );
      return;
    }
    final controller = ref.read(appControllerProvider.notifier);
    final backend = controller.backend;
    try {
      await controller.mutateAndPersist(
        () => backend.saveTrip(
          adminId: controller.currentUser!.id,
          id: widget.trip?.id,
          serviceDate: _serviceDate,
          direction: _direction,
          routeId: _routeId!,
          departureTime: _departureTime,
          deadlineTime: _deadlineTime,
          busId: _busId!,
          driverId: _driverId!,
          seatLimit: int.parse(_seatLimit.text.trim()),
          notes: _notes.text,
        ),
        operationKey: this,
      );
      if (!mounted) return;
      showSuccessSnack(context, 'Viagem salva.');
      Navigator.pop(context);
    } on Object catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_initialized) return const SizedBox.shrink();
    final backend = ref.watch(backendProvider);
    final routes = adminCatalogOf(ref).routes
        .where((route) => route.active || route.id == _routeId)
        .toList();
    final buses = adminCatalogOf(ref).buses
        .where((bus) => bus.active || bus.id == _busId)
        .toList();
    final drivers = adminCatalogOf(ref).drivers
        .where((driver) => driver.active || driver.id == _driverId)
        .toList();

    return DetailScaffold(
      title: widget.trip == null ? 'Nova viagem' : 'Editar viagem',
      operationKey: this,
      bottomBar: FilledButton.icon(
        onPressed: ref.watch(appControllerProvider).pendingWrites
            ? null
            : _save,
        icon: const Icon(Icons.save_outlined),
        label: const Text('Salvar'),
      ),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.trip != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Confirmações já realizadas: '
                '${backend.tripInfo(requesterId: adminIdOf(ref), tripId: widget.trip!.id).confirmedCount}. Alterações de '
                'horário não notificam automaticamente os estudantes.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: 12),
          ],
          Form(
            key: _formKey,
            child: Column(
              children: [
                InkWell(
                  onTap: _pickDate,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Data de serviço',
                      prefixIcon: Icon(Icons.calendar_today_outlined),
                    ),
                    child: Text(formatServiceDate(_serviceDate)),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<TripDirection>(
                  initialValue: _direction,
                  decoration: const InputDecoration(labelText: 'Sentido'),
                  items: TripDirection.values
                      .map(
                        (direction) => DropdownMenuItem(
                          value: direction,
                          child: Text(direction.label),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setState(() => _direction = value!),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _routeId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Rota'),
                  items: routes
                      .map(
                        (route) => DropdownMenuItem(
                          value: route.id,
                          child: Text(
                            route.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setState(() => _routeId = value),
                  validator: (value) =>
                      value == null ? 'Selecione a rota.' : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: _pickDeparture,
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Saída',
                            prefixIcon: Icon(Icons.schedule),
                          ),
                          child: Text(_departureTime),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: InkWell(
                        onTap: _pickDeadline,
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Limite',
                            prefixIcon: Icon(Icons.timer_outlined),
                          ),
                          child: Text(_deadlineTime),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'O limite deve ser anterior à saída. No instante do '
                    'limite a janela é considerada encerrada.',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _busId,
                  decoration: const InputDecoration(labelText: 'Ônibus'),
                  items: buses
                      .map(
                        (bus) => DropdownMenuItem(
                          value: bus.id,
                          child: Text(
                            '${bus.plate} · ${bus.model}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setState(() => _busId = value),
                  validator: (value) =>
                      value == null ? 'Selecione o ônibus.' : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _driverId,
                  decoration: const InputDecoration(labelText: 'Motorista'),
                  items: drivers
                      .map(
                        (driver) => DropdownMenuItem(
                          value: driver.id,
                          child: Text(driver.name),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setState(() => _driverId = value),
                  validator: (value) =>
                      value == null ? 'Selecione o motorista.' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _seatLimit,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Limite de confirmações',
                  ),
                  validator: (value) {
                    final number = int.tryParse(value?.trim() ?? '');
                    if (number == null || number <= 0) {
                      return 'Informe um limite maior que zero.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _notes,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Observações operacionais (opcional)',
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

// -----------------------------------------------------------------------------
// Avisos
// -----------------------------------------------------------------------------

class NoticesAdminScreen extends ConsumerWidget {
  const NoticesAdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(appControllerProvider);
    final notices = adminCatalogOf(ref).notices.toList()
      ..sort((a, b) => b.publishedAtUtc.compareTo(a.publishedAtUtc));
    return DetailScaffold(
      title: 'Avisos',
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const _NoticeFormScreen()),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Publicar'),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
        children: [
          if (notices.isEmpty)
            const EmptyState(
              icon: Icons.campaign_outlined,
              title: 'Nenhum aviso',
              message: 'Publique comunicados para estudantes e motoristas.',
            )
          else
            ...notices.map(
              (notice) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: ListTile(
                    leading: Icon(
                      Icons.campaign_outlined,
                      color: notice.active
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).disabledColor,
                    ),
                    title: Text(notice.title),
                    subtitle: Text(
                      '${notice.audience.label} · '
                      '${notice.collegeId == null ? 'Todas as faculdades' : _collegeName(adminCatalogOf(ref), notice.collegeId)}'
                      '\n${formatDateTime(notice.publishedAtUtc)}',
                    ),
                    isThreeLine: true,
                    trailing: StatusChip(
                      label: notice.active ? 'Ativo' : 'Inativo',
                      tone: notice.active
                          ? StatusTone.success
                          : StatusTone.neutral,
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => _NoticeFormScreen(notice: notice),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _NoticeFormScreen extends ConsumerStatefulWidget {
  const _NoticeFormScreen({this.notice});

  final Notice? notice;

  @override
  ConsumerState<_NoticeFormScreen> createState() => _NoticeFormScreenState();
}

class _NoticeFormScreenState extends ConsumerState<_NoticeFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title = TextEditingController(
    text: widget.notice?.title,
  );
  late final TextEditingController _body = TextEditingController(
    text: widget.notice?.body,
  );
  late NoticeAudience _audience = widget.notice?.audience ?? NoticeAudience.all;
  late String? _collegeId = widget.notice?.collegeId;
  late bool _active = widget.notice?.active ?? true;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (ref.read(appControllerProvider).pendingWrites) return;
    if (!_formKey.currentState!.validate()) return;
    final controller = ref.read(appControllerProvider.notifier);
    final backend = controller.backend;
    try {
      if (widget.notice == null) {
        await controller.mutateAndPersist(
          () => backend.publishNotice(
            adminId: controller.currentUser!.id,
            title: _title.text,
            body: _body.text,
            audience: _audience,
            collegeId: _collegeId,
          ),
          operationKey: this,
        );
        if (!mounted) return;
      } else {
        await controller.mutateAndPersist(
          () => backend.updateNotice(
            adminId: controller.currentUser!.id,
            noticeId: widget.notice!.id,
            title: _title.text,
            body: _body.text,
            audience: _audience,
            collegeId: _collegeId,
            active: _active,
          ),
          operationKey: this,
        );
        if (!mounted) return;
      }
      showSuccessSnack(context, 'Aviso salvo.');
      Navigator.pop(context);
    } on Object catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colleges = adminCatalogOf(ref).colleges;
    return DetailScaffold(
      title: widget.notice == null ? 'Publicar aviso' : 'Editar aviso',
      operationKey: this,
      bottomBar: FilledButton.icon(
        onPressed: ref.watch(appControllerProvider).pendingWrites
            ? null
            : _save,
        icon: const Icon(Icons.save_outlined),
        label: const Text('Salvar'),
      ),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Form(
            key: _formKey,
            child: Column(
              children: [
                TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(labelText: 'Título'),
                  validator: (value) => (value?.trim().length ?? 0) < 3
                      ? 'Informe o título.'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _body,
                  maxLines: 5,
                  decoration: const InputDecoration(labelText: 'Mensagem'),
                  validator: (value) => (value?.trim().length ?? 0) < 5
                      ? 'Escreva a mensagem.'
                      : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<NoticeAudience>(
                  initialValue: _audience,
                  decoration: const InputDecoration(labelText: 'Público'),
                  items: NoticeAudience.values
                      .map(
                        (audience) => DropdownMenuItem(
                          value: audience,
                          child: Text(audience.label),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setState(() => _audience = value!),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue: _collegeId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Faculdade (opcional)',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Todas as faculdades'),
                    ),
                    ...colleges.map(
                      (college) => DropdownMenuItem<String?>(
                        value: college.id,
                        child: Text(
                          college.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (value) => setState(() => _collegeId = value),
                ),
                if (widget.notice != null) ...[
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Aviso ativo'),
                    subtitle: const Text(
                      'Inativo deixa de aparecer, mas permanece no histórico.',
                    ),
                    value: _active,
                    onChanged: (value) => setState(() => _active = value),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Consultas, frequência e auditoria
// -----------------------------------------------------------------------------

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key, this.initialTripId});

  final String? initialTripId;

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  String? _tripId;

  @override
  void initState() {
    super.initState();
    _tripId = widget.initialTripId;
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(appControllerProvider);
    final admin = controller.currentUser;
    if (admin == null) return const SizedBox.shrink();
    final backend = controller.backend;
    final trips = adminCatalogOf(ref).trips.toList()
      ..sort((a, b) {
        final byDate = b.serviceDate.compareTo(a.serviceDate);
        if (byDate != 0) return byDate;
        return a.departureTime.compareTo(b.departureTime);
      });
    _tripId ??= trips.isEmpty ? null : trips.first.id;
    final trip = _tripId == null
        ? null
        : trips.where((item) => item.id == _tripId).toList().firstOrNull;
    final entries = trip == null
        ? const <StudentHistoryEntry>[]
        : backend.tripReport(adminId: admin.id, tripId: trip.id);
    final confirmed = entries
        .where(
          (entry) => entry.confirmation.status == ConfirmationStatus.confirmed,
        )
        .toList();
    final present = confirmed
        .where((entry) => entry.attendance?.status == AttendanceStatus.present)
        .length;
    final absent = confirmed
        .where((entry) => entry.attendance?.status == AttendanceStatus.absent)
        .length;
    final pending = confirmed.length - present - absent;
    final users = {for (final user in adminCatalogOf(ref).users) user.id: user};

    return DetailScaffold(
      title: 'Consultas e frequência',
      actions: [
        IconButton(
          tooltip: 'Exportar lista em CSV',
          icon: const Icon(Icons.download_outlined),
          onPressed: trip == null || entries.isEmpty
              ? null
              : () => exportCsv(
                  context,
                  fileName:
                      'lista_${trip.serviceDate}_${trip.direction.name}_'
                      '${trip.departureTime.replaceAll(':', 'h')}.csv',
                  rows: [
                    [
                      'Estudante',
                      'Telefone',
                      'Confirmação',
                      'Presença',
                      'Atualizado em',
                      'Observação',
                    ],
                    for (final entry in entries)
                      [
                        users[entry.confirmation.studentId]?.name ??
                            entry.confirmation.studentId,
                        users[entry.confirmation.studentId]?.phone ?? '',
                        entry.confirmation.walkIn
                            ? 'Sem confirmação'
                            : entry.confirmation.status ==
                                  ConfirmationStatus.confirmed
                            ? 'Confirmado'
                            : 'Cancelado',
                        (entry.attendance?.status ??
                                AttendanceStatus.notChecked)
                            .label,
                        entry.attendance == null
                            ? ''
                            : formatDateTime(entry.attendance!.updatedAtUtc),
                        entry.attendance?.note ?? '',
                      ],
                  ],
                ),
        ),
      ],
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (trips.isEmpty)
            const EmptyState(
              icon: Icons.event_busy_outlined,
              title: 'Nenhuma viagem cadastrada',
              message: 'Crie viagens para consultar confirmações e presenças.',
            )
          else ...[
            DropdownButtonFormField<String>(
              initialValue: _tripId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Viagem',
                prefixIcon: Icon(Icons.event_note_outlined),
              ),
              items: trips
                  .map(
                    (item) => DropdownMenuItem(
                      value: item.id,
                      child: Text(
                        '${item.direction.label} · '
                        '${formatServiceDate(item.serviceDate)} '
                        '${item.departureTime} · ${_routeName(adminCatalogOf(ref), item.routeId)}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (value) => setState(() => _tripId = value),
            ),
            if (trip != null) ...[
              const SizedBox(height: 12),
              SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        DirectionBadge(direction: trip.direction),
                        const Spacer(),
                        StatusChip(
                          label: trip.status.label,
                          tone: trip.status == TripStatus.cancelled
                              ? StatusTone.danger
                              : StatusTone.success,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    InfoLine(
                      icon: Icons.alt_route_outlined,
                      label: 'Rota',
                      value: _routeName(adminCatalogOf(ref), trip.routeId),
                    ),
                    InfoLine(
                      icon: Icons.directions_bus_outlined,
                      label: 'Ônibus e motorista',
                      value:
                          '${_busName(adminCatalogOf(ref), trip.busId)} · '
                          '${_driverName(adminCatalogOf(ref), trip.driverId)}',
                    ),
                    InfoLine(
                      icon: Icons.timer_outlined,
                      label: 'Limite de confirmação',
                      value: formatDateTime(trip.boardingDeadlineUtc),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: StatTile(
                      label: 'Confirmados',
                      value: '${confirmed.length}/${trip.seatLimit}',
                      icon: Icons.groups_outlined,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: StatTile(
                      label: 'Presentes',
                      value: '$present',
                      icon: Icons.how_to_reg_outlined,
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
                      label: 'Faltas',
                      value: '$absent',
                      icon: Icons.person_off_outlined,
                      tone: StatusTone.danger,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: StatTile(
                      label: 'Sem conferência',
                      value: '$pending',
                      icon: Icons.help_outline,
                      tone: StatusTone.warning,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SectionCard(
                title: 'Estudantes da viagem',
                subtitle: 'Confirmações e presença registrada',
                child: entries.isEmpty
                    ? const EmptyState(
                        icon: Icons.groups_outlined,
                        title: 'Sem registros',
                        message: 'Nenhum estudante confirmou este trecho.',
                      )
                    : Column(
                        children: entries
                            .map(
                              (entry) =>
                                  _ReportEntryRow(entry: entry, trip: trip),
                            )
                            .toList(),
                      ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _ReportEntryRow extends ConsumerWidget {
  const _ReportEntryRow({required this.entry, required this.trip});

  final StudentHistoryEntry entry;
  final Trip trip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    final admin = controller.currentUser;
    if (admin == null) return const SizedBox.shrink();
    final backend = controller.backend;
    final student = adminCatalogOf(ref).users
        .firstWhere((user) => user.id == entry.confirmation.studentId);
    final status = entry.attendance?.status ?? AttendanceStatus.notChecked;
    final theme = Theme.of(context);

    Future<void> correct() async {
      final result = await showDialog<_CorrectionResult>(
        context: context,
        builder: (context) => _AttendanceCorrectionDialog(current: status),
      );
      if (result == null || !context.mounted) return;
      try {
        await controller.mutateAndPersist(
          () => backend.adminCorrectAttendance(
            adminId: admin.id,
            tripId: trip.id,
            studentId: student.id,
            status: result.status,
            reason: result.reason,
          ),
          operationKey:
              'correct-attendance:${trip.id}:${student.id}:${result.status.name}:${result.reason}',
        );
        if (!context.mounted) return;
        if (context.mounted) {
          showSuccessSnack(context, 'Presença corrigida e auditada.');
        }
      } on Object catch (error) {
        if (context.mounted) showErrorSnack(context, error);
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                child: Text(
                  student.name.characters.first.toUpperCase(),
                  style: const TextStyle(fontSize: 13),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      student.name,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      entry.confirmation.status == ConfirmationStatus.confirmed
                          ? 'Confirmado em '
                                '${formatDateTime(entry.confirmation.createdAtUtc)}'
                          : 'Confirmação cancelada',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              StatusChip(
                label: status.label,
                icon: iconForAttendance(status),
                tone: toneForAttendance(status),
              ),
            ],
          ),
          if (entry.attendance?.note != null)
            Padding(
              padding: const EdgeInsets.only(left: 40, top: 4),
              child: Text(
                'Correção: ${entry.attendance!.note}',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontStyle: FontStyle.italic,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (entry.confirmation.status == ConfirmationStatus.confirmed)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: controller.pendingWrites ? null : correct,
                icon: const Icon(Icons.edit_note, size: 18),
                label: const Text('Corrigir presença'),
              ),
            ),
        ],
      ),
    );
  }
}

class _CorrectionResult {
  const _CorrectionResult(this.status, this.reason);

  final AttendanceStatus status;
  final String reason;
}

class _AttendanceCorrectionDialog extends StatefulWidget {
  const _AttendanceCorrectionDialog({required this.current});

  final AttendanceStatus current;

  @override
  State<_AttendanceCorrectionDialog> createState() =>
      _AttendanceCorrectionDialogState();
}

class _AttendanceCorrectionDialogState
    extends State<_AttendanceCorrectionDialog> {
  late AttendanceStatus _status = widget.current == AttendanceStatus.absent
      ? AttendanceStatus.absent
      : AttendanceStatus.present;
  final _reason = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _submit() {
    if (_reason.text.trim().length < 5) {
      setState(() => _error = 'Informe o motivo (mínimo 5 caracteres).');
      return;
    }
    Navigator.pop(context, _CorrectionResult(_status, _reason.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Corrigir presença'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'A correção é registrada na auditoria com autor, horário e motivo.',
          ),
          const SizedBox(height: 12),
          SegmentedButton<AttendanceStatus>(
            segments: const [
              ButtonSegment(
                value: AttendanceStatus.present,
                label: Text('Presente'),
                icon: Icon(Icons.check),
              ),
              ButtonSegment(
                value: AttendanceStatus.absent,
                label: Text('Falta'),
                icon: Icon(Icons.close),
              ),
            ],
            selected: {_status},
            onSelectionChanged: (value) =>
                setState(() => _status = value.first),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _reason,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: 'Motivo da correção',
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
        FilledButton(onPressed: _submit, child: const Text('Salvar correção')),
      ],
    );
  }
}

class AuditScreen extends ConsumerWidget {
  const AuditScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    final admin = controller.currentUser;
    if (admin == null) return const SizedBox.shrink();
    final entries = controller.backend.auditEntries(admin.id);
    final theme = Theme.of(context);
    return DetailScaffold(
      title: 'Auditoria',
      child: entries.isEmpty
          ? const EmptyState(
              icon: Icons.history,
              title: 'Sem registros',
              message: 'Ações administrativas aparecerão aqui.',
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: entries.length,
              itemBuilder: (context, index) {
                final entry = entries[index];
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: const Icon(Icons.history),
                    title: Text(entry.action),
                    subtitle: Text(
                      '${entry.actorName} · ${formatDateTime(entry.recordedAtUtc)}'
                      '${entry.details == null ? '' : '\n${entry.details}'}',
                    ),
                    isThreeLine: entry.details != null,
                    trailing: Text(
                      entry.entity,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

// -----------------------------------------------------------------------------
// Diálogo de motivo reutilizável
// -----------------------------------------------------------------------------

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({
    required this.title,
    required this.label,
    required this.confirmLabel,
  });

  final String title;
  final String label;
  final String confirmLabel;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_controller.text.trim().length < 5) {
      setState(() => _error = 'Informe o motivo (mínimo 5 caracteres).');
      return;
    }
    Navigator.pop(context, _controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'O histórico será preservado e a ação ficará registrada na '
            'auditoria.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            maxLines: 3,
            autofocus: true,
            decoration: InputDecoration(
              labelText: widget.label,
              errorText: _error,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Voltar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: _submit,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Utilitários
// -----------------------------------------------------------------------------

String _collegeName(AdminCatalog data, String? collegeId) {
  for (final college in data.colleges) {
    if (college.id == collegeId) return college.name;
  }
  return 'Faculdade removida';
}

String _routeName(AdminCatalog data, String routeId) {
  for (final route in data.routes) {
    if (route.id == routeId) return route.name;
  }
  return 'Rota removida';
}

String _busName(AdminCatalog data, String busId) {
  for (final bus in data.buses) {
    if (bus.id == busId) return bus.plate;
  }
  return 'Ônibus removido';
}

String _driverName(AdminCatalog data, String driverId) {
  for (final driver in data.drivers) {
    if (driver.id == driverId) return driver.name;
  }
  return 'Motorista removido';
}

/// Repete a viagem em outras datas: período + dias da semana. As datas com
/// conflito de motorista ou ônibus, ou que já têm a viagem, são puladas.
Future<void> _repeatTrip(BuildContext context, WidgetRef ref, Trip trip) async {
  final request = await showDialog<_RepeatRequest>(
    context: context,
    builder: (_) => _RepeatTripDialog(trip: trip),
  );
  if (request == null || !context.mounted) return;
  final controller = ref.read(appControllerProvider.notifier);
  try {
    final result = await controller.mutateAndPersist(
      () => controller.backend.repeatTrip(
        adminId: adminIdOf(ref),
        tripId: trip.id,
        fromDate: request.from,
        toDate: request.to,
        weekdays: request.weekdays,
      ),
      operationKey:
          'repeat:${trip.id}:${request.from}:${request.to}:${(request.weekdays.toList()..sort()).join(',')}',
    );
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${result.created.length} viagem(ns) criada(s)'),
        content: SingleChildScrollView(
          child: Text(
            result.skipped.isEmpty
                ? 'Todas as datas do período foram criadas.'
                : ['Datas puladas:', ...result.skipped].join(lineBreak),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  } on Object catch (error) {
    if (context.mounted) showErrorSnack(context, error);
  }
}

class _RepeatRequest {
  const _RepeatRequest(this.from, this.to, this.weekdays);

  final String from;
  final String to;
  final Set<int> weekdays;
}

class _RepeatTripDialog extends StatefulWidget {
  const _RepeatTripDialog({required this.trip});

  final Trip trip;

  @override
  State<_RepeatTripDialog> createState() => _RepeatTripDialogState();
}

class _RepeatTripDialogState extends State<_RepeatTripDialog> {
  static const _labels = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];
  late DateTime _from;
  late DateTime _to;
  final Set<int> _weekdays = {1, 2, 3, 4, 5};

  @override
  void initState() {
    super.initState();
    final base = parseIsoDate(widget.trip.serviceDate);
    final today = DateUtils.dateOnly(DateTime.now());
    final next = base.add(const Duration(days: 1));
    _from = next.isBefore(today) ? today : next;
    _to = _from.add(const Duration(days: 27));
  }

  Future<void> _pickRange() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDateRangePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      initialDateRange: DateTimeRange(start: _from, end: _to),
      helpText: 'Período da repetição',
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
    final trip = widget.trip;
    return AlertDialog(
      title: const Text('Repetir viagem'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${trip.direction.label} · saída ${trip.departureTime}. '
              'Mesma rota, ônibus, motorista, limite e prazo.',
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _pickRange,
              icon: const Icon(Icons.date_range),
              label: Text(
                '${formatServiceDate(isoDate(_from))} a '
                '${formatServiceDate(isoDate(_to))}',
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var day = 1; day <= 7; day++)
                  FilterChip(
                    label: Text(_labels[day - 1]),
                    selected: _weekdays.contains(day),
                    onSelected: (selected) => setState(
                      () =>
                          selected ? _weekdays.add(day) : _weekdays.remove(day),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Voltar'),
        ),
        FilledButton(
          onPressed: _weekdays.isEmpty
              ? null
              : () => Navigator.pop(
                  context,
                  _RepeatRequest(
                    isoDate(_from),
                    isoDate(_to),
                    Set.of(_weekdays),
                  ),
                ),
          child: const Text('Criar viagens'),
        ),
      ],
    );
  }
}

/// Quebra de linha para textos montados a partir de listas.
const lineBreak = '\n';
