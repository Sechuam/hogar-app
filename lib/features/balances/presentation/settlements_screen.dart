import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/dates.dart';
import '../../../core/ui/motion.dart';
import '../../../core/ui/widgets.dart';
import '../../auth/session_controller.dart';
import '../../households/data/households_repository.dart';
import '../../households/presentation/household_screen.dart';
import '../data/balances_repository.dart';

/// Pagos registrados, los más recientes primero. Se pueden anular y anotar otros de cualquier importe.
class SettlementsScreen extends ConsumerStatefulWidget {
  const SettlementsScreen({super.key, required this.householdId});

  final String householdId;

  @override
  ConsumerState<SettlementsScreen> createState() => _SettlementsScreenState();
}

class _SettlementsScreenState extends ConsumerState<SettlementsScreen> {
  /// Páginas siguientes a la primera.
  final List<SettlementPage> _more = [];
  bool _loadingMore = false;

  String get _id => widget.householdId;

  Future<void> _loadMore(int page) async {
    setState(() => _loadingMore = true);
    try {
      final next = await ref.read(balancesRepositoryProvider).settlements(_id, page: page);
      if (mounted) {
        setState(() => _more.add(next));
      }
    } catch (e) {
      if (mounted) {
        showError(context, e);
      }
    } finally {
      if (mounted) {
        setState(() => _loadingMore = false);
      }
    }
  }

  Future<void> _delete(Settlement settlement, List<Member> members) async {
    final from = memberName(members, settlement.fromUserId);
    final to = memberName(members, settlement.toUserId);
    final ok = await confirm(
      context,
      title: 'Anular pago',
      message:
          'Se borrará el pago de ${Money.format(settlement.amount, settlement.currency)} de $from a $to, y los '
          'saldos volverán a contarlo como pendiente.',
      confirmLabel: 'Anular pago',
    );
    if (!ok) {
      return;
    }
    try {
      await ref.read(balancesRepositoryProvider).deleteSettlement(_id, settlement.id);
    } catch (e) {
      if (mounted) {
        showError(context, e);
      }
    } finally {
      if (mounted) {
        invalidateBalances(ref, _id);
      }
    }
  }

