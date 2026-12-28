import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/money/money.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/dates.dart';
import '../../../core/ui/widgets.dart';
import '../../auth/session_controller.dart';
import '../../balances/data/balances_repository.dart';
import '../../households/data/households_repository.dart';
import '../data/expenses_repository.dart';
import 'expenses_tab.dart';

/// Edición de un gasto: lo pide a la API (también al recargar la página en web) y abre el formulario.
class ExpenseEditScreen extends ConsumerWidget {
  const ExpenseEditScreen({super.key, required this.householdId, required this.expenseId});

  final String householdId;
  final String expenseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expense = ref.watch(expenseProvider((householdId, expenseId)));
    return expense.hasValue
        ? ExpenseFormScreen(householdId: householdId, expense: expense.requireValue)
        : Scaffold(
            appBar: AppBar(title: const Text('Editar gasto')),
            body: AsyncView(
              value: expense,
              onRetry: () => ref.invalidate(expenseProvider((householdId, expenseId))),
              data: (_) => const SizedBox.shrink(),
            ),
          );
  }
}

/// Alta de un gasto o, con [expense], su edición. El reparto lo calcula la API con la política del hogar.
class ExpenseFormScreen extends ConsumerStatefulWidget {
  const ExpenseFormScreen({super.key, required this.householdId, this.expense});

  final String householdId;
  final Expense? expense;

  @override
  ConsumerState<ExpenseFormScreen> createState() => _ExpenseFormScreenState();
}

