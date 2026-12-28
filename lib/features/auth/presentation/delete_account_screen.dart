import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/widgets.dart';
import '../data/external_auth.dart';
import '../session_controller.dart';
import 'auth_scaffold.dart';

/// Borrado de la cuenta: explica qué pasa con los datos y pide la contraseña (si la hay) y confirmarlo.
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  bool _understood = false;
  bool _busy = false;
  String? _error;
  String? _passwordError;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete({required bool hasPassword, required bool usesApple}) async {
    if (!_form.currentState!.validate()) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _passwordError = null;
    });
    // Tras borrar, el router cambia de pantalla: el aviso tiene que salir por el messenger de la app.
    final messenger = ScaffoldMessenger.of(context);
    try {
      AppleCredential? apple;
      final external = ref.read(externalAuthProvider);
      if (usesApple && external.appleAvailable) {
        apple = await external.apple();
        if (apple == null) {
          return;
        }
      }
      await ref
          .read(sessionProvider.notifier)
          .deleteAccount(password: hasPassword ? _password.text : null, apple: apple);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            usesApple && apple == null
                ? 'Cuenta borrada. Puedes retirar el permiso de Hogar en los ajustes de tu cuenta de Apple.'
                : 'Tu cuenta se ha borrado.',
          ),
        ),
      );
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _passwordError = e.code == 'invalid-password' || e.code == 'password-required' ? e.message : null;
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
    final user = ref.watch(sessionProvider).value;
    if (user == null) {
      return const Scaffold();
    }
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Borrar mi cuenta')),
      body: ContentWidth(
        maxWidth: 560,
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Text('Esto no se puede deshacer', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              const _Consequence(
                Icons.person_off_outlined,
                'Se borran tu nombre, tu email, tu acceso y todos tus ingresos.',
              ),
              const _Consequence(
                Icons.home_outlined,
                'Los hogares en los que no quede nadie más se borran enteros, con sus gastos y facturas.',
              ),
              const _Consequence(
                Icons.group_outlined,
                'En los que compartes, los gastos y pagos se conservan sin tu nombre, para que las cuentas de los '
                'demás no cambien. Si eres el único propietario, pasa a serlo quien lleve más tiempo.',
              ),
              if (user.hasPassword) ...[
                const SizedBox(height: 8),
                PasswordField(controller: _password, errorText: _passwordError),
              ],
              const SizedBox(height: 8),
              CheckboxListTile(
                key: const Key('understood'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _understood,
                onChanged: _busy ? null : (value) => setState(() => _understood = value ?? false),
                title: const Text('Entiendo que mi cuenta y mis datos se borrarán para siempre'),
              ),
              if (_error != null) ErrorBox(_error!),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('submit'),
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.error,
                  foregroundColor: scheme.onError,
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: _busy || !_understood
                    ? null
                    : () => _delete(hasPassword: user.hasPassword, usesApple: user.usesApple),
                child: _busy
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Borrar mi cuenta'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Consequence extends StatelessWidget {
  const _Consequence(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: Theme.of(context).colorScheme.onSurfaceVariant),
        const SizedBox(width: 12),
        Expanded(child: Text(text)),
      ],
    ),
  );
}
