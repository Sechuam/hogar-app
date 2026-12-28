import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/ui/async_view.dart';
import '../data/auth_repository.dart';
import '../session_controller.dart';

/// Aviso para quien no ha confirmado su email. No bloquea nada; desaparece al confirmarlo.
class VerifyEmailCard extends ConsumerStatefulWidget {
  const VerifyEmailCard({super.key});

  @override
  ConsumerState<VerifyEmailCard> createState() => _VerifyEmailCardState();
}

class _VerifyEmailCardState extends ConsumerState<VerifyEmailCard> {
  bool _busy = false;

  Future<void> _resend() async {
    setState(() => _busy = true);
    try {
      await ref.read(authRepositoryProvider).resendVerification();
      if (mounted) {
        showMessage(context, 'Te hemos enviado otro enlace. Mira también en el correo no deseado.');
      }
    } on ApiException catch (e) {
      if (e.code == 'email-already-verified') {
        // Lo confirmó en otro dispositivo.
        await ref.read(sessionProvider.notifier).reload().catchError((_) {});
      } else if (mounted) {
        showError(context, e);
      }
    } catch (e) {
      if (mounted) {
        showError(context, e);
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
    if (user == null || user.emailVerified) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    return Card(
      key: const Key('verifyEmail'),
      color: scheme.secondaryContainer,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Confirma tu email', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(
              'Abre el enlace que enviamos a ${user.email}. Así podrás recuperar tu cuenta si olvidas la contraseña.',
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: _busy ? null : _resend, child: const Text('Reenviar enlace')),
            ),
          ],
        ),
      ),
    );
  }
}
