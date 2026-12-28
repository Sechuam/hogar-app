import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/ui/async_view.dart';
import '../../../core/ui/theme_mode.dart';
import '../../../core/ui/widgets.dart';
import '../data/auth_repository.dart';
import '../session_controller.dart';
import 'verify_email_card.dart';

/// Mi cuenta: perfil, contraseña, apariencia, cerrar sesión y borrar la cuenta.
class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  Future<void> _changePassword(BuildContext context, WidgetRef ref, User user) async {
    final ok = await confirm(
      context,
      title: user.hasPassword ? 'Cambiar contraseña' : 'Crear contraseña',
      message:
          'Te enviaremos a ${user.email} un enlace para elegirla. Al hacerlo se cerrará la sesión en todos '
          'tus dispositivos.',
      confirmLabel: 'Enviar enlace',
    );
    if (!ok || !context.mounted) {
      return;
    }
    try {
      await ref.read(authRepositoryProvider).requestPasswordReset(user.email);
      if (context.mounted) {
        showMessage(context, 'Enlace enviado a ${user.email}');
      }
    } catch (e) {
      if (context.mounted) {
        showError(context, e);
      }
    }
  }

  Future<void> _changeName(BuildContext context, WidgetRef ref, User user) async {
    final name = await askText(
      context,
      title: 'Tu nombre',
      label: 'Nombre',
      action: 'Guardar',
      initial: user.displayName,
      maxLength: 100,
    );
    if (name == null || name == user.displayName || !context.mounted) {
      return;
    }
    try {
      await ref.read(sessionProvider.notifier).changeName(name);
    } catch (e) {
      if (context.mounted) {
        showError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).value;
    if (user == null) {
      // Un instante, mientras el router lleva a /login.
      return const Scaffold();
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final providers = [
      for (final provider in user.linkedProviders)
        switch (provider) {
          'GOOGLE' => 'Google',
          'APPLE' => 'Apple',
          _ => provider,
        },
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Mi cuenta')),
      body: ContentWidth(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            const VerifyEmailCard(),
            HighlightCard(
              child: Row(
                children: [
                  MemberAvatar(id: user.id, name: user.displayName, radius: 28),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.displayName,
                          style: theme.textTheme.titleLarge?.copyWith(color: scheme.onPrimaryContainer),
                        ),
                        Text(user.email, style: TextStyle(color: scheme.onPrimaryContainer)),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const Key('changeName'),
                    tooltip: 'Cambiar mi nombre',
                    color: scheme.onPrimaryContainer,
                    onPressed: () => _changeName(context, ref, user),
                    icon: const Icon(Icons.edit_outlined),
                  ),
                ],
              ),
            ),
            const SectionHeader('Acceso'),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.lock_outline),
                    title: Text(user.hasPassword ? 'Cambiar contraseña' : 'Crear contraseña'),
                    subtitle: user.hasPassword ? null : const Text('Para entrar también con tu email'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _changePassword(context, ref, user),
                  ),
                  if (providers.isNotEmpty)
                    ListTile(leading: const Icon(Icons.link), title: Text('Entras con ${providers.join(' y ')}')),
                ],
              ),
            ),
            const SectionHeader('Esta app'),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.contrast),
                    title: const Text('Apariencia'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => showThemeModePicker(context),
                  ),
                  ListTile(
                    leading: const Icon(Icons.logout),
                    title: const Text('Cerrar sesión'),
                    onTap: () => ref.read(sessionProvider.notifier).logout(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Card(
              child: ListTile(
                key: const Key('deleteAccount'),
                leading: Icon(Icons.delete_forever_outlined, color: scheme.error),
                title: Text('Borrar mi cuenta', style: TextStyle(color: scheme.error)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go('/account/delete'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
