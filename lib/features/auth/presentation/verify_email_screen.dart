import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/ui/async_view.dart';
import '../data/auth_repository.dart';
import '../session_controller.dart';
import 'auth_scaffold.dart';

/// Destino del enlace del email de verificación: lo canjea al abrirse.
class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key, required this.token});

  final String? token;

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  bool _busy = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _verify();
  }

  Future<void> _verify() async {
    Object? error;
    try {
      final token = widget.token ?? '';
      if (token.isEmpty) {
        throw const ApiException(code: 'invalid-email-token', message: 'Al enlace le falta una parte.');
      }
      await ref.read(authRepositoryProvider).verifyEmail(token);
      // Si hay sesión en este dispositivo, que deje de pedir la verificación.
      if (await ref.read(sessionProvider.future).catchError((_) => null) != null) {
        await ref.read(sessionProvider.notifier).reload().catchError((_) {});
      }
    } catch (e) {
      error = e;
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  void _retry() {
    setState(() {
      _busy = true;
      _error = null;
    });
    _verify();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = _error;
    final invalid = error is ApiException && error.code == 'invalid-email-token';
    return AuthScaffold(
      children: _busy
          ? const [
              Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
            ]
          : [
              Icon(
                error == null ? Icons.verified_outlined : Icons.link_off,
                size: 48,
                color: error == null ? theme.colorScheme.primary : theme.colorScheme.error,
              ),
              const SizedBox(height: 12),
              Text(
                error == null ? 'Email confirmado' : 'No se pudo confirmar',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                error == null
                    ? 'Gracias. Ya puedes seguir usando Hogar.'
                    : invalid
                    ? '${error.message} Puedes pedir otro enlace desde tu cuenta.'
                    : errorMessage(error),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              if (error != null && !invalid)
                FilledButton(onPressed: _retry, child: const Text('Reintentar'))
              else
                FilledButton(onPressed: () => context.go('/'), child: const Text('Ir a la app')),
            ],
    );
  }
}
