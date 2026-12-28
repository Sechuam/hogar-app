import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hogar_app/app/app.dart';
import 'package:hogar_app/core/ui/theme_mode.dart';
import 'package:hogar_app/features/auth/presentation/login_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_api.dart';

void main() {
  testWidgets('el calendario sale en español y empieza en lunes aunque el dispositivo esté en inglés', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...FakeApi(loggedIn: false).overrides, sharedPreferencesProvider.overrideWithValue(preferences)],
        child: const HogarApp(),
      ),
    );
    await tester.pumpAndSettle();

    showDatePicker(
      context: tester.element(find.byType(LoginScreen)),
      initialDate: DateTime(2026, 11, 16),
      firstDate: DateTime(2026),
      lastDate: DateTime(2027),
    );
    await tester.pumpAndSettle();

    expect(find.text('noviembre de 2026'), findsOneWidget);
    expect(find.text('Cancelar'), findsOneWidget);
    // El 16 de noviembre de 2026 es lunes: primera columna, a la izquierda del domingo 22.
    expect(tester.getCenter(find.text('16')).dx, lessThan(tester.getCenter(find.text('22')).dx));
  });
}
