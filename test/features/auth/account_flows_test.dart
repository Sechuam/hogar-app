import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hogar_app/app/router.dart';
import 'package:hogar_app/core/ui/theme_mode.dart';
import 'package:hogar_app/features/auth/data/external_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_adapter.dart';
import '../../support/fake_api.dart';

/// Acceso y cuenta con el router real: enlaces de los emails, Google, Apple, borrado y cambio de usuario.
void main() {
  late FakeApi api;
  late GoRouter router;

  Map<String, Object?> authResponse(Map<String, Object?> user) => {
    'accessToken': 'access',
    'refreshToken': 'refresh-nuevo',
    'tokenType': 'Bearer',
    'expiresIn': 900,
    'user': user,
  };

  Map<String, Object?> household(String id, String name) => {
    'id': id,
    'name': name,
    'splitPolicy': 'EQUAL',
    'plan': 'FREE',
    'currency': 'EUR',
    'myRole': 'OWNER',
    'memberCount': 1,
  };

  Future<void> pumpApp(WidgetTester tester, [String location = '/']) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...api.overrides, sharedPreferencesProvider.overrideWithValue(preferences)],
        retry: (retryCount, error) => null,
        child: Consumer(
          builder: (context, ref, _) {
            router = ref.watch(routerProvider);
            return MaterialApp.router(routerConfig: router);
          },
        ),
      ),
    );
    router.go(location);
    await tester.pumpAndSettle();
  }

  void start({bool loggedIn = true}) {
    api = FakeApi(loggedIn: loggedIn)..on('GET /api/households', (_) => FakeResponse(200, [household('h1', 'Piso')]));
  }

  String location() => router.state.uri.toString();

  Future<void> tapSubmit(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();
  }

  group('recuperar la contraseña', () {
    testWidgets('pide el enlace con el email ya escrito, sin decir si la cuenta existe', (tester) async {
      start(loggedIn: false);
      api.on('POST /api/auth/password/forgot', (_) => const FakeResponse(202));
      await pumpApp(tester);

      await tester.enterText(find.byKey(const Key('email')), 'ana@hogar.test');
      await tester.tap(find.byKey(const Key('forgot')));
      await tester.pumpAndSettle();
      await tapSubmit(tester);

      expect(api.sent('POST /api/auth/password/forgot').single.data, {'email': 'ana@hogar.test'});
      expect(find.textContaining('Si hay una cuenta con ana@hogar.test'), findsOneWidget);
    });

    testWidgets('el enlace del email cambia la contraseña y lleva a iniciar sesión', (tester) async {
      start(loggedIn: false);
      api.on('POST /api/auth/password/reset', (_) => const FakeResponse(204));
      await pumpApp(tester, '/reset-password?token=abc');

      await tester.enterText(find.byKey(const Key('password')), 'corta');
      await tapSubmit(tester);
      expect(api.sent('POST /api/auth/password/reset'), isEmpty);

      await tester.enterText(find.byKey(const Key('password')), 'contraseña-nueva');
      await tapSubmit(tester);
      expect(api.sent('POST /api/auth/password/reset').single.data, {
        'token': 'abc',
        'newPassword': 'contraseña-nueva',
      });
      expect(location(), '/login');
      expect(find.text('Contraseña cambiada. Ya puedes iniciar sesión.'), findsOneWidget);
    });

    testWidgets('con sesión abierta la cierra: la API ya la ha revocado', (tester) async {
      start();
      api
        ..on('POST /api/auth/password/reset', (_) => const FakeResponse(204))
        ..on('POST /api/auth/logout', (_) => const FakeResponse(204));
      await pumpApp(tester, '/reset-password?token=abc');

      await tester.enterText(find.byKey(const Key('password')), 'contraseña-nueva');
      await tapSubmit(tester);

      expect(location(), '/login');
      expect(api.storedToken, isNull);
    });

    testWidgets('un enlace caducado o incompleto ofrece pedir otro', (tester) async {
      start(loggedIn: false);
      api.on('POST /api/auth/password/reset', (_) => FakeResponse(400, problem('invalid-email-token', 400)));
      await pumpApp(tester, '/reset-password?token=viejo');
      await tester.enterText(find.byKey(const Key('password')), 'contraseña-nueva');
      await tapSubmit(tester);
      expect(find.text('Este enlace ya no vale'), findsOneWidget);

      await tester.tap(find.text('Pedir otro enlace'));
      await tester.pumpAndSettle();
      expect(location(), '/forgot-password');

      router.go('/reset-password');
      await tester.pumpAndSettle();
      expect(find.text('Este enlace ya no vale'), findsOneWidget);
    });
  });

  group('verificar el email', () {
    testWidgets('el aviso desaparece al abrir el enlace', (tester) async {
      start();
      api
        ..me = {...api.me, 'emailVerified': false}
        ..on('POST /api/users/me/email-verification', (_) => const FakeResponse(202))
        ..on('POST /api/auth/email/verify', (r) {
          api.me = {...api.me, 'emailVerified': true};
          return const FakeResponse(204);
        });
      await pumpApp(tester);
      expect(find.byKey(const Key('verifyEmail')), findsOneWidget);
      await tester.tap(find.text('Reenviar enlace'));
      await tester.pumpAndSettle();
      expect(api.sent('POST /api/users/me/email-verification'), hasLength(1));

      router.go('/verify-email?token=abc');
      await tester.pumpAndSettle();
      expect(api.sent('POST /api/auth/email/verify').single.data, {'token': 'abc'});
      expect(find.text('Email confirmado'), findsOneWidget);

      await tester.tap(find.text('Ir a la app'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('verifyEmail')), findsNothing);
    });

    testWidgets('sin sesión también funciona, y un enlace usado lo explica', (tester) async {
      start(loggedIn: false);
      api.on('POST /api/auth/email/verify', (_) => FakeResponse(400, problem('invalid-email-token', 400)));
      await pumpApp(tester, '/verify-email?token=usado');

      expect(find.text('No se pudo confirmar'), findsOneWidget);
      expect(find.text('Reintentar'), findsNothing);
    });
  });

  group('Google y Apple', () {
    testWidgets('sin configurar no se ofrecen', (tester) async {
      start(loggedIn: false);
      await pumpApp(tester);

      expect(find.byKey(const Key('google')), findsNothing);
      expect(find.byKey(const Key('apple')), findsNothing);
    });

    testWidgets('Google envía el ID token y entra; cancelar no hace nada', (tester) async {
      start(loggedIn: false);
      api.externalAuth.googleAvailable = true;
      api.on('POST /api/auth/google', (_) => FakeResponse(200, authResponse(api.me)));
      await pumpApp(tester);

      await tester.ensureVisible(find.byKey(const Key('google')));
      await tester.tap(find.byKey(const Key('google')));
      await tester.pumpAndSettle();
      expect(api.sent('POST /api/auth/google'), isEmpty);
      expect(find.byKey(const Key('error')), findsNothing);

      api.externalAuth.googleToken = 'id-token';
      await tester.tap(find.byKey(const Key('google')));
      await tester.pumpAndSettle();
      expect(api.sent('POST /api/auth/google').single.data, {'idToken': 'id-token'});
      expect(location(), '/');
    });

    testWidgets('en web el token llega del botón de Google', (tester) async {
      start(loggedIn: false);
      api.on('POST /api/auth/google', (_) => FakeResponse(200, authResponse(api.me)));
      await pumpApp(tester);

      api.externalAuth.webTokens.add('token-web');
      await tester.pumpAndSettle();

      expect(api.sent('POST /api/auth/google').single.data, {'idToken': 'token-web'});
      expect(location(), '/');
    });

    testWidgets('Apple envía el nonce original y el nombre', (tester) async {
      start(loggedIn: false);
      api.externalAuth
        ..appleAvailable = true
        ..appleCredential = const AppleCredential(
          idToken: 'id-apple',
          rawNonce: 'nonce',
          authorizationCode: 'code',
          clientId: 'app.hogar',
          displayName: 'Ana García',
        );
      api.on('POST /api/auth/apple', (_) => FakeResponse(200, authResponse(api.me)));
      await pumpApp(tester);

      await tester.ensureVisible(find.byKey(const Key('apple')));
      await tester.tap(find.byKey(const Key('apple')));
      await tester.pumpAndSettle();

      expect(api.sent('POST /api/auth/apple').single.data, {
        'idToken': 'id-apple',
        'nonce': 'nonce',
        'displayName': 'Ana García',
      });
      expect(location(), '/');
    });

    testWidgets('un fallo del SDK se muestra y deja reintentar', (tester) async {
      start(loggedIn: false);
      api.externalAuth
        ..googleAvailable = true
        ..error = StateError('sin Google Play');
      await pumpApp(tester);

      await tester.ensureVisible(find.byKey(const Key('google')));
      await tester.tap(find.byKey(const Key('google')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('error')), findsOneWidget);
    });

    test('el nonce es largo y distinto cada vez', () {
      final nonces = {for (var i = 0; i < 50; i++) PlatformExternalAuth.randomNonce()};
      expect(nonces, hasLength(50));
      expect(nonces.first.length, 43);
    });
  });

  group('borrar la cuenta', () {
    Future<void> openAndAccept(WidgetTester tester) async {
      await pumpApp(tester, '/account');
      await tester.ensureVisible(find.byKey(const Key('deleteAccount')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('deleteAccount')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('understood')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('understood')));
      await tester.pumpAndSettle();
    }

    testWidgets('pide aceptar y la contraseña; al borrar olvida la sesión', (tester) async {
      start();
      var attempts = 0;
      api.on(
        'POST /api/users/me/deletion',
        (_) => attempts++ == 0
            ? FakeResponse(422, problem('invalid-password', 422, detail: 'La contraseña no es correcta.'))
            : const FakeResponse(204),
      );
      await pumpApp(tester, '/account/delete');
      await tapSubmit(tester);
      expect(api.sent('POST /api/users/me/deletion'), isEmpty, reason: 'sin marcar la casilla no se puede');

      await openAndAccept(tester);
      await tapSubmit(tester);
      expect(find.text('Escribe tu contraseña'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('password')), 'mala');
      await tapSubmit(tester);
      expect(find.text('La contraseña no es correcta.'), findsOneWidget);
      expect(api.storedToken, isNotNull);

      await tester.enterText(find.byKey(const Key('password')), 'buena');
      await tapSubmit(tester);
      expect(api.sent('POST /api/users/me/deletion').last.data, {'password': 'buena'});
      expect(api.storedToken, isNull);
      expect(location(), '/login');
      expect(find.text('Tu cuenta se ha borrado.'), findsOneWidget);
      expect(api.externalAuth.signOuts, 1);
    });

    testWidgets('con Apple pide autorización y la envía; cancelar no borra nada', (tester) async {
      start();
      api
        ..me = {
          ...api.me,
          'hasPassword': false,
          'linkedProviders': ['APPLE'],
        }
        ..on('POST /api/users/me/deletion', (_) => const FakeResponse(204));
      api.externalAuth.appleAvailable = true;
      await openAndAccept(tester);
      expect(find.byKey(const Key('password')), findsNothing);

      await tapSubmit(tester);
      expect(api.sent('POST /api/users/me/deletion'), isEmpty);

      api.externalAuth.appleCredential = const AppleCredential(
        idToken: 'i',
        rawNonce: 'n',
        authorizationCode: 'codigo',
        clientId: 'app.hogar',
      );
      await tapSubmit(tester);
      expect(api.sent('POST /api/users/me/deletion').single.data, {
        'apple': {'authorizationCode': 'codigo', 'clientId': 'app.hogar'},
      });
    });

    testWidgets('con Apple desde otro dispositivo borra igual y explica cómo retirar el permiso', (tester) async {
      start();
      api
        ..me = {
          ...api.me,
          'hasPassword': false,
          'linkedProviders': ['APPLE'],
        }
        ..on('POST /api/users/me/deletion', (_) => const FakeResponse(204));
      await openAndAccept(tester);
      await tapSubmit(tester);

      expect(find.textContaining('ajustes de tu cuenta de Apple'), findsOneWidget);
    });
  });

  testWidgets('crear contraseña desde la cuenta envía el enlace', (tester) async {
    start();
    api
      ..me = {
        ...api.me,
        'hasPassword': false,
        'linkedProviders': ['GOOGLE'],
      }
      ..on('POST /api/auth/password/forgot', (_) => const FakeResponse(202));
    await pumpApp(tester, '/account');

    expect(find.text('Entras con Google'), findsOneWidget);
    await tester.tap(find.text('Crear contraseña'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enviar enlace'));
    await tester.pumpAndSettle();

    expect(api.sent('POST /api/auth/password/forgot').single.data, {'email': 'ana@hogar.test'});
  });

  testWidgets('cambiar mi nombre lo actualiza en la cuenta', (tester) async {
    start();
    api.on('PATCH /api/users/me', (r) => FakeResponse(200, {...api.me, ...(r.data as Map)}));
    await pumpApp(tester, '/account');

    await tester.tap(find.byKey(const Key('changeName')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('prompt')), ' Ana García ');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(api.sent('PATCH /api/users/me').single.data, {'displayName': 'Ana García'});
    expect(find.text('Ana García'), findsOneWidget);
  });

  testWidgets('quien entra después no ve ni un instante los hogares del anterior', (tester) async {
    start();
    api.on('POST /api/auth/logout', (_) => const FakeResponse(204));
    await pumpApp(tester);
    expect(find.text('Piso'), findsOneWidget);

    router.go('/account');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(location(), '/login');

    final luis = {...api.me, 'id': 'luis', 'displayName': 'Luis', 'email': 'luis@hogar.test'};
    api
      ..on('POST /api/auth/login', (_) => FakeResponse(200, authResponse(luis)))
      // Sin respuesta para sus hogares: si quedase algo en memoria, se vería lo de Ana.
      ..on('GET /api/households', (_) => FakeResponse(503, problem('internal-error', 503)));
    router.go('/login');
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('email')), 'luis@hogar.test');
    await tester.enterText(find.byKey(const Key('password')), 'secreta-123');
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Piso'), findsNothing);
    }
    await tester.pumpAndSettle();
    expect(find.text('Reintentar'), findsOneWidget);
  });
}
