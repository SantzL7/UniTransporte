import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/theme.dart';
import 'data/controller.dart';
import 'data/models.dart';
import 'data/store.dart';
import 'features/admin.dart';
import 'features/admin_management.dart';
import 'features/auth.dart';
import 'features/common.dart';
import 'features/driver.dart';
import 'features/help.dart';
import 'features/student.dart';
import 'features/widgets.dart';

final GoRouter appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(path: '/', builder: (context, state) => const AuthGate()),
    GoRoute(
      path: '/cadastro',
      builder: (context, state) => const SignupScreen(),
    ),
  ],
);

/// Permite avisar falhas de gravação fora de uma tela específica.
final GlobalKey<ScaffoldMessengerState> appMessengerKey = GlobalKey();

class UniTransporteApp extends ConsumerStatefulWidget {
  const UniTransporteApp({super.key});

  @override
  ConsumerState<UniTransporteApp> createState() => _UniTransporteAppState();
}

class _UniTransporteAppState extends ConsumerState<UniTransporteApp> {
  StreamSubscription<Object>? _persistErrors;

  @override
  void initState() {
    super.initState();
    _persistErrors = ref
        .read(appControllerProvider)
        .persistErrors
        .listen(
          (error) => appMessengerKey.currentState?.showSnackBar(
            SnackBar(
              content: Text(
                error is AppException
                    ? error.message
                    : 'Não foi possível salvar a última alteração no '
                          'servidor. Verifique a conexão e tente de novo.',
              ),
              backgroundColor: Colors.red.shade800,
            ),
          ),
        );
  }

  @override
  void dispose() {
    _persistErrors?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      scaffoldMessengerKey: appMessengerKey,
      title: 'UniTransporte',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      routerConfig: appRouter,
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
    );
  }
}

class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    final user = controller.currentUser;
    if (user == null) return const LoginScreen();
    if (user.mustChangePassword) return FirstAccessPasswordScreen(user: user);
    return AppShell(user: user);
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.user});

  final UserAccount user;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final pages = _pagesFor(widget.user.role);
    final destinations = _destinationsFor(widget.user.role);
    if (_index >= pages.length) _index = 0;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const AppLogo(size: 30),
            const SizedBox(width: 10),
            const Flexible(
              child: Text('UniTransporte', overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Como usar',
            icon: const Icon(Icons.help_outline),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => HelpScreen(role: widget.user.role),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Tooltip(
              message: '${widget.user.name} · ${widget.user.role.label}',
              child: CircleAvatar(
                radius: 17,
                backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                child: Text(
                  _initials(widget.user.name),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
        destinations: destinations,
      ),
    );
  }

  List<Widget> _pagesFor(UserRole role) => switch (role) {
    UserRole.student => const [
      StudentHomeView(),
      StudentTripsView(),
      NoticesView(),
      ProfileView(),
    ],
    UserRole.driver => const [DriverTripsView(), NoticesView(), ProfileView()],
    UserRole.admin => const [
      AdminDashboardView(),
      ApprovalsView(),
      AdminManagementView(),
      NoticesView(),
      ProfileView(),
    ],
  };

  List<NavigationDestination> _destinationsFor(UserRole role) => switch (role) {
    UserRole.student => const [
      NavigationDestination(
        icon: Icon(Icons.home_outlined),
        selectedIcon: Icon(Icons.home),
        label: 'Início',
      ),
      NavigationDestination(
        icon: Icon(Icons.directions_bus_outlined),
        selectedIcon: Icon(Icons.directions_bus),
        label: 'Viagens',
      ),
      NavigationDestination(
        icon: Icon(Icons.campaign_outlined),
        selectedIcon: Icon(Icons.campaign),
        label: 'Avisos',
      ),
      NavigationDestination(
        icon: Icon(Icons.person_outline),
        selectedIcon: Icon(Icons.person),
        label: 'Perfil',
      ),
    ],
    UserRole.driver => const [
      NavigationDestination(
        icon: Icon(Icons.directions_bus_outlined),
        selectedIcon: Icon(Icons.directions_bus),
        label: 'Viagens',
      ),
      NavigationDestination(
        icon: Icon(Icons.campaign_outlined),
        selectedIcon: Icon(Icons.campaign),
        label: 'Avisos',
      ),
      NavigationDestination(
        icon: Icon(Icons.person_outline),
        selectedIcon: Icon(Icons.person),
        label: 'Perfil',
      ),
    ],
    UserRole.admin => const [
      NavigationDestination(
        icon: Icon(Icons.dashboard_outlined),
        selectedIcon: Icon(Icons.dashboard),
        label: 'Painel',
      ),
      NavigationDestination(
        icon: Icon(Icons.fact_check_outlined),
        selectedIcon: Icon(Icons.fact_check),
        label: 'Aprovações',
      ),
      NavigationDestination(
        icon: Icon(Icons.tune_outlined),
        selectedIcon: Icon(Icons.tune),
        label: 'Gestão',
      ),
      NavigationDestination(
        icon: Icon(Icons.campaign_outlined),
        selectedIcon: Icon(Icons.campaign),
        label: 'Avisos',
      ),
      NavigationDestination(
        icon: Icon(Icons.person_outline),
        selectedIcon: Icon(Icons.person),
        label: 'Perfil',
      ),
    ],
  };
}

String _initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  if (parts.isEmpty || parts.first.isEmpty) return '?';
  if (parts.length == 1) return parts.first.characters.first.toUpperCase();
  return '${parts.first.characters.first}${parts.last.characters.first}'
      .toUpperCase();
}
