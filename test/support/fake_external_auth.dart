import 'dart:async';

import 'package:hogar_app/features/auth/data/external_auth.dart';
import 'package:material_ui/material_ui.dart';

/// Google y Apple falsos: por defecto sin configurar, como en desarrollo.
class FakeExternalAuth implements ExternalAuth {
  @override
  bool googleAvailable = false;

  @override
  bool appleAvailable = false;

  /// `null` = el usuario cancela.
  String? googleToken;
  AppleCredential? appleCredential;
  Object? error;
  int signOuts = 0;

  final webTokens = StreamController<String>.broadcast();

  @override
  Future<String?> googleIdToken() async => error == null ? googleToken : throw error!;

  @override
  Widget? googleWebButton() => null;

  @override
  Stream<String> get googleWebTokens => webTokens.stream;

  @override
  Future<AppleCredential?> apple() async => error == null ? appleCredential : throw error!;

  @override
  Future<void> signOut() async => signOuts++;
}
