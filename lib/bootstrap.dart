import 'package:material_ui/material_ui.dart';

import 'core/theme.dart';

/// A inicialização tem carregamento e recuperação visíveis, inclusive quando
/// uma rede indisponível ou configuração inválida impede abrir o aplicativo.
class BootstrapApp extends StatefulWidget {
  const BootstrapApp({super.key, required this.load});
  final Future<Widget> Function() load;

  @override
  State<BootstrapApp> createState() => _BootstrapAppState();
}

class _BootstrapAppState extends State<BootstrapApp> {
  late Future<Widget> _application;

  @override
  void initState() {
    super.initState();
    _application = widget.load().timeout(const Duration(seconds: 45));
  }

  void _retry() => setState(() {
    _application = widget.load().timeout(const Duration(seconds: 45));
  });

  @override
  Widget build(BuildContext context) => FutureBuilder<Widget>(
    future: _application,
    builder: (context, snapshot) {
      if (snapshot.hasData) return snapshot.data!;
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: snapshot.hasError
                      ? [
                          const Icon(Icons.cloud_off_outlined, size: 48),
                          const SizedBox(height: 16),
                          const Text(
                            'Não foi possível abrir o UniTransporte.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Confira a conexão. Se o problema continuar, '
                            'procure a administração do transporte.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 20),
                          FilledButton(
                            onPressed: _retry,
                            child: const Text('Tentar novamente'),
                          ),
                        ]
                      : const [
                          CircularProgressIndicator(
                            semanticsLabel: 'Abrindo UniTransporte',
                          ),
                          SizedBox(height: 20),
                          Text('Preparando suas viagens…'),
                        ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
