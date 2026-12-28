import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/ui/async_view.dart';
import '../../../core/ui/dates.dart';
import '../../../core/ui/motion.dart';
import '../../../core/ui/widgets.dart';
import '../../auth/session_controller.dart';
import '../../balances/data/balances_repository.dart';
import '../../tasks/data/tasks_repository.dart';
import '../data/households_repository.dart';

/// Cabecera del hogar, miembros, reparto, plan y uso, invitar y salir del hogar.
class HouseholdInfoTab extends ConsumerWidget {
  const HouseholdInfoTab({super.key, required this.householdId});

  final String householdId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final household = ref.watch(householdProvider(householdId));
    final members = ref.watch(membersProvider(householdId));
    final plan = ref.watch(planProvider(householdId));
    final me = ref.watch(sessionProvider).value?.id;

    Future<void> refresh() async {
      ref
        ..invalidate(householdProvider(householdId))
        ..invalidate(planProvider(householdId))
        ..invalidate(invitationsProvider(householdId));
      ref.invalidate(membersProvider(householdId));
      await ref.read(membersProvider(householdId).future);
    }

    return RefreshIndicator(
      onRefresh: refresh,
      child: ContentWidth(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            if (household.value case final h?)
              Appear(
                child: _HeaderCard(household: h, onRename: h.isOwner ? () => _rename(context, ref, h) : null),
              ),
            SectionHeader(
              'Miembros',
              trailing: (household.value?.isOwner ?? false)
                  ? FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 36)),
                      onPressed: () => _invite(context, ref),
                      icon: const Icon(Icons.person_add_alt, size: 18),
                      label: const Text('Invitar'),
                    )
                  : null,
            ),
            AsyncView(
              value: members,
              onRetry: refresh,
              data: (list) => Card(
                child: Column(
                  children: [
                    for (final (i, m) in list.indexed) ...[
                      if (i > 0) const Divider(indent: 72),
                      ListTile(
                        leading: MemberAvatar(id: m.userId, name: m.displayName),
                        title: Text(m.userId == me ? '${m.displayName} (yo)' : m.displayName),
                        subtitle: Text(m.email, overflow: TextOverflow.ellipsis),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (m.isOwner)
                              Tooltip(
                                message: 'Propietario',
                                child: Icon(Icons.star_rounded, color: Theme.of(context).colorScheme.tertiary),
                              ),
                            if (_actionsFor(m, list, me) case final actions when actions.isNotEmpty)
                              PopupMenuButton<_MemberAction>(
                                key: Key('member-${m.userId}'),
                                tooltip: 'Opciones de ${m.displayName}',
                                onSelected: (action) => _onMemberAction(context, ref, m, action, isMe: m.userId == me),
                                itemBuilder: (context) => [
                                  for (final action in actions)
                                    PopupMenuItem(
                                      value: action,
                                      child: Text(action.label(isMe: m.userId == me)),
                                    ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (household.value?.isOwner ?? false) InvitationsCard(householdId: householdId),
            const SectionHeader('Reparto de gastos'),
            if (household.value case final h?) SplitPolicyCard(household: h),
            const SectionHeader('Plan'),
            AsyncView(
              value: plan,
              onRetry: refresh,
              data: (p) => PlanCard(plan: p),
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
              onPressed: () => _leave(context, ref),
              icon: const Icon(Icons.logout),
              label: const Text('Salir del hogar'),
            ),
          ],
        ),
      ),
    );
  }

  /// Lo que quien mira puede hacer con [member]: nada si no es propietario.
  static List<_MemberAction> _actionsFor(Member member, List<Member> all, String? me) {
    if (!all.any((m) => m.userId == me && m.isOwner)) {
      return const [];
    }
    final owners = all.where((m) => m.isOwner).length;
    return [
      if (!member.isOwner) _MemberAction.makeOwner,
      // El último propietario no puede dejar de serlo.
      if (member.isOwner && owners > 1) _MemberAction.removeOwner,
      if (member.userId != me) _MemberAction.expel,
    ];
  }

  Future<void> _onMemberAction(
    BuildContext context,
    WidgetRef ref,
    Member member,
    _MemberAction action, {
    required bool isMe,
  }) async {
    final name = member.displayName;
    final (title, message, label) = switch (action) {
      _MemberAction.makeOwner => (
        'Hacer propietario',
        '$name podrá invitar y expulsar, cambiar el reparto y editar cualquier gasto. Tú seguirás siendo '
            'propietario.',
        'Hacer propietario',
      ),
      _MemberAction.removeOwner => (
        'Quitar como propietario',
        isMe
            ? 'Dejarás de poder gestionar el hogar. Otro propietario tendría que devolvértelo.'
            : '$name seguirá en el hogar, pero no podrá gestionarlo.',
        'Quitar',
      ),
      _MemberAction.expel => (
        'Expulsar a $name',
        'Dejará de ver el hogar. Sus gastos y su saldo se conservan, y no podrá volver con un código anterior.',
        'Expulsar',
      ),
    };
    if (!await confirm(context, title: title, message: message, confirmLabel: label) || !context.mounted) {
      return;
    }
    final repository = ref.read(householdsRepositoryProvider);
    try {
      await switch (action) {
        _MemberAction.makeOwner => repository.changeRole(householdId, member.userId, owner: true),
        _MemberAction.removeOwner => repository.changeRole(householdId, member.userId, owner: false),
        _MemberAction.expel => repository.removeMember(householdId, member.userId),
      };
    } catch (e) {
      if (context.mounted) {
        showError(context, e);
      }
    } finally {
      ref
        ..invalidate(membersProvider(householdId))
        ..invalidate(householdProvider(householdId))
        ..invalidate(myHouseholdsProvider)
        ..invalidate(planProvider(householdId))
        ..invalidate(balancesProvider(householdId))
        ..invalidate(pendingTasksProvider(householdId));
    }
  }

  Future<void> _rename(BuildContext context, WidgetRef ref, Household household) async {
    final name = await askText(
      context,
      title: 'Nombre del hogar',
      label: 'Nombre',
      action: 'Guardar',
      initial: household.name,
      maxLength: 100,
    );
    if (name == null || name == household.name || !context.mounted) {
      return;
    }
    try {
      await ref.read(householdsRepositoryProvider).rename(householdId, name);
      ref
        ..invalidate(householdProvider(householdId))
        ..invalidate(myHouseholdsProvider);
    } catch (e) {
      if (context.mounted) {
        showError(context, e);
      }
    }
  }

  Future<void> _invite(BuildContext context, WidgetRef ref) async {
    try {
      final invitation = await ref.read(householdsRepositoryProvider).invite(householdId);
      ref.invalidate(invitationsProvider(householdId));
      if (!context.mounted) {
        return;
      }
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Código de invitación'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: SelectableText(
                  invitation.code,
                  key: const Key('invitationCode'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    letterSpacing: 4,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: Theme.of(context).colorScheme.onSecondaryContainer,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Válido hasta el ${Dates.format(invitation.expiresAt)}. '
                'Quien lo reciba lo usa en "Unirme con un código".',
              ),
            ],
          ),
          actions: [
            TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: invitation.code));
                if (context.mounted) {
                  Navigator.pop(context);
                  showMessage(context, 'Código copiado');
                }
              },
              icon: const Icon(Icons.copy),
              label: const Text('Copiar'),
            ),
            FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Hecho')),
          ],
        ),
      );
    } catch (e) {
      if (context.mounted) {
        showError(context, e);
      }
    }
  }

  Future<void> _leave(BuildContext context, WidgetRef ref) async {
    final ok = await confirm(
      context,
      title: 'Salir del hogar',
      message: 'Dejarás de ver este hogar. Tus gastos y saldos se conservan para el resto.',
      confirmLabel: 'Salir',
    );
    if (!ok) {
      return;
    }
    try {
      await ref.read(householdsRepositoryProvider).leave(householdId);
      ref.invalidate(myHouseholdsProvider);
      if (context.mounted) {
        context.go('/');
      }
    } catch (e) {
      if (context.mounted) {
        showError(context, e);
      }
    }
  }
}

