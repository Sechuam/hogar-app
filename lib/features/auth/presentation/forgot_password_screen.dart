import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/ui/async_view.dart';
import '../data/auth_repository.dart';
import 'auth_scaffold.dart';

/// Pide el email con el enlace para elegir otra contraseña.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail});

  final String? initialEmail;

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail);
  bool _busy = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).requestPasswordReset(_email.text);
      if (mounted) {
        setState(() => _sent = true);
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
    return AuthScaffold(
      footer: [TextButton(onPressed: () => context.go('/'), child: const Text('Volver'))],
      children: _sent
          ? [
              Icon(Icons.mark_email_read_outlined, size: 48, color: theme.colorScheme.primary),
              const SizedBox(height: 12),
              Text('Revisa tu correo', textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
              const SizedBox(height: 8),
              // No confirma si la cuenta existe: la API tampoco lo dice.
              Text(
                'Si hay una cuenta con ${_email.text.trim()}, te hemos enviado un enlace para elegir otra contraseña. '
                'Caduca en una hora. Mira también en el correo no deseado.',
                textAlign: TextAlign.center,
              ),
            ]
          : [
              Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Recupera tu contraseña', style: theme.textTheme.titleLarge),
                    const SizedBox(height: 8),
                    const Text('Te enviaremos un enlace para elegir otra.'),
                    const SizedBox(height: 16),
                    TextFormField(
                      key: const Key('email'),
                      controller: _email,
                      decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.mail_outline)),
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      onFieldSubmitted: (_) => _submit(),
                      validator: (v) => (v ?? '').contains('@') ? null : 'Escribe un email válido',
                    ),
                    if (_error != null) ErrorBox(_error!),
                    const SizedBox(height: 20),
                    SubmitButton(label: 'Enviar enlace', busy: _busy, onPressed: _submit),
                  ],
                ),
              ),
            ],
    );
  }
}
