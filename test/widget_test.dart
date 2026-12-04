import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:unitransporte/app.dart';
import 'package:unitransporte/data/backend.dart';
import 'package:unitransporte/data/controller.dart';
import 'package:unitransporte/data/models.dart';
import 'package:unitransporte/data/seed.dart';
import 'package:unitransporte/data/store.dart';
import 'package:unitransporte/features/student.dart';

final _seedAt = DateTime.utc(2026, 12, 1, 10);

/// Localiza um widget dentro do cartão de uma viagem específica. Evita
/// depender da ordem/scroll da lista, que tem viagens de hoje e de amanhã.
Finder _inTrip(String tripId, Finder matching) => find.descendant(
  of: find.byWidgetPredicate(
    (widget) => widget is StudentTripCard && widget.trip.id == tripId,
  ),
  matching: matching,
);

/// Monta o app com o seed de [_seedAt]. [later] avança o relógio do backend
/// em relação ao seed, para simular prazos encerrados.
Future<LocalBackend> _pumpApp(
  WidgetTester tester, {
  Duration later = Duration.zero,
  LocalStore? store,
}) async {
  await initializeDateFormatting('pt_BR');
  final backend = LocalBackend(
    data: buildSeed(_seedAt),
    store: store ?? MemoryStore(),
    clock: FixedClock(_seedAt.add(later)),
  );
  // O roteador é global: cada teste começa na tela inicial.
  appRouter.go('/');
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [backendProvider.overrideWithValue(backend)],
      child: const UniTransporteApp(),
    ),
  );
  await tester.pumpAndSettle();
  return backend;
}

/// Controla a conclusão e a falha do armazenamento sem substituir o controller
/// nem devolver um estado de interface artificial.
class _ControlledStore extends MemoryStore {
  bool failWrites = false;
  bool failReads = false;
  Completer<void>? nextWrite;
  int writes = 0;

  @override
  Future<void> save(String value) async {
    writes++;
    final gate = nextWrite;
    nextWrite = null;
    if (gate != null) await gate.future;
    if (failWrites) {
      throw const AppException('Gravação recusada no teste.');
    }
    await super.save(value);
  }

  @override
  Future<String?> load() {
    if (failReads) {
      return Future.error(
        const AppException('Servidor indisponível no teste.'),
      );
    }
    return super.load();
  }
}

Future<void> _openNewCollege(WidgetTester tester) async {
  await _goTo(tester, 'Gestão');
  await _tap(tester, find.text('Faculdades'));
  await _tap(tester, find.text('Nova'));
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Nome'),
    'Faculdade de Teste',
  );
  await tester.enterText(find.widgetWithText(TextFormField, 'Cidade'), 'Ipirá');
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _goTo(WidgetTester tester, String tab) =>
    _tap(tester, find.widgetWithText(NavigationDestination, tab));

const _admin = 'user-admin';
const _maria = 'user-maria';
const _auroraIda = 'trip-aurora-ida-hoje';
const _auroraVolta = 'trip-aurora-volta-hoje';

bool _confirmed(LocalBackend backend, String tripId) => backend
    .studentTripStatus(requesterId: _admin, tripId: tripId, studentId: _maria)
    .isConfirmed;

UserAccount _account(LocalBackend backend, String id) =>
    backend.adminCatalog(_admin).users.singleWhere((user) => user.id == id);

Future<void> _signIn(WidgetTester tester, String email, String password) async {
  await tester.enterText(find.widgetWithText(TextFormField, 'E-mail'), email);
  await tester.enterText(find.widgetWithText(TextFormField, 'Senha'), password);
  await tester.tap(find.byIcon(Icons.login));
  await tester.pumpAndSettle();
}

