import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import 'google_button_stub.dart' if (dart.library.js_interop) 'google_button_web.dart' as google_button;

/// Resultado de "Iniciar sesión con Apple".
class AppleCredential {
  const AppleCredential({
    required this.idToken,
    required this.rawNonce,
    required this.authorizationCode,
    required this.clientId,
    this.displayName,
  });

  final String idToken;

  /// Valor original del nonce; a Apple solo se le envía su SHA-256.
  final String rawNonce;

  /// De un solo uso y caduca en minutos: la API lo canjea para retirar el permiso al borrar la cuenta.
  final String authorizationCode;
  final String clientId;

  /// Apple solo lo da la primera vez que el usuario autoriza la app.
  final String? displayName;
}

/// Inicio de sesión con Google y Apple. Detrás de una interfaz porque depende de la plataforma: los tests
/// la sustituyen (A-014).
abstract interface class ExternalAuth {
  bool get googleAvailable;

  bool get appleAvailable;

  /// Abre el selector de cuentas de Google. `null` si el usuario cancela. Solo en móvil.
  Future<String?> googleIdToken();

  /// En web Google obliga a usar su propio botón: el ID token llega por [googleWebTokens].
  Widget? googleWebButton();

  Stream<String> get googleWebTokens;

  /// Diálogo de Apple. `null` si el usuario cancela.
  Future<AppleCredential?> apple();

  /// Olvida la cuenta de Google elegida. Nunca falla.
  Future<void> signOut();
}

/// Implementación con los SDK oficiales. Un proveedor sin configurar (`--dart-define`) no se ofrece.
class PlatformExternalAuth implements ExternalAuth {
  PlatformExternalAuth();

  /// Client ID "web" de Google: identifica a la API en Android e iOS y a la propia app en web.
  static const _googleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
  static const _googleIosClientId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');

  /// Bundle ID de iOS con "Sign in with Apple" activado.
  static const _appleClientId = String.fromEnvironment('APPLE_CLIENT_ID');

  Future<void>? _googleReady;

  static bool get _isIos => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  @override
  bool get googleAvailable => _googleWebClientId.isNotEmpty && (!_isIos || _googleIosClientId.isNotEmpty);

  /// Solo en iOS, donde es obligatorio y usa el diálogo del sistema. En los demás, quien se registró con
  /// Apple puede ponerse una contraseña desde "¿Has olvidado tu contraseña?".
  @override
  bool get appleAvailable => _isIos && _appleClientId.isNotEmpty;

  Future<void> _initGoogle() => _googleReady ??= GoogleSignIn.instance.initialize(
    clientId: kIsWeb
        ? _googleWebClientId
        : _isIos
        ? _googleIosClientId
        : null,
    serverClientId: kIsWeb ? null : _googleWebClientId,
  );

  @override
  Future<String?> googleIdToken() async {
    await _initGoogle();
    try {
      final account = await GoogleSignIn.instance.authenticate();
      return account.authentication.idToken;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        return null;
      }
      rethrow;
    }
  }

  @override
  Widget? googleWebButton() => !kIsWeb || !googleAvailable
      ? null
      : FutureBuilder(
          future: _initGoogle(),
          builder: (context, snapshot) => snapshot.connectionState == ConnectionState.done && !snapshot.hasError
              ? google_button.render()
              : const SizedBox(height: 44),
        );

  @override
  Stream<String> get googleWebTokens => !kIsWeb || !googleAvailable
      ? const Stream.empty()
      : GoogleSignIn.instance.authenticationEvents
            .where((event) => event is GoogleSignInAuthenticationEventSignIn)
            .map((event) => (event as GoogleSignInAuthenticationEventSignIn).user.authentication.idToken)
            .where((token) => token != null)
            .cast<String>();

  @override
  Future<AppleCredential?> apple() async {
    final rawNonce = randomNonce();
    try {
      final result = await SignInWithApple.getAppleIDCredential(
        scopes: [AppleIDAuthorizationScopes.email, AppleIDAuthorizationScopes.fullName],
        nonce: sha256.convert(utf8.encode(rawNonce)).toString(),
      );
      final name = [result.givenName, result.familyName].nonNulls.join(' ').trim();
      return AppleCredential(
        idToken: result.identityToken!,
        rawNonce: rawNonce,
        authorizationCode: result.authorizationCode,
        clientId: _appleClientId,
        displayName: name.isEmpty ? null : name,
      );
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) {
        return null;
      }
      rethrow;
    }
  }

  @override
  Future<void> signOut() async {
    // Sin haber entrado con Google en este arranque no hay nada que olvidar.
    if (_googleReady == null) {
      return;
    }
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // La sesión de la app ya está cerrada; esto solo afecta al selector de cuentas.
    }
  }

  /// 256 bits aleatorios en Base64URL.
  static String randomNonce() {
    final random = Random.secure();
    return base64UrlEncode(List.generate(32, (_) => random.nextInt(256))).replaceAll('=', '');
  }
}

final externalAuthProvider = Provider<ExternalAuth>((ref) => PlatformExternalAuth());
