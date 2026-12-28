import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/providers.dart';
import 'external_auth.dart';

class User {
  const User({
    required this.id,
    required this.email,
    required this.displayName,
    this.emailVerified = true,
    this.hasPassword = true,
    this.linkedProviders = const [],
  });

  factory User.fromJson(Json json) => User(
    id: json['id'] as String,
    email: json['email'] as String,
    displayName: json['displayName'] as String,
    emailVerified: json['emailVerified'] as bool? ?? true,
    hasPassword: json['hasPassword'] as bool? ?? true,
    linkedProviders: (json['linkedProviders'] as List? ?? const []).cast<String>(),
  );

  final String id;
  final String email;
  final String displayName;
  final bool emailVerified;

  /// `false` si solo entra con Google o Apple.
  final bool hasPassword;

  /// `GOOGLE`, `APPLE`.
  final List<String> linkedProviders;

  bool get usesApple => linkedProviders.contains('APPLE');
}

/// Registro, login, logout y gestión de la cuenta. Guarda los tokens en [ApiClient].
class AuthRepository {
  AuthRepository(this._api);

  final ApiClient _api;

  Future<User> login(String email, String password) =>
      _authenticate('/api/auth/login', {'email': email.trim(), 'password': password});

  Future<User> register(String email, String password, String displayName) => _authenticate('/api/auth/register', {
    'email': email.trim(),
    'password': password,
    'displayName': displayName.trim(),
  });

  Future<User> google(String idToken) => _authenticate('/api/auth/google', {'idToken': idToken});

  Future<User> apple(AppleCredential credential) => _authenticate('/api/auth/apple', {
    'idToken': credential.idToken,
    'nonce': credential.rawNonce,
    'displayName': credential.displayName,
  });

  /// Pide el email para restablecer la contraseña. La API responde igual exista o no la cuenta.
  Future<void> requestPasswordReset(String email) =>
      _api.post('/api/auth/password/forgot', body: {'email': email.trim()}, authenticated: false);

  /// Canjea el enlace del email. La API cierra todas las sesiones del usuario.
  Future<void> resetPassword(String token, String newPassword) =>
      _api.post('/api/auth/password/reset', body: {'token': token, 'newPassword': newPassword}, authenticated: false);

  Future<void> verifyEmail(String token) =>
      _api.post('/api/auth/email/verify', body: {'token': token}, authenticated: false);

  Future<void> resendVerification() => _api.post('/api/users/me/email-verification');

  /// Borra la cuenta sin vuelta atrás y olvida la sesión. [apple], recién obtenida, permite a la API
  /// retirar también el permiso de la app en la cuenta de Apple.
  Future<void> deleteAccount({String? password, AppleCredential? apple}) async {
    await _api.post(
      '/api/users/me/deletion',
      body: {
        'password': ?password,
        if (apple != null) 'apple': {'authorizationCode': apple.authorizationCode, 'clientId': apple.clientId},
      },
    );
    await _api.clearTokens();
  }

  /// Recupera la sesión guardada al arrancar. `null` si no hay o ya no vale.
  Future<User?> restore() async {
    if (!await _api.hasStoredSession() || !await _api.refreshSession()) {
      return null;
    }
    return me();
  }

  Future<User> me() async => User.fromJson(await _api.get('/api/users/me') as Json);

  Future<User> changeName(String displayName) async =>
      User.fromJson(await _api.patch('/api/users/me', body: {'displayName': displayName}) as Json);

  /// Revoca el refresh token en el servidor (si se puede) y borra los tokens locales.
  Future<void> logout() async {
    final refreshToken = await _api.storedRefreshToken();
    try {
      if (refreshToken != null) {
        await _api.post('/api/auth/logout', body: {'refreshToken': refreshToken}, authenticated: false);
      }
    } finally {
      await _api.clearTokens();
    }
  }

  Future<User> _authenticate(String path, Json body) async {
    final json = await _api.post(path, body: body, authenticated: false) as Json;
    await _api.storeTokens(AuthTokens.fromJson(json));
    return User.fromJson(json['user'] as Json);
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) => AuthRepository(ref.watch(apiClientProvider)));
