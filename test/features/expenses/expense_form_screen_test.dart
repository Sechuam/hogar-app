import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hogar_app/core/ui/dates.dart';
import 'package:hogar_app/features/expenses/presentation/expense_form_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_adapter.dart';
import '../../support/fake_api.dart';

void main() {
  const h = 'h1';
  late FakeApi api;

  /// Respuesta de la API al crear: el gasto enviado con su reparto.
  Map<String, Object?> created(Map body, {List<String> warnings = const []}) => {
    ...body,
    'id': 'e1',
    'currency': 'EUR',
    'createdBy': 'ana',
    'splitPolicyApplied': 'EQUAL',
    'shares': [
      {'userId': 'ana', 'amount': '5.00'},
      {'userId': 'luis', 'amount': '5.00'},
    ],
    'warnings': warnings,
  };

  Future<void> pumpForm(WidgetTester tester, {String path = 'new'}) async {
    final router = GoRouter(
      initialLocation: '/households/$h/expenses/$path',
      routes: [
        GoRoute(
          path: '/households/:id',
          builder: (context, state) => const Scaffold(body: Text('pantalla del hogar')),
          routes: [
            GoRoute(
              path: 'expenses/new',
              builder: (context, state) => ExpenseFormScreen(householdId: h),
            ),
            GoRoute(
              path: 'expenses/:expenseId/edit',
              builder: (context, state) =>
                  ExpenseEditScreen(householdId: h, expenseId: state.pathParameters['expenseId']!),
            ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: api.overrides,
        retry: (retryCount, error) => null,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    api = FakeApi()
      ..on(
        'GET /api/households/$h',
        (_) => const FakeResponse(200, {
          'id': h,
          'name': 'Piso',
          'splitPolicy': 'EQUAL',
          'plan': 'FREE',
          'currency': 'EUR',
          'myRole': 'OWNER',
          'memberCount': 2,
        }),
      )
      ..on(
        'GET /api/households/$h/members',
        (_) => const FakeResponse(200, [
          {'userId': 'luis', 'displayName': 'Luis', 'email': 'luis@hogar.test', 'role': 'MEMBER'},
          {'userId': 'ana', 'displayName': 'Ana', 'email': 'ana@hogar.test', 'role': 'OWNER'},
        ]),
      );
  });

  testWidgets('con el teclado abierto se puede guardar', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1
      ..viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.reset);
    api.on('POST /api/households/$h/expenses', (r) => FakeResponse(201, created(r.data as Map)));
    await pumpForm(tester);
    await tester.enterText(find.byKey(const Key('amount')), '10');
    await tester.enterText(find.byKey(const Key('description')), 'Luz');
    await tester.pumpAndSettle();

    expect(tester.getBottomLeft(find.byKey(const Key('save'))).dy, lessThanOrEqualTo(844 - 300));
    await tester.tap(find.byKey(const Key('save')));
    await tester.pumpAndSettle();
    expect(api.sent('POST /api/households/$h/expenses'), hasLength(1));
  });

  testWidgets('no envía importes no válidos ni descripciones vacías', (tester) async {
    await pumpForm(tester);

    for (final amount in ['0', '12,345', '-3', 'doce']) {
      await tester.enterText(find.byKey(const Key('amount')), amount);
      await tester.tap(find.byKey(const Key('save')));
      await tester.pumpAndSettle();
      expect(find.text('Escribe un importe mayor que 0 con 2 decimales como mucho'), findsOneWidget, reason: amount);
    }
    expect(find.text('Describe el gasto'), findsOneWidget);
    expect(api.sent('POST /api/households/$h/expenses'), isEmpty);
  });

  testWidgets('envía el importe como texto exacto, pagado por mí por defecto, y vuelve al hogar', (tester) async {
    api.on('POST /api/households/$h/expenses', (r) => FakeResponse(201, created(r.data as Map)));
    await pumpForm(tester);

    expect(find.text('Ana (yo)'), findsOneWidget, reason: 'quien paga es el usuario actual, no el primero de la lista');
    await tester.enterText(find.byKey(const Key('amount')), '42,5');
    await tester.enterText(find.byKey(const Key('description')), '  Compra semanal ');
    await tester.tap(find.byKey(const Key('save')));
    await tester.pumpAndSettle();

    expect(api.sent('POST /api/households/$h/expenses').single.data, {
      'amount': '42.50',
      'description': 'Compra semanal',
      'category': 'GROCERIES',
      'date': Dates.toApi(Dates.today()),
      'paidBy': 'ana',
    });
    expect(find.text('pantalla del hogar'), findsOneWidget);
  });

  testWidgets('avisa si la API repartió a partes iguales por falta de ingresos', (tester) async {
    api.on(
      'POST /api/households/$h/expenses',
      (r) => FakeResponse(201, created(r.data as Map, warnings: ['PROPORTIONAL_FALLBACK_NO_INCOME'])),
    );
    await pumpForm(tester);

    await tester.enterText(find.byKey(const Key('amount')), '10');
    await tester.enterText(find.byKey(const Key('description')), 'Luz');
    await tester.tap(find.byKey(const Key('save')));
    await tester.pumpAndSettle();

    expect(find.text('pantalla del hogar'), findsOneWidget);
    expect(find.textContaining('Nadie tenía ingresos ese mes'), findsOneWidget);
  });

  testWidgets('los errores de validación de la API se muestran en su campo', (tester) async {
    api.on(
      'POST /api/households/$h/expenses',
      (_) => FakeResponse(
        400,
        problem(
          'validation-error',
          400,
          errors: [
            {'field': 'date', 'message': 'no puede ser futura'},
          ],
        ),
      ),
    );
    await pumpForm(tester);

    await tester.enterText(find.byKey(const Key('amount')), '10');
    await tester.enterText(find.byKey(const Key('description')), 'Luz');
    await tester.tap(find.byKey(const Key('save')));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('no puede ser futura'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('no puede ser futura'), findsOneWidget);
    expect(find.text('pantalla del hogar'), findsNothing);
  });

  group('editar', () {
    Map<String, Object?> stored({String paidBy = 'luis'}) => created({
      'amount': 42.5,
      'description': 'Compra',
      'category': 'GROCERIES',
      'date': '2026-03-10',
      'paidBy': paidBy,
    });

    testWidgets('rellena el formulario y no toca el pagador ni avisa si solo cambia la descripción', (tester) async {
      api
        ..on('GET /api/households/$h/expenses/e1', (_) => FakeResponse(200, stored()))
        ..on('PUT /api/households/$h/expenses/e1', (_) => FakeResponse(200, stored()));
      await pumpForm(tester, path: 'e1/edit');

      expect(find.text('Editar gasto'), findsOneWidget);
      expect(find.text('42,50'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('description')), 'Compra grande');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('splitWillChange')), findsNothing);
      await tester.tap(find.byKey(const Key('save')));
      await tester.pumpAndSettle();

      expect(api.sent('PUT /api/households/$h/expenses/e1').single.data, {
        'amount': '42.50',
        'description': 'Compra grande',
        'category': 'GROCERIES',
        'date': '2026-03-10',
      });
      expect(api.sent('POST /api/households/$h/expenses'), isEmpty);
      expect(find.text('pantalla del hogar'), findsOneWidget);
    });

    testWidgets('avisa de que el reparto se recalcula al cambiar el importe o el pagador', (tester) async {
      api
        ..on('GET /api/households/$h/expenses/e1', (_) => FakeResponse(200, stored()))
        ..on('PUT /api/households/$h/expenses/e1', (_) => FakeResponse(200, stored(paidBy: 'ana')));
      await pumpForm(tester, path: 'e1/edit');

      await tester.enterText(find.byKey(const Key('amount')), '50');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('splitWillChange')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Ana (yo)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ana (yo)'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save')));
      await tester.pumpAndSettle();

      final sent = api.sent('PUT /api/households/$h/expenses/e1').single.data as Map;
      expect(sent['amount'], '50.00');
      expect(sent['paidBy'], 'ana');
    });

    testWidgets('si quien pagó ya no está en el hogar, se conserva', (tester) async {
      api
        ..on('GET /api/households/$h/expenses/e1', (_) => FakeResponse(200, stored(paidBy: 'eva')))
        ..on('PUT /api/households/$h/expenses/e1', (_) => FakeResponse(200, stored(paidBy: 'eva')));
      await pumpForm(tester, path: 'e1/edit');

      expect(find.text('Ex-miembro'), findsOneWidget);
      await tester.tap(find.byKey(const Key('save')));
      await tester.pumpAndSettle();

      expect((api.sent('PUT /api/households/$h/expenses/e1').single.data as Map).containsKey('paidBy'), isFalse);
    });

    testWidgets('un gasto que ya no existe muestra el error con opción de reintentar', (tester) async {
      await pumpForm(tester, path: 'e9/edit');

      expect(find.text('Reintentar'), findsOneWidget);
    });
  });
}
