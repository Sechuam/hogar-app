import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show KeepAliveLink;

import '../../core/providers.dart';
import 'data/auth_repository.dart';
import 'data/external_auth.dart';

/// Usuario con sesión iniciada (`null` = sin sesión). Al arrancar intenta recuperar la sesión guardada.
class SessionController extends AsyncNotifier<User?> {
  AuthRepository get _auth => ref.read(authRepositoryProvider);

  @override
  FutureOr<User?> build() {
    ref.watch(apiClientProvider).onSessionExpired = () => _set(null);
    return ref.watch(authRepositoryProvider).restore();
  }

  Future<void> login(String email, String password) async => _set(await _auth.login(email, password));

  Future<void> register(String email, String password, String displayName) async =>
      _set(await _auth.register(email, password, displayName));

  Future<void> loginWithGoogle(String idToken) async => _set(await _auth.google(idToken));

  Future<void> loginWithApple(AppleCredential credential) async => _set(await _auth.apple(credential));

  Future<void> logout() async {
    try {
      await _auth.logout();
    } finally {
      _forget();
    }
  }

  Future<void> deleteAccount({String? password, AppleCredential? apple}) async {
    await _auth.deleteAccount(password: password, apple: apple);
    _forget();
  }

  Future<void> changeName(String displayName) async {
    _set(await _auth.changeName(displayName));
    // Las listas de miembros en memoria llevan el nombre anterior.
    ref.read(sessionCacheProvider).clear();
  }

  /// Vuelve a leer el perfil (p. ej. tras verificar el email).
  Future<void> reload() async => _set(await _auth.me());

  /// Tras un fallo de red al arrancar.
  void retry() => ref.invalidateSelf();

  void _set(User? user) {
    if (user?.id != state.value?.id) {
      ref.read(sessionCacheProvider).clear();
    }
    state = AsyncData(user);
  }

  void _forget() {
    _set(null);
    // Para que Google vuelva a preguntar con qué cuenta entrar.
    unawaited(ref.read(externalAuthProvider).signOut());
  }
}

final sessionProvider = AsyncNotifierProvider<SessionController, User?>(SessionController.new);

/// Datos en memoria del usuario actual. Se descartan todos a la vez al cambiar de usuario: si otra persona
/// entra en el mismo dispositivo, nunca ve los de la anterior (A-013).
class SessionCache {
  final _links = <KeepAliveLink>{};

  void clear() {
    for (final link in _links.toList()) {
      link.close();
    }
    _links.clear();
  }
}

final sessionCacheProvider = Provider<SessionCache>((ref) => SessionCache());

extension CacheForSession on Ref {
  /// Conserva los datos de un provider `autoDispose` mientras dure la sesión.
  ///
  /// Con un registro y no escuchando a [sessionProvider]: Riverpod pausa los providers de las pantallas
  /// tapadas por otra, y no se enterarían del cierre de sesión.
  void cacheForSession() {
    final links = read(sessionCacheProvider)._links;
    final link = keepAlive();
    links.add(link);
    onDispose(() => links.remove(link));
  }
}
