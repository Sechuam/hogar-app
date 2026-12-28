import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/ui/async_view.dart';
import '../data/external_auth.dart';
import '../session_controller.dart';
import 'auth_scaffold.dart';

/// Inicio de sesión y registro con email, Google o Apple. Los errores de campo de la API se muestran en
/// su campo.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  late final StreamSubscription<String> _googleWeb;
  late final Widget? _googleWebButton;
  bool _register = false;
  bool _busy = false;
  String? _error;
  Map<String, String> _fieldErrors = const {};

  SessionController get _session => ref.read(sessionProvider.notifier);

  @override
  void initState() {
    super.initState();
    final external = ref.read(externalAuthProvider);
    _googleWebButton = external.googleWebButton();
    _googleWeb = external.googleWebTokens.listen((idToken) => _run(() => _session.loginWithGoogle(idToken)));
  }

  @override
  void dispose() {
    unawaited(_googleWeb.cancel());
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_form.currentState!.validate()) {
      setState(() => _error = null);
      return;
    }
    _run(
      () => _register
          ? _session.register(_email.text, _password.text, _name.text)
          : _session.login(_email.text, _password.text),
    );
  }

  Future<void> _google() async {
    final idToken = await ref.read(externalAuthProvider).googleIdToken();
    if (idToken != null) {
      await _session.loginWithGoogle(idToken);
    }
  }

  Future<void> _apple() async {
    final credential = await ref.read(externalAuthProvider).apple();
    if (credential != null) {
      await _session.loginWithApple(credential);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
      _fieldErrors = const {};
    });
    try {
      await action();
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _fieldErrors = e.fieldErrors;
          _error = e.fieldErrors.isEmpty ? e.message : null;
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
    final external = ref.watch(externalAuthProvider);
    return AuthScaffold(
      footer: [
        TextButton(
          onPressed: _busy
              ? null
              : () => setState(() {
                  _register = !_register;
                  _error = null;
                  _fieldErrors = const {};
                }),
          child: Text(_register ? 'Ya tengo cuenta' : 'Crear una cuenta nueva'),
        ),
      ],
      children: [
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Text(
                  _register ? 'Crea tu cuenta' : 'Inicia sesión',
                  key: ValueKey(_register),
                  style: theme.textTheme.titleLarge,
                ),
              ),
              const SizedBox(height: 16),
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                alignment: Alignment.topCenter,
                child: _register
                    ? Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: TextFormField(
                          key: const Key('name'),
                          controller: _name,
                          decoration: InputDecoration(
                            labelText: 'Nombre',
                            prefixIcon: const Icon(Icons.person_outline),
                            errorText: _fieldErrors['displayName'],
                          ),
                          textInputAction: TextInputAction.next,
                          textCapitalization: TextCapitalization.words,
                          autofillHints: const [AutofillHints.name],
                          validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe tu nombre' : null,
                        ),
                      )
                    : const SizedBox(width: double.infinity),
              ),
              TextFormField(
                key: const Key('email'),
                controller: _email,
                decoration: InputDecoration(
                  labelText: 'Email',
                  prefixIcon: const Icon(Icons.mail_outline),
                  errorText: _fieldErrors['email'],
                ),
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                validator: (v) => (v ?? '').contains('@') ? null : 'Escribe un email válido',
              ),
              const SizedBox(height: 12),
              PasswordField(
                controller: _password,
                isNew: _register,
                errorText: _fieldErrors['password'],
                onSubmitted: _submit,
              ),
              if (!_register)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    key: const Key('forgot'),
                    onPressed: _busy ? null : () => context.go('/forgot-password', extra: _email.text.trim()),
                    child: const Text('¿Has olvidado tu contraseña?'),
                  ),
                ),
              if (_error != null) ErrorBox(_error!),
              const SizedBox(height: 20),
              SubmitButton(label: _register ? 'Crear cuenta' : 'Entrar', busy: _busy, onPressed: _submit),
            ],
          ),
        ),
        if (external.googleAvailable || external.appleAvailable) ...[
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Row(
              children: [
                Expanded(child: Divider()),
                Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Text('o')),
                Expanded(child: Divider()),
              ],
            ),
          ),
          if (external.appleAvailable)
            Padding(
              padding: EdgeInsets.only(bottom: external.googleAvailable ? 12 : 0),
              child: _ProviderButton(
                key: const Key('apple'),
                icon: Icons.apple,
                label: 'Continuar con Apple',
                onPressed: _busy ? null : () => _run(_apple),
              ),
            ),
          if (external.googleAvailable)
            if (_googleWebButton case final button?)
              Center(child: button)
            else
              _ProviderButton(
                key: const Key('google'),
                icon: Icons.g_mobiledata,
                label: 'Continuar con Google',
                onPressed: _busy ? null : () => _run(_google),
              ),
        ],
      ],
    );
  }
}

/// Mismo tamaño y peso visual para todos los proveedores, como piden sus normas de marca.
class _ProviderButton extends StatelessWidget {
  const _ProviderButton({super.key, required this.icon, required this.label, required this.onPressed});

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: scheme.onSurface,
        foregroundColor: scheme.surface,
        minimumSize: const Size.fromHeight(48),
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: 26),
      label: Text(label),
    );
  }
}