enum _MemberAction {
  makeOwner,
  removeOwner,
  expel;

  String label({required bool isMe}) => switch (this) {
    makeOwner => 'Hacer propietario',
    removeOwner => isMe ? 'Dejar de ser propietario' : 'Quitar como propietario',
    expel => 'Expulsar',
  };
}

/// Códigos que aún sirven para entrar, con opción de anularlos. No ocupa sitio si no hay ninguno.
class InvitationsCard extends ConsumerWidget {
  const InvitationsCard({super.key, required this.householdId});

  final String householdId;

  Future<void> _revoke(BuildContext context, WidgetRef ref, Invitation invitation) async {
    final ok = await confirm(
      context,
      title: 'Anular invitación',
      message: 'El código ${invitation.code} dejará de funcionar. Quien ya entró con él sigue en el hogar.',
      confirmLabel: 'Anular',
    );
    if (!ok) {
      return;
    }
    try {
      await ref.read(householdsRepositoryProvider).revokeInvitation(householdId, invitation.id);
    } catch (e) {
      if (context.mounted) {
        showError(context, e);
      }
    } finally {
      ref.invalidate(invitationsProvider(householdId));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invitations = ref.watch(invitationsProvider(householdId)).value ?? const <Invitation>[];
    if (invitations.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader('Invitaciones activas'),
        Card(
          child: Column(
            children: [
              for (final (i, invitation) in invitations.indexed) ...[
                if (i > 0) const Divider(indent: 16),
                ListTile(
                  title: Text(
                    invitation.code,
                    style: const TextStyle(letterSpacing: 2, fontFeatures: [FontFeature.tabularFigures()]),
                  ),
                  subtitle: Text(
                    [
                      'Hasta el ${Dates.format(invitation.expiresAt)}',
                      if (invitation.maxUses case final max?)
                        '${invitation.uses} de $max usos'
                      else if (invitation.uses > 0)
                        invitation.uses == 1 ? 'usada 1 vez' : 'usada ${invitation.uses} veces',
                    ].join(' · '),
                  ),
                  trailing: IconButton(
                    key: Key('revoke-${invitation.id}'),
                    tooltip: 'Anular ${invitation.code}',
                    onPressed: () => _revoke(context, ref, invitation),
                    icon: const Icon(Icons.link_off),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Política de reparto de los gastos nuevos (la cambia el OWNER) y acceso a los ingresos.
class SplitPolicyCard extends ConsumerStatefulWidget {
  const SplitPolicyCard({super.key, required this.household});

  final Household household;

  @override
  ConsumerState<SplitPolicyCard> createState() => _SplitPolicyCardState();
}

class _SplitPolicyCardState extends ConsumerState<SplitPolicyCard> {
  bool _saving = false;

  Future<void> _change(String policy) async {
    final proportional = policy == 'PROPORTIONAL';
    final ok = await confirm(
      context,
      title: proportional ? 'Reparto proporcional' : 'Reparto a partes iguales',
      message:
          '${proportional ? 'Cada gasto nuevo se repartirá según los ingresos de cada miembro en el mes del gasto.' : 'Cada gasto nuevo se repartirá a partes iguales.'}'
          '\n\nLos gastos ya creados conservan su reparto.',
      confirmLabel: 'Cambiar',
    );
    if (!ok) {
      return;
    }
    setState(() => _saving = true);
    try {
      final id = widget.household.id;
      await ref.read(householdsRepositoryProvider).updateSplitPolicy(id, policy);
      ref
        ..invalidate(householdProvider(id))
        ..invalidate(myHouseholdsProvider);
    } catch (e) {
      if (mounted) {
        showError(context, e);
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.household;
    final proportional = h.splitPolicy == 'PROPORTIONAL';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 'EQUAL', label: Text('A partes iguales')),
                ButtonSegment(value: 'PROPORTIONAL', label: Text('Según ingresos')),
              ],
              selected: {h.splitPolicy},
              onSelectionChanged: h.isOwner && !_saving ? (s) => _change(s.single) : null,
            ),
            const SizedBox(height: 8),
            Text(
              [
                proportional
                    ? 'Cada uno paga en proporción a sus ingresos del mes del gasto.'
                    : 'Cada gasto se divide a partes iguales entre los miembros.',
                if (!h.isOwner) 'Solo el propietario puede cambiarlo.',
              ].join(' '),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => context.go('/households/${h.id}/incomes'),
              icon: const Icon(Icons.savings_outlined),
              label: const Text('Ingresos del hogar'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Plan del hogar con el uso frente a sus límites.
class PlanCard extends StatelessWidget {
  const PlanCard({super.key, required this.plan});

  final PlanInfo plan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                TonalIcon(
                  plan.isPremium ? Icons.workspace_premium_rounded : Icons.inventory_2_outlined,
                  color: plan.isPremium ? theme.colorScheme.tertiary : theme.colorScheme.primary,
                  size: 40,
                ),
                const SizedBox(width: 12),
                Text('Plan ${plan.plan}', style: theme.textTheme.titleMedium),
              ],
            ),
            if (plan.isPremium)
              const Text('Sin límites de miembros, facturas ni historial.')
            else ...[
              const SizedBox(height: 12),
              _Usage(
                label: 'Miembros',
                value: '${plan.members} de ${plan.maxMembers}',
                ratio: plan.members / plan.maxMembers!,
              ),
              _Usage(
                label: 'Facturas',
                value: '${formatBytes(plan.storageBytes)} de ${formatBytes(plan.maxStorageBytes!)}',
                ratio: plan.storageBytes / plan.maxStorageBytes!,
              ),
              if (plan.historyStart != null)
                Text(
                  'Historial visible desde el ${Dates.format(plan.historyStart!)}',
                  style: theme.textTheme.bodySmall,
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Usage extends StatelessWidget {
  const _Usage({required this.label, required this.value, required this.ratio});

  final String label;
  final String value;
  final double ratio;

  @override
  Widget build(BuildContext context) {
    final full = ratio >= 1;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label)),
              Text(value),
            ],
          ),
          const SizedBox(height: 4),
          LinearProgressIndicator(value: ratio.clamp(0, 1), color: full ? Theme.of(context).colorScheme.error : null),
        ],
      ),
    );
  }
}

/// Cabecera de la pestaña: el hogar, tu papel y quién vive en él.
class _HeaderCard extends StatelessWidget {
  const _HeaderCard({required this.household, required this.onRename});

  final Household household;

  /// `null` si no puede cambiar el nombre.
  final VoidCallback? onRename;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final on = theme.colorScheme.onPrimaryContainer;
    return HighlightCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(Icons.home_rounded, size: 30, color: theme.colorScheme.primary),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(household.name, style: theme.textTheme.headlineSmall?.copyWith(color: on)),
                    Text(
                      '${household.isOwner ? 'Eres propietario' : 'Eres miembro'} · ${household.currency}',
                      style: theme.textTheme.bodyMedium?.copyWith(color: on.withValues(alpha: 0.8)),
                    ),
                  ],
                ),
              ),
              if (onRename != null)
                IconButton(
                  key: const Key('renameHousehold'),
                  tooltip: 'Cambiar el nombre del hogar',
                  color: on,
                  onPressed: onRename,
                  icon: const Icon(Icons.edit_outlined),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Fact(
                icon: Icons.group_outlined,
                text: household.memberCount == 1 ? '1 miembro' : '${household.memberCount} miembros',
              ),
              _Fact(
                icon: Icons.pie_chart_outline_rounded,
                text: household.splitPolicy == 'PROPORTIONAL' ? 'Según ingresos' : 'A partes iguales',
              ),
              _Fact(icon: Icons.workspace_premium_outlined, text: 'Plan ${household.plan}'),
            ],
          ),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final on = theme.colorScheme.onPrimaryContainer;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: on),
          const SizedBox(width: 6),
          Text(text, style: theme.textTheme.labelMedium?.copyWith(color: on)),
        ],
      ),
    );
  }
}
