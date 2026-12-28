import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hogar_app/features/households/presentation/household_info_tab.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_adapter.dart';
import '../../support/fake_api.dart';

void main() {
  const h = 'h1';
  const path = '/api/households/$h';
  late FakeApi api;
  late Map<String, String> roles;
  late List<Map<String, Object?>> invitations;
  var name = 'Piso';

  Map<String, Object?> invitation(String id, String code, {int days = 3, bool revoked = false, int? maxUses}) => {
    'id': id,
    'code': code,
    'expiresAt': DateTime.now().toUtc().add(Duration(days: days)).toIso8601String(),
    'uses': 1,
    'maxUses': maxUses,
    'revoked': revoked,
  };

  Future<void> pumpTab(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: api.overrides,
        retry: (retryCount, error) => null,
        child: const MaterialApp(
          home: Scaffold(body: HouseholdInfoTab(householdId: h)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String userId, String option) async {
    await tester.tap(find.byKey(Key('member-$userId')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  Future<void> accept(WidgetTester tester) async {
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
    await tester.pumpAndSettle();
  }

  setUp(() {
    name = 'Piso';
    roles = {'ana': 'OWNER', 'luis': 'MEMBER'};
    invitations = [];
    api = FakeApi()
      ..on(
        'GET $path',
        (_) => FakeResponse(200, {
          'id': h,
          'name': name,
          'splitPolicy': 'EQUAL',
          'plan': 'PREMIUM',
          'currency': 'EUR',
          'myRole': roles['ana'],
          'memberCount': roles.length,
        }),
      )
      ..on(
        'GET $path/members',
        (_) => FakeResponse(200, [
          for (final MapEntry(key: id, value: role) in roles.entries)
            {'userId': id, 'displayName': id == 'ana' ? 'Ana' : 'Luis', 'email': '$id@h.test', 'role': role},
        ]),
      )
      ..on('GET $path/invitations', (_) => FakeResponse(200, invitations))
      ..on('PATCH $path/members/luis', (r) {
        roles['luis'] = (r.data as Map)['role'] as String;
        return const FakeResponse(200, {});
      })
      ..on('PATCH $path/members/ana', (r) {
        roles['ana'] = (r.data as Map)['role'] as String;
        return const FakeResponse(200, {});
      })
      ..on('DELETE $path/members/luis', (_) {
        roles.remove('luis');
        return const FakeResponse(204);
      });
  });

  testWidgets('ceder el hogar: hacer propietario a otro y dejar de serlo', (tester) async {
    await pumpTab(tester);
    expect(find.byKey(const Key('member-ana')), findsNothing, reason: 'el último propietario no puede dejar de serlo');

    await choose(tester, 'luis', 'Hacer propietario');
    await accept(tester);
    expect(api.sent('PATCH $path/members/luis').single.data, {'role': 'OWNER'});

    await choose(tester, 'ana', 'Dejar de ser propietario');
    await accept(tester);
    expect(api.sent('PATCH $path/members/ana').single.data, {'role': 'MEMBER'});
    // Ya sin permisos, desaparecen todas las opciones de gestión.
    expect(find.byKey(const Key('member-luis')), findsNothing);
    expect(find.text('Invitar'), findsNothing);
    expect(find.byKey(const Key('renameHousehold')), findsNothing);
  });

  testWidgets('expulsar pide confirmación', (tester) async {
    await pumpTab(tester);
    await choose(tester, 'luis', 'Expulsar');
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(api.sent('DELETE $path/members/luis'), isEmpty);

    await choose(tester, 'luis', 'Expulsar');
    await accept(tester);
    expect(api.sent('DELETE $path/members/luis'), hasLength(1));
    expect(find.text('Luis'), findsNothing);
  });

  testWidgets('un miembro no ve opciones de gestión ni pide las invitaciones', (tester) async {
    roles = {'ana': 'MEMBER', 'luis': 'OWNER'};
    await pumpTab(tester);

    expect(find.byKey(const Key('member-luis')), findsNothing);
    expect(find.byKey(const Key('renameHousehold')), findsNothing);
    expect(api.sent('GET $path/invitations'), isEmpty);
  });

  testWidgets('muestra solo las invitaciones que sirven y permite anularlas', (tester) async {
    invitations = [
      invitation('i1', 'ABCDE12345'),
      invitation('i2', 'CADUCADA00', days: -1),
      invitation('i3', 'ANULADA000', revoked: true),
      invitation('i4', 'AGOTADA000', maxUses: 1),
    ];
    api.on('DELETE $path/invitations/i1', (_) {
      invitations = [];
      return const FakeResponse(204);
    });
    await pumpTab(tester);

    expect(find.text('ABCDE12345'), findsOneWidget);
    for (final code in ['CADUCADA00', 'ANULADA000', 'AGOTADA000']) {
      expect(find.text(code), findsNothing);
    }
    await tester.ensureVisible(find.byKey(const Key('revoke-i1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('revoke-i1')));
    await tester.pumpAndSettle();
    await accept(tester);

    expect(api.sent('DELETE $path/invitations/i1'), hasLength(1));
    expect(find.text('Invitaciones activas'), findsNothing);
  });

  testWidgets('cambiar el nombre del hogar', (tester) async {
    api.on('PATCH $path', (r) {
      name = (r.data as Map)['name'] as String;
      return FakeResponse(200, {
        'id': h,
        'name': name,
        'splitPolicy': 'EQUAL',
        'plan': 'PREMIUM',
        'currency': 'EUR',
        'myRole': 'OWNER',
        'memberCount': 2,
      });
    });
    await pumpTab(tester);
    await tester.tap(find.byKey(const Key('renameHousehold')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(const Key('prompt'))).controller!.text, 'Piso');
    await tester.enterText(find.byKey(const Key('prompt')), 'Casa nueva');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(api.sent('PATCH $path').single.data, {'name': 'Casa nueva'});
    expect(find.text('Casa nueva'), findsOneWidget);
  });
}
