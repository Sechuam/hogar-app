import 'package:material_ui/material_ui.dart';

import 'brand.dart';

/// Marco común de las pantallas de acceso: logotipo, título y una tarjeta con el contenido.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({super.key, required this.children, this.footer = const []});

  /// Contenido de la tarjeta.
  final List<Widget> children;

  /// Debajo de la tarjeta (enlaces secundarios).
  final List<Widget> footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [scheme.primaryContainer.withValues(alpha: 0.6), scheme.surface],
            stops: const [0, 0.55],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: BrandMark()),
                      const SizedBox(height: 20),
                      Text('Hogar', textAlign: TextAlign.center, style: theme.textTheme.headlineMedium),
                      const SizedBox(height: 4),
                      Text(
                        'Gastos, tareas y cuentas claras en casa',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 32),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                        ),
                      ),
                      if (footer.isNotEmpty) const SizedBox(height: 12),
                      ...footer,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Error de un formulario, dentro de la tarjeta.
class ErrorBox extends StatelessWidget {
  const ErrorBox(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.only(top: 16),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: scheme.errorContainer, borderRadius: BorderRadius.circular(12)),
        child: Row(
          children: [
            Icon(Icons.error_outline, color: scheme.onErrorContainer, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                key: const Key('error'),
                style: TextStyle(color: scheme.onErrorContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Campo de contraseña con botón para verla.
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    this.label = 'Contraseña',
    this.isNew = false,
    this.errorText,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;

  /// Contraseña que se está eligiendo: exige el mínimo y ofrece generar una.
  final bool isNew;
  final String? errorText;
  final VoidCallback? onSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) => TextFormField(
    key: const Key('password'),
    controller: widget.controller,
    decoration: InputDecoration(
      labelText: widget.label,
      prefixIcon: const Icon(Icons.lock_outline),
      errorText: widget.errorText,
      helperText: widget.isNew ? 'Mínimo 8 caracteres' : null,
      suffixIcon: IconButton(
        tooltip: _visible ? 'Ocultar contraseña' : 'Mostrar contraseña',
        onPressed: () => setState(() => _visible = !_visible),
        icon: Icon(_visible ? Icons.visibility_off_outlined : Icons.visibility_outlined),
      ),
    ),
    obscureText: !_visible,
    autofillHints: [widget.isNew ? AutofillHints.newPassword : AutofillHints.password],
    onFieldSubmitted: widget.onSubmitted == null ? null : (_) => widget.onSubmitted!(),
    validator: (value) {
      if ((value ?? '').isEmpty) {
        return 'Escribe tu contraseña';
      }
      return widget.isNew && value!.length < 8 ? 'Mínimo 8 caracteres' : null;
    },
  );
}

/// Botón principal que muestra el progreso mientras se envía.
class SubmitButton extends StatelessWidget {
  const SubmitButton({super.key, required this.label, required this.busy, required this.onPressed, this.style});

  final String label;
  final bool busy;
  final VoidCallback onPressed;
  final ButtonStyle? style;

  @override
  Widget build(BuildContext context) => FilledButton(
    key: const Key('submit'),
    style: style,
    onPressed: busy ? null : onPressed,
    child: busy ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(label),
  );
}
