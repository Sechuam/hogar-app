import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hogar_app/core/ui/dates.dart';
import 'package:hogar_app/features/balances/presentation/settlements_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_adapter.dart';
import '../../support/fake_api.dart';

void main() {
  const h = 'h1';
  const path = '/api/households/$h/settlements';
  late FakeApi api;
  late String myRole;
  late List<Map<String, Object?>> settlements;

  Map<String, Object?> settlement(String id, String from, String to, {String by = 'luis', String? note}) => {
    'id': id,
    'fromUserId': from,
    'toUserId': to,
    'amount': 12.5,
    'currency': 'EUR',
    'date': '2026-11-03',
    'note': note,
    'createdBy': by,
  };

  Future<void> pumpScreen(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: api.overrides,
        retry: (retryCount, error) => null,
        child: const MaterialApp(home: SettlementsScreen(householdId: h)),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder person(String key, String name) => find.descendant(of: find.byKey(Key(key)), matching: find.text(name));

  setUp(() {
    myRole = 'MEMBER';
    settlements = [settlement('s1', 'luis', 'ana', note: 'Bizum'), settlement('s2', 'luis', 'eva')];
    api = FakeApi()
      ..on(
        'GET /api/households/$h/members',
        (_) => FakeResponse(200, [
          {'userId': 'ana', 'displayName': 'Ana', 'email': 'a@h.test', 'role': myRole},
          {'userId': 'luis', 'displayName': 'Luis', 'email': 'l@h.test', 'role': 'OWNER'},
        ]),
      )
      ..on(
        'GET /api/households/$h/balances',
        (_) => const FakeResponse(200, {
          'currency': 'EUR',
          'settled': false,
          'members': [
            {'userId': 'ana', 'active': true, 'balance': '10.00'},
            {'userId': 'luis', 'active': true, 'balance': '-5.00'},
            {'userId': 'eva', 'active': false, 'balance': '-5.00'},
          ],
        }),
      )
      ..on(
        'GET $path',
        (r) => FakeResponse(200, {
          'content': r.queryParameters['page'] == 0 ? settlements : [settlement('s9', 'eva', 'ana')],
          'page': r.queryParameters['page'],
          'totalPages': 1,
        }),
      );
  });

  testWidgets('lista los pagos y solo deja anular los propios', (tester) async {
    await pumpScreen(tester);

    expect(find.text('Luis → Ana'), findsOneWidget);
    expect(find.text('Luis → Ex-miembro'), findsOneWidget);
    expect(find.text('03/11/2026 · Bizum'), findsOneWidget);
    expect(find.byKey(const Key('undo-s1')), findsOneWidget);
    expect(find.byKey(const Key('undo-s2')), findsNothing);
  });

  testWidgets('un propietario anula cualquiera, tras confirmar, y la lista se recarga', (tester) async {
    myRole = 'OWNER';
    api.on('DELETE $path/s2', (_) {
      settlements = [settlements.first];
      return const FakeResponse(204);
    });
    await pumpScreen(tester);

    await tester.tap(find.byKey(const Key('undo-s2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(api.sent('DELETE $path/s2'), isEmpty);

    await tester.tap(find.byKey(const Key('undo-s2')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Anular pago'));
    await tester.pumpAndSettle();
    expect(api.sent('DELETE $path/s2'), hasLength(1));
    expect(find.text('Luis → Ex-miembro'), findsNothing);
  });

  testWidgets('apunta un pago parcial, también con quien ya no está', (tester) async {
    api.on('POST $path', (_) => const FakeResponse(201, {}));
    await pumpScreen(tester);
    await tester.tap(find.text('Pago'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('paymentAmount')), '7,5');
    await tapVisible(tester, person('paymentTo', 'Ex-miembro'));
    await tester.ensureVisible(find.byKey(const Key('paymentNote')));
    await tester.enterText(find.byKey(const Key('paymentNote')), ' En mano ');
    await tapVisible(tester, find.byKey(const Key('paymentSave')));

    expect(api.sent('POST $path').single.data, {
      'fromUserId': 'ana',
      'toUserId': 'eva',
      'amount': '7.50',
      'date': Dates.toApi(Dates.today()),
      'note': 'En mano',
    });
  });

  testWidgets('no deja pagarse a uno mismo, ni apuntar pagos ajenos si no es propietario', (tester) async {
    await pumpScreen(tester);
    await tester.tap(find.text('Pago'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('paymentAmount')), '7');

    await tapVisible(tester, person('paymentTo', 'Ana (yo)'));
    await tapVisible(tester, find.byKey(const Key('paymentSave')));
    expect(find.text('Elige a dos personas distintas'), findsOneWidget);

    await tapVisible(tester, person('paymentFrom', 'Luis'));
    await tapVisible(tester, person('paymentTo', 'Ex-miembro'));
    expect(find.textContaining('Solo un propietario'), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('paymentSave')));
    expect(api.sent('POST $path'), isEmpty);
  });

  testWidgets('carga más páginas', (tester) async {
    api.on(
      'GET $path',
      (r) => FakeResponse(200, {
        'content': r.queryParameters['page'] == 0 ? settlements : [settlement('s9', 'eva', 'ana')],
        'page': r.queryParameters['page'],
        'totalPages': 2,
      }),
    );
    await pumpScreen(tester);
    await tapVisible(tester, find.text('Cargar más'));

    expect(find.text('Ex-miembro → Ana'), findsOneWidget);
    expect(find.text('Cargar más'), findsNothing);
  });
}
