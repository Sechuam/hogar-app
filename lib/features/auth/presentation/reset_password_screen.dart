import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/ui/async_view.dart';
import '../data/auth_repository.dart';
import '../session_controller.dart';
import 'auth_scaffold.dart';

/// Destino del enlace del email de recuperación: elegir la contraseña nueva.
class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key, required this.token});

  final String? token;

  @override
  ConsumerState<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  bool _busy = false;
  late bool _invalidLink = (widget.token ?? '').isEmpty;
  String? _error;
  String? _passwordError;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _passwordError = null;
    });
    try {
      await ref.read(authRepositoryProvider).resetPassword(widget.token!, _password.text);
      // La API ha cerrado todas las sesiones, también la que hubiera abierta aquí.
      if (ref.read(sessionProvider).value != null) {
        await ref.read(sessionProvider.notifier).logout().catchError((_) {});
      }
      if (mounted) {
        showMessage(context, 'Contraseña cambiada. Ya puedes iniciar sesión.');
        context.go('/login');
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _invalidLink = e.code == 'invalid-email-token';
          _passwordError = e.fieldErrors['newPassword'];
          _error = _passwordError == null ? e.message : null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = errorMessage(e));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_invalidLink) {
      return AuthScaffold(
        children: [
          Icon(Icons.link_off, size: 48, color: theme.colorScheme.error),
          const SizedBox(height: 12),
          Text('Este enlace ya no vale', textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text('Ha caducado, ya se ha usado o has pedido otro después.', textAlign: TextAlign.center),
          const SizedBox(height: 20),
          FilledButton(onPressed: () => context.go('/forgot-password'), child: const Text('Pedir otro enlace')),
        ],
      );
    }
    return AuthScaffold(
      children: [
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Elige una contraseña nueva', style: theme.textTheme.titleLarge),
              const SizedBox(height: 8),
              const Text('Se cerrará la sesión en todos tus dispositivos.'),
              const SizedBox(height: 16),
              PasswordField(
                controller: _password,
                label: 'Contraseña nueva',
                isNew: true,
                errorText: _passwordError,
                onSubmitted: _submit,
              ),
              if (_error != null) ErrorBox(_error!),
              const SizedBox(height: 20),
              SubmitButton(label: 'Cambiar contraseña', busy: _busy, onPressed: _submit),
            ],
          ),
        ),
      ],
    );
  }
}