void main() {
  group('Persistência e estados de interface', () {
    testWidgets('salvar aguarda o armazenamento e bloqueia envio duplicado', (
      tester,
    ) async {
      final store = _ControlledStore();
      final backend = await _pumpApp(tester, store: store);
      await _signIn(tester, 'admin@unitransporte.demo', 'admin123');
      await backend.flush(throwOnError: true);
      await _openNewCollege(tester);
      final writesBefore = store.writes;
      final gate = Completer<void>();
      store.nextWrite = gate;

      await tester.tap(find.text('Salvar'));
      await tester.pump();

      expect(find.text('Salvando alteração…'), findsOneWidget);
      expect(find.text('Faculdade salva.'), findsNothing);
      expect(find.text('Nova faculdade'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.ancestor(
                of: find.text('Salvar'),
                matching: find.byWidgetPredicate(
                  (widget) => widget is FilledButton,
                ),
              ),
            )
            .onPressed,
        isNull,
      );

      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Salvando alteração…'), findsNothing);
      expect(find.text('Nova faculdade'), findsNothing);
      expect(find.text('Faculdade salva.'), findsOneWidget);
      expect(store.writes, writesBefore + 1);
      expect((await store.load())!, contains('Faculdade de Teste'));
    });

    testWidgets('falha ao salvar mantém o formulário e não anuncia sucesso', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final store = _ControlledStore();
      final backend = await _pumpApp(tester, store: store);
      await _signIn(tester, 'admin@unitransporte.demo', 'admin123');
      await backend.flush(throwOnError: true);
      await _openNewCollege(tester);
      store.failWrites = true;

      await _tap(tester, find.text('Salvar'));

      expect(find.text('Nova faculdade'), findsOneWidget);
      expect(find.text('Faculdade salva.'), findsNothing);
      expect(find.text('Tentar salvar'), findsOneWidget);
      expect(find.text('Gravação recusada no teste.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect((await store.load())!, isNot(contains('Faculdade de Teste')));

      store.failWrites = false;
      await _tap(tester, find.text('Salvar'));
      expect(find.text('Nova faculdade'), findsNothing);
      expect(find.text('Faculdade salva.'), findsOneWidget);
      expect(
        backend
            .adminCatalog(_admin)
            .colleges
            .where((college) => college.name == 'Faculdade de Teste'),
        hasLength(1),
      );
    });

    testWidgets('nova tentativa global não duplica ao concluir o formulário', (
      tester,
    ) async {
      final store = _ControlledStore();
      final backend = await _pumpApp(tester, store: store);
      await _signIn(tester, 'admin@unitransporte.demo', 'admin123');
      await backend.flush(throwOnError: true);
      await _openNewCollege(tester);
      store.failWrites = true;
      await _tap(tester, find.text('Salvar'));
      store.failWrites = false;
      await _tap(tester, find.text('Tentar salvar'));
      final writesAfterRetry = store.writes;

      await _tap(tester, find.text('Salvar'));

      expect(find.text('Nova faculdade'), findsNothing);
      expect(store.writes, writesAfterRetry);
      expect(
        backend
            .adminCatalog(_admin)
            .colleges
            .where((college) => college.name == 'Faculdade de Teste'),
        hasLength(1),
      );
    });

    testWidgets('erro de atualização preserva dados e oferece nova tentativa', (
      tester,
    ) async {
      final store = _ControlledStore();
      await _pumpApp(tester, store: store);
      await _signIn(tester, 'maria@unitransporte.demo', 'estudante123');
      store.failReads = true;

      await _tap(tester, find.byTooltip('Atualizar dados'));

      expect(find.text('Olá, Maria'), findsOneWidget);
      expect(
        find.textContaining('Não foi possível atualizar os dados.'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextButton, 'Atualizar'), findsOneWidget);
      store.failReads = false;
      await _tap(tester, find.widgetWithText(TextButton, 'Atualizar'));
      expect(
        find.textContaining('Não foi possível atualizar os dados.'),
        findsNothing,
      );
    });
  });
  testWidgets('tela de login em português', (tester) async {
    await _pumpApp(tester);
    expect(find.byIcon(Icons.login), findsOneWidget);
    expect(find.text('Criar conta de estudante'), findsOneWidget);
  });

  testWidgets('estudante aprovado entra no início com navegação própria', (
    tester,
  ) async {
    await _pumpApp(tester);
    await _signIn(tester, 'maria@unitransporte.demo', 'estudante123');
    expect(find.text('Olá, Maria'), findsOneWidget);
    expect(find.text('Viagens'), findsWidgets);
    expect(find.text('Aprovações'), findsNothing);
  });

  testWidgets('estudante pendente acompanha a análise do cadastro', (
    tester,
  ) async {
    await _pumpApp(tester);
    await _signIn(tester, 'lucas@unitransporte.demo', 'estudante123');
    expect(find.text('Acompanhe a análise do seu cadastro'), findsOneWidget);
  });

  testWidgets('administrador vê a área de aprovações', (tester) async {
    await _pumpApp(tester);
    await _signIn(tester, 'admin@unitransporte.demo', 'admin123');
    expect(find.text('Aprovações'), findsOneWidget);
    expect(find.text('Gestão'), findsOneWidget);
  });

  group('Estudante: confirmação por trecho', () {
    testWidgets('cancela a ida, mantém a volta e reconfirma', (tester) async {
      final backend = await _pumpApp(tester);
      await _signIn(tester, 'maria@unitransporte.demo', 'estudante123');
      await _goTo(tester, 'Viagens');

      await _tap(tester, find.text('Cancelar ida').first);
      expect(find.text('Cancelar ida?'), findsOneWidget);
      await _tap(tester, find.text('Cancelar confirmação'));

      expect(
        find.text('Ida cancelada. Você pode reconfirmar dentro do prazo.'),
        findsOneWidget,
      );
      expect(_confirmed(backend, _auroraIda), isFalse);
      expect(_confirmed(backend, _auroraVolta), isTrue);
      final voltaConfirmada = _inTrip(
        _auroraVolta,
        find.textContaining('Você confirmou esta volta.', findRichText: true),
      );
      await tester.scrollUntilVisible(voltaConfirmada, 300);
      await tester.pumpAndSettle();
      expect(voltaConfirmada, findsOneWidget);

      final confirmarIda = _inTrip(_auroraIda, find.text('Confirmar ida'));
      await tester.scrollUntilVisible(confirmarIda, -300);
      await tester.pumpAndSettle();
      await _tap(tester, confirmarIda);
      expect(find.text('Ida confirmada.'), findsOneWidget);
      expect(_confirmed(backend, _auroraIda), isTrue);
    });

    testWidgets('desistir no diálogo não altera a confirmação', (tester) async {
      final backend = await _pumpApp(tester);
      await _signIn(tester, 'maria@unitransporte.demo', 'estudante123');
      await _goTo(tester, 'Viagens');

      final cancelarVolta = _inTrip(_auroraVolta, find.text('Cancelar volta'));
      await tester.scrollUntilVisible(cancelarVolta, 300);
      await tester.pumpAndSettle();
      await _tap(tester, cancelarVolta);
      await _tap(tester, find.text('Voltar'));
      expect(_confirmed(backend, _auroraVolta), isTrue);
    });

    testWidgets('depois do limite a tela e o backend bloqueiam', (
      tester,
    ) async {
      // Prazo da ida (cerca de +1h15) vencido, ônibus ainda não partiu.
      final backend = await _pumpApp(
        tester,
        later: const Duration(minutes: 90),
      );
      await _signIn(tester, 'maria@unitransporte.demo', 'estudante123');
      await _goTo(tester, 'Viagens');

      expect(
        find.text(
          'Prazo encerrado. Alterações só podem ser feitas pela administração.',
        ),
        findsWidgets,
      );
      expect(
        () => backend.cancelConfirmation(studentId: _maria, tripId: _auroraIda),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('Motorista: chamada da volta', () {
    Future<void> openVoltaRollCall(WidgetTester tester) async {
      await _signIn(tester, 'motorista@unitransporte.demo', 'motorista123');
      await _goTo(tester, 'Viagens');
      await _tap(tester, find.text('Conferir volta').first);
      await _tap(tester, find.text('Abrir chamada'));
      await _tap(tester, find.text('Abrir chamada'));
      expect(find.text('Chamada aberta.'), findsOneWidget);
    }

    testWidgets('marca presença, encerra e conclui a viagem', (tester) async {
      final backend = await _pumpApp(tester);
      await openVoltaRollCall(tester);

      expect(find.text('Maria Souza'), findsOneWidget);
      expect(find.text('Confirmado · ainda sem conferência'), findsOneWidget);
      await _tap(tester, find.text('Presente'));
      expect(find.text('Confirmado · conferido'), findsOneWidget);

      await _tap(tester, find.text('Encerrar chamada'));
      await _tap(tester, find.text('Encerrar'));
      expect(find.text('Chamada encerrada.'), findsOneWidget);
      expect(find.text('Encerrar chamada'), findsNothing);

      final trip = backend
          .adminCatalog(_admin)
          .trips
          .singleWhere((t) => t.id == _auroraVolta);
      expect(trip.status, TripStatus.completed);
      expect(
        backend
            .studentTripStatus(
              requesterId: _maria,
              tripId: _auroraVolta,
              studentId: _maria,
            )
            .attendance
            ?.status,
        AttendanceStatus.present,
      );
    });

    testWidgets('não encerra com passageiro pendente', (tester) async {
      final backend = await _pumpApp(tester);
      await openVoltaRollCall(tester);

      await _tap(tester, find.text('Encerrar chamada'));
      await _tap(tester, find.text('Encerrar'));
      expect(
        find.textContaining('sem conferência antes de encerrar'),
        findsOneWidget,
      );
      expect(find.textContaining('Maria Souza.'), findsOneWidget);
      expect(
        backend
            .tripInfo(requesterId: _admin, tripId: _auroraVolta)
            .rollCall
            ?.status,
        RollCallStatus.open,
      );
    });
  });

  group('Administrador: revisão de cadastro', () {
    testWidgets('aprova o pendente e registra auditoria', (tester) async {
      final backend = await _pumpApp(tester);
      await _signIn(tester, 'admin@unitransporte.demo', 'admin123');
      await _goTo(tester, 'Aprovações');

      await _tap(tester, find.text('Lucas Ferreira'));
      expect(find.text('Revisão de cadastro'), findsOneWidget);
      await _tap(tester, find.widgetWithText(FilledButton, 'Aprovar'));
      expect(find.text('Aprovar cadastro?'), findsOneWidget);
      await _tap(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Aprovar'),
        ),
      );

      expect(find.text('Cadastro aprovado.'), findsOneWidget);
      final lucas = _account(backend, 'user-lucas');
      expect(lucas.status, AccountStatus.approved);
      expect(lucas.reviewedBy, _admin);
      expect(
        backend.auditEntries(_admin).any((entry) => entry.entityId == lucas.id),
        isTrue,
      );
    });

    testWidgets('rejeição exige motivo e o titular o vê', (tester) async {
      final backend = await _pumpApp(tester);
      await _signIn(tester, 'admin@unitransporte.demo', 'admin123');
      await _goTo(tester, 'Aprovações');

      await _tap(tester, find.text('Lucas Ferreira'));
      await _tap(tester, find.text('Rejeitar'));
      final reasonField = find.widgetWithText(TextField, 'Motivo da rejeição');
      final submit = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Rejeitar'),
      );

      await tester.enterText(reasonField, 'ruim');
      await _tap(tester, submit);
      expect(
        find.text('Descreva o motivo com pelo menos 5 caracteres.'),
        findsOneWidget,
      );
      expect(_account(backend, 'user-lucas').status, AccountStatus.pending);

      const reason = 'Comprovante de residência desatualizado.';
      await tester.enterText(reasonField, reason);
      await _tap(tester, submit);
      expect(find.text('Cadastro rejeitado com motivo.'), findsOneWidget);
      final lucas = _account(backend, 'user-lucas');
      expect(lucas.status, AccountStatus.rejected);
      expect(lucas.rejectionReason, reason);
    });

    testWidgets('estudante rejeitado vê o motivo', (tester) async {
      await _pumpApp(tester);
      await _signIn(tester, 'bia@unitransporte.demo', 'estudante123');
      expect(
        find.text(
          'Motivo: Comprovante de matrícula ilegível. Reenvie o documento.',
        ),
        findsOneWidget,
      );
    });
  });

  group('Motorista: primeiro acesso', () {
    testWidgets('troca a senha definida pela administração antes de usar', (
      tester,
    ) async {
      final backend = await _pumpApp(tester);
      backend.createDriver(
        adminId: _admin,
        name: 'Paulo Teste',
        phone: '(75) 98888-2222',
        license: 'CNH-123',
        email: 'paulo@exemplo.com',
        password: 'inicial1',
      );
      await _signIn(tester, 'paulo@exemplo.com', 'inicial1');
      expect(find.text('Definir minha senha'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      await _tap(tester, find.text('Definir minha senha'));
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Senha recebida da administração'),
        'inicial1',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nova senha'),
        'minhaSenha9',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Repita a nova senha'),
        'minhaSenha9',
      );
      await _tap(tester, find.text('Salvar'));

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Minhas viagens'), findsOneWidget);
    });
  });

  group('LGPD: termo e exclusão', () {
    testWidgets('cadastro só é enviado com o termo aceito', (tester) async {
      await _pumpApp(tester);
      await _tap(tester, find.text('Criar conta de estudante'));
      final submit = find.widgetWithText(FilledButton, 'Enviar cadastro');
      await tester.ensureVisible(submit);
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      await _tap(tester, find.byType(Checkbox));
      expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
    });

    testWidgets('estudante exclui a própria conta, com a senha', (
      tester,
    ) async {
      final backend = await _pumpApp(tester);
      await _signIn(tester, 'maria@unitransporte.demo', 'estudante123');
      await _goTo(tester, 'Perfil');
      // O botão fica no fim do Perfil, fora da área visível da lista.
      await tester.ensureVisible(
        find.text('Excluir minha conta e meus dados', skipOffstage: false),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Excluir minha conta e meus dados'));
      await tester.enterText(
        find.widgetWithText(TextField, 'Sua senha, para confirmar'),
        'estudante123',
      );
      await _tap(tester, find.text('Excluir conta'));

      // Sessão encerrada, dados anônimos e acesso removido.
      expect(find.byIcon(Icons.login), findsOneWidget);
      final maria = _account(backend, _maria);
      expect(maria.name, 'Titular excluído');
      expect(maria.anonymizedAtUtc, isNotNull);
      expect(
        () => backend.authenticate('maria@unitransporte.demo', 'estudante123'),
        throwsA(isA<AppException>()),
      );
    });

    testWidgets('senha errada não exclui a conta', (tester) async {
      final backend = await _pumpApp(tester);
      await _signIn(tester, 'maria@unitransporte.demo', 'estudante123');
      await _goTo(tester, 'Perfil');
      await tester.ensureVisible(
        find.text('Excluir minha conta e meus dados', skipOffstage: false),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Excluir minha conta e meus dados'));
      await tester.enterText(
        find.widgetWithText(TextField, 'Sua senha, para confirmar'),
        'errada',
      );
      await _tap(tester, find.text('Excluir conta'));
      expect(_account(backend, _maria).anonymizedAtUtc, isNull);
    });
  });

  group('Acessibilidade (diretrizes do Flutter)', () {
    Future<void> checkGuidelines(WidgetTester tester) async {
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    }

    testWidgets('tela de entrada', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpApp(tester);
      await checkGuidelines(tester);
      handle.dispose();
    });

    testWidgets('início do estudante', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpApp(tester);
      await _signIn(tester, 'maria@unitransporte.demo', 'estudante123');
      await checkGuidelines(tester);
      handle.dispose();
    });

    testWidgets('chamada do motorista', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpApp(tester);
      await _signIn(tester, 'motorista@unitransporte.demo', 'motorista123');
      await _goTo(tester, 'Viagens');
      await _tap(tester, find.text('Conferir volta').first);
      await _tap(tester, find.text('Abrir chamada'));
      await _tap(tester, find.text('Abrir chamada'));
      await checkGuidelines(tester);
      // A barra de progresso tem rótulo para o leitor de tela.
      final labels = tester
          .widgetList<Semantics>(find.byType(Semantics))
          .map((widget) => widget.properties.label)
          .whereType<String>();
      expect(
        labels.any((label) => label.startsWith('Chamada: ')),
        isTrue,
        reason: 'barra de progresso sem rótulo',
      );
      handle.dispose();
    });

    testWidgets('painel da administração', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpApp(tester);
      await _signIn(tester, 'admin@unitransporte.demo', 'admin123');
      await checkGuidelines(tester);
      handle.dispose();
    });

    testWidgets('viagens e histórico do estudante', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpApp(tester);
      await _signIn(tester, 'maria@unitransporte.demo', 'estudante123');
      await _goTo(tester, 'Viagens');
      await checkGuidelines(tester);
      await _tap(tester, find.text('Histórico'));
      await checkGuidelines(tester);
      handle.dispose();
    });

    testWidgets('detalhe de viagem do estudante', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpApp(tester);
      await _signIn(tester, 'maria@unitransporte.demo', 'estudante123');
      await _goTo(tester, 'Viagens');
      await _tap(
        tester,
        find.byWidgetPredicate(
          (widget) => widget is StudentTripCard && widget.trip.id == _auroraIda,
        ),
      );
      expect(find.textContaining('Pontos e horários'), findsOneWidget);
      await checkGuidelines(tester);
      handle.dispose();
    });

    testWidgets('aprovações e gestão da administração', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpApp(tester);
      await _signIn(tester, 'admin@unitransporte.demo', 'admin123');
      await _goTo(tester, 'Aprovações');
      await checkGuidelines(tester);
      await _goTo(tester, 'Gestão');
      await checkGuidelines(tester);
      handle.dispose();
    });

    testWidgets('texto ampliado (200%) sem estourar o layout', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pumpApp(tester);
      expect(tester.takeException(), isNull);
      await _signIn(tester, 'maria@unitransporte.demo', 'estudante123');
      expect(tester.takeException(), isNull);
      await _goTo(tester, 'Perfil');
      expect(tester.takeException(), isNull);
      await _goTo(tester, 'Viagens');
      expect(tester.takeException(), isNull);
      await _tap(tester, find.text('Histórico'));
      expect(tester.takeException(), isNull);
      await _tap(tester, find.text('Próximas'));
      expect(tester.takeException(), isNull);
      await _tap(
        tester,
        _inTrip(_auroraIda, find.text('Ipirá → Faculdade Aurora')),
      );
      expect(tester.takeException(), isNull);
      // Com texto ampliado, a seção de pontos fica abaixo da área visível:
      // rola até ela, conferindo que nada estoura no caminho.
      await tester.scrollUntilVisible(
        find.textContaining('Pontos e horários'),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.textContaining('Pontos e horários'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