  Future<void> _add(List<Member> members, {required String me, required bool isOwner}) async {
    try {
      // Quien se fue con cuentas pendientes también puede pagar o cobrar.
      final balances = await ref.read(balancesProvider(_id).future);
      if (!mounted) {
        return;
      }
      final payment = await showModalBottomSheet<_Payment>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => _PaymentForm(
          people: [for (final m in balances.members) (m.userId, memberName(members, m.userId))],
          currency: balances.currency,
          me: me,
          isOwner: isOwner,
        ),
      );
      if (payment == null) {
        return;
      }
      await ref.read(balancesRepositoryProvider).settle(_id, payment.transfer, payment.date, note: payment.note);
      if (mounted) {
        invalidateBalances(ref, _id);
      }
    } catch (e) {
      if (mounted) {
        showError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Registrar o anular un pago recarga la primera página e invalida las siguientes.
    ref.listen(settlementsProvider(_id), (_, _) => setState(_more.clear));
    final first = ref.watch(settlementsProvider(_id));
    final members = ref.watch(membersProvider(_id)).value ?? const <Member>[];
    final me = ref.watch(sessionProvider).value?.id;
    final isOwner = members.any((m) => m.userId == me && m.isOwner);
    return Scaffold(
      appBar: AppBar(title: const Text('Pagos hechos')),
      floatingActionButton: me == null || members.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _add(members, me: me, isOwner: isOwner),
              icon: const Icon(Icons.add),
              label: const Text('Pago'),
            ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(settlementsProvider(_id).future),
        child: AsyncView(
          value: first,
          loading: const SkeletonList(highlight: false, cards: 3),
          onRetry: () => ref.invalidate(settlementsProvider(_id)),
          data: (page) {
            final last = _more.isEmpty ? page : _more.last;
            final items = [...page.items, for (final p in _more) ...p.items];
            if (items.isEmpty) {
              return ListView(
                children: const [
                  EmptyState(
                    icon: Icons.payments_outlined,
                    title: 'Todavía no hay pagos',
                    message: 'Cuando alguien salde su deuda por Bizum, transferencia o en mano, apúntalo aquí.',
                  ),
                ],
              );
            }
            return ContentWidth(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 104),
                children: [
                  Card(
                    child: Column(
                      children: [
                        for (final (i, s) in items.indexed) ...[
                          if (i > 0) const Divider(indent: 72),
                          ListTile(
                            leading: MemberAvatar(id: s.fromUserId, name: memberName(members, s.fromUserId)),
                            title: Text(
                              '${memberName(members, s.fromUserId)} → ${memberName(members, s.toUserId)}',
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text([Dates.format(s.date), ?s.note].join(' · ')),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AmountText(s.amount, s.currency),
                                if (isOwner || s.involves(me))
                                  IconButton(
                                    key: Key('undo-${s.id}'),
                                    tooltip: 'Anular pago',
                                    onPressed: () => _delete(s, members),
                                    icon: const Icon(Icons.delete_outline),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (last.hasMore)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Center(
                        child: _loadingMore
                            ? const CircularProgressIndicator()
                            : OutlinedButton.icon(
                                onPressed: () => _loadMore(last.page + 1),
                                icon: const Icon(Icons.expand_more),
                                label: const Text('Cargar más'),
                              ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Payment {
  const _Payment(this.transfer, this.date, this.note);

  final Transfer transfer;
  final DateTime date;
  final String note;
}

/// Pago de cualquier importe entre dos personas. Quien no es propietario solo puede anotar los suyos.
class _PaymentForm extends StatefulWidget {
  const _PaymentForm({required this.people, required this.currency, required this.me, required this.isOwner});

  final List<(String id, String name)> people;
  final String currency;
  final String me;
  final bool isOwner;

  @override
  State<_PaymentForm> createState() => _PaymentFormState();
}

class _PaymentFormState extends State<_PaymentForm> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late String _from = widget.me;
  late String? _to = widget.people.map((p) => p.$1).where((id) => id != widget.me).firstOrNull;
  DateTime _date = Dates.today();
  bool _submitted = false;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  String? get _peopleError => _to == null || _from == _to
      ? 'Elige a dos personas distintas'
      : !widget.isOwner && _from != widget.me && _to != widget.me
      ? 'Solo un propietario puede apuntar pagos entre otras personas'
      : null;

  void _submit() {
    setState(() => _submitted = true);
    if (!_form.currentState!.validate() || _peopleError != null) {
      return;
    }
    Navigator.pop(
      context,
      _Payment(Transfer(fromUserId: _from, toUserId: _to!, amount: Money.parseInput(_amount.text)!), _date, _note.text),
    );
  }

  Widget _people(Key key, String? selected, ValueChanged<String> onSelected) => Wrap(
    key: key,
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final (id, name) in widget.people)
        ChoiceChip(
          avatar: MemberAvatar(id: id, name: name, radius: 12),
          label: Text(id == widget.me ? '$name (yo)' : name),
          selected: selected == id,
          showCheckmark: false,
          onSelected: (_) => setState(() => onSelected(id)),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
    child: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Apuntar un pago', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          const Text('La app no mueve dinero: solo anota un pago ya hecho.'),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('paymentAmount'),
            controller: _amount,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Importe',
              hintText: '0,00',
              suffixText: widget.currency == 'EUR' ? '€' : widget.currency,
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: (v) =>
                Money.parseInput(v ?? '') == null ? 'Escribe un importe mayor que 0 con 2 decimales como mucho' : null,
          ),
          FormBlock(label: 'Quién ha pagado', child: _people(const Key('paymentFrom'), _from, (id) => _from = id)),
          FormBlock(
            label: 'A quién',
            error: _submitted ? _peopleError : null,
            child: _people(const Key('paymentTo'), _to, (id) => _to = id),
          ),
          FormBlock(
            label: 'Fecha',
            child: DateCard(date: _date, onChanged: (d) => setState(() => _date = d), lastDate: Dates.today()),
          ),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('paymentNote'),
            controller: _note,
            maxLength: 200,
            decoration: const InputDecoration(
              counterText: '',
              labelText: 'Nota (opcional)',
              hintText: 'Bizum, en mano…',
            ),
            textCapitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            key: const Key('paymentSave'),
            onPressed: _submit,
            icon: const Icon(Icons.check),
            label: const Text('Apuntar pago'),
          ),
        ],
      ),
    ),
  );
}