class _ExpenseFormScreenState extends ConsumerState<ExpenseFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(text: _original == null ? null : Money.toInput(_original!.amount));
  late final _description = TextEditingController(text: _original?.description);
  late ExpenseCategory _category = _original?.category ?? ExpenseCategory.groceries;
  late DateTime _date = _original?.date ?? Dates.today();
  late String? _paidBy = _original?.paidBy;
  bool _saving = false;
  Map<String, String> _fieldErrors = const {};

  String get _id => widget.householdId;

  Expense? get _original => widget.expense;

  /// Si la API va a recalcular el reparto con la situación actual del hogar.
  bool get _splitWillChange {
    final original = _original;
    return original != null &&
        (Money.parseInput(_amount.text) != original.amount || _date != original.date || _paidBy != original.paidBy);
  }

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final first = DateTime(2000);
    final last = Dates.today().add(const Duration(days: 365));
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      // Un gasto editado puede tener una fecha fuera del rango habitual.
      firstDate: _date.isBefore(first) ? _date : first,
      lastDate: _date.isAfter(last) ? _date : last,
    );
    if (picked != null) {
      setState(() => _date = picked);
    }
  }

  Future<void> _save(String paidBy) async {
    setState(() => _fieldErrors = const {});
    if (!_form.currentState!.validate()) {
      return;
    }
    setState(() => _saving = true);
    try {
      final data = NewExpense(
        amount: Money.parseInput(_amount.text)!,
        description: _description.text,
        category: _category,
        date: _date,
        paidBy: paidBy == _original?.paidBy ? null : paidBy,
      );
      final repository = ref.read(expensesRepositoryProvider);
      final original = _original;
      final expense = original == null
          ? await repository.create(_id, data)
          : await repository.update(_id, original.id, data);
      ref
        ..invalidate(expensesProvider(_id))
        ..invalidate(balancesProvider(_id))
        ..invalidate(suggestedTransfersProvider(_id));
      if (mounted) {
        // El aviso se muestra en la pantalla del hogar, que es adonde se vuelve.
        final messenger = ScaffoldMessenger.of(context);
        context.go('/households/$_id');
        for (final warning in expense.warningMessages) {
          messenger.showSnackBar(SnackBar(content: Text(warning)));
        }
      }
    } on ApiException catch (e) {
      setState(() => _fieldErrors = e.fieldErrors);
      if (e.fieldErrors.isEmpty && mounted) {
        showError(context, e);
      }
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
    final members = ref.watch(membersProvider(_id));
    final me = ref.watch(sessionProvider).value?.id;
    final household = ref.watch(householdProvider(_id)).value;
    final currency = household?.currency ?? 'EUR';
    final proportional = household?.splitPolicy == 'PROPORTIONAL';

    final list = members.value;
    final paidBy = list == null || list.isEmpty
        ? null
        : _paidBy ?? (list.any((m) => m.userId == me) ? me : list.first.userId)!;

    return Scaffold(
      appBar: AppBar(title: Text(_original == null ? 'Nuevo gasto' : 'Editar gasto')),
      // Fijo abajo y por encima del teclado: el numérico de iOS no tiene tecla para cerrarse y lo taparía.
      bottomNavigationBar: paidBy == null
          ? null
          : SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
                child: ContentWidth(
                  child: FilledButton.icon(
                    key: const Key('save'),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    onPressed: _saving ? null : () => _save(paidBy),
                    icon: _saving
                        ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.check),
                    label: Text(_original == null ? 'Guardar gasto' : 'Guardar cambios'),
                  ),
                ),
              ),
            ),
      body: AsyncView(
        value: members,
        onRetry: () => ref.invalidate(membersProvider(_id)),
        data: (list) {
          final theme = Theme.of(context);
          return Form(
            key: _form,
            child: ContentWidth(
              child: ListView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  TextFormField(
                    key: const Key('amount'),
                    controller: _amount,
                    autofocus: _original == null,
                    onChanged: _original == null ? null : (_) => setState(() {}),
                    style: theme.textTheme.headlineMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                    decoration: InputDecoration(
                      labelText: 'Importe',
                      hintText: '0,00',
                      suffixText: currency == 'EUR' ? '€' : currency,
                      suffixStyle: theme.textTheme.headlineSmall,
                      errorText: _fieldErrors['amount'],
                    ),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    validator: (v) => Money.parseInput(v ?? '') == null
                        ? 'Escribe un importe mayor que 0 con 2 decimales como mucho'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('description'),
                    controller: _description,
                    decoration: InputDecoration(
                      labelText: 'Descripción',
                      hintText: 'Compra semanal, luz de octubre…',
                      prefixIcon: const Icon(Icons.edit_note),
                      errorText: _fieldErrors['description'],
                    ),
                    textCapitalization: TextCapitalization.sentences,
                    maxLength: 200,
                    validator: (v) => (v ?? '').trim().isEmpty ? 'Describe el gasto' : null,
                  ),
                  const SectionHeader('Categoría', padding: EdgeInsets.fromLTRB(4, 4, 4, 8)),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final c in ExpenseCategory.values)
                        ChoiceChip(
                          avatar: Icon(categoryIcon(c), color: categoryColor(c, theme.brightness)),
                          label: Text(c.label),
                          selected: _category == c,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _category = c),
                        ),
                    ],
                  ),
                  const SectionHeader('Pagó'),
                  Wrap(
                    key: const Key('paidBy'),
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final m in list)
                        ChoiceChip(
                          avatar: MemberAvatar(id: m.userId, name: m.displayName, radius: 12),
                          label: Text(m.userId == me ? '${m.displayName} (yo)' : m.displayName),
                          selected: paidBy == m.userId,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _paidBy = m.userId),
                        ),
                      // Quien pagó ya no está en el hogar: se puede dejar, pero no elegir en un gasto nuevo.
                      if (_original case final original? when list.every((m) => m.userId != original.paidBy))
                        ChoiceChip(
                          avatar: MemberAvatar(id: original.paidBy, name: 'Ex-miembro', radius: 12),
                          label: const Text('Ex-miembro'),
                          selected: paidBy == original.paidBy,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _paidBy = original.paidBy),
                        ),
                    ],
                  ),
                  if (_fieldErrors['paidBy'] case final error?)
                    Padding(
                      padding: const EdgeInsets.only(top: 6, left: 4),
                      child: Text(error, style: TextStyle(color: theme.colorScheme.error)),
                    ),
                  const SectionHeader('Fecha'),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.event_outlined),
                      title: Text(Dates.relativeDay(_date)),
                      subtitle: _fieldErrors['date'] != null
                          ? Text(_fieldErrors['date']!, style: TextStyle(color: theme.colorScheme.error))
                          : proportional
                          ? Text('Se reparte según los ingresos de ${Dates.formatMonth(Dates.monthOf(_date))}')
                          : Text(Dates.format(_date)),
                      trailing: const Icon(Icons.edit_calendar_outlined),
                      onTap: _pickDate,
                    ),
                  ),
                  if (_splitWillChange)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 16, 4, 0),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline, size: 20, color: theme.colorScheme.onSurfaceVariant),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              proportional
                                  ? 'El reparto se volverá a calcular con los miembros y los ingresos actuales.'
                                  : 'El reparto se volverá a calcular entre los miembros actuales.',
                              key: const Key('splitWillChange'),
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
