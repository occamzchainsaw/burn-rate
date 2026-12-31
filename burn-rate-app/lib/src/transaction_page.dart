import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import 'describe_error.dart';
import 'dialogs.dart';
import 'ledger.dart';
import 'page_body.dart';

const _currencies = [
  'PLN', 'EUR', 'USD', 'GBP', 'CHF', 'CZK', 'DKK', 'HUF', 'JPY', 'NOK', //
  'RON', 'SEK', 'TRY', 'UAH',
];

/// Adds a transaction, or edits [transaction].
class TransactionPage extends StatefulWidget {
  const TransactionPage({required this.ledger, this.transaction, super.key});

  final Ledger ledger;
  final Transaction? transaction;

  @override
  State<TransactionPage> createState() => _TransactionPageState();
}

class _TransactionPageState extends State<TransactionPage> {
  final _form = GlobalKey<FormState>();
  final _categoryField = GlobalKey<FormFieldState<String>>();

  late TransactionType _type;
  late String _currency;
  late DateTime _date;
  late final TextEditingController _amount;
  late final TextEditingController _note;
  String? _categoryId;

  String? _error;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.transaction;
    _type = existing?.type ?? TransactionType.expense;
    _currency = existing?.currency ?? _currencies.first;
    _date = existing?.date ?? _defaultDate();
    _categoryId = existing?.categoryId;
    _note = TextEditingController(text: existing?.note ?? '');
    _amount = TextEditingController(
      text: existing == null
          ? ''
          : MoneyFormat(currencyName: _currency).formatPlain(existing.amount),
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  /// Today, or the first day of the month on screen if that is another month.
  DateTime _defaultDate() {
    final now = DateTime.now();
    final month = widget.ledger.month;
    return now.year == month.year && now.month == month.month
        ? DateTime.utc(now.year, now.month, now.day)
        : month;
  }

  void _changeType(TransactionType type) {
    _categoryField.currentState!.didChange(null);
    setState(() => _type = type);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(DateTime.now().year + 1, 12, 31),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _date = DateTime.utc(picked.year, picked.month, picked.day);
    });
  }

  Future<void> _addCategory() async {
    final name = await askCategoryName(
      context,
      title: 'New ${_type.name} category',
    );
    if (name == null || !mounted) return;
    await _run(() async {
      final created = await widget.ledger.saveCategory(
        CategoryDraft(name: name, type: _type),
      );
      // Missing if the reload after creating it failed.
      if (mounted && widget.ledger.categoryById(created.id) != null) {
        _categoryField.currentState!.didChange(created.id);
      }
    });
  }

  Future<void> _save() async {
    if (_isBusy || !_form.currentState!.validate()) return;
    final note = _note.text.trim();
    await _run(() async {
      await widget.ledger.saveTransaction(
        TransactionDraft(
          type: _type,
          amount: MoneyFormat(currencyName: _currency).parse(_amount.text)!,
          currency: _currency,
          categoryId: _categoryId!,
          date: _date,
          note: note.isEmpty ? null : note,
        ),
        id: widget.transaction?.id,
      );
      if (mounted) Navigator.pop(context);
    });
  }

  Future<void> _delete(Transaction transaction) async {
    if (!await confirmDelete(context, 'this transaction') || !mounted) return;
    await _run(() async {
      await widget.ledger.deleteTransaction(transaction.id);
      if (mounted) Navigator.pop(context);
    });
  }

  /// Blocks the form while [action] runs and shows its error.
  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _isBusy = true;
      _error = null;
    });
    try {
      await action();
    } on Exception catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  String? _validateAmount(String? value) {
    final money = MoneyFormat(currencyName: _currency);
    final amount = money.parse(value ?? '');
    if (amount != null && amount > 0) return null;
    return 'Enter an amount like ${money.formatPlain(4599)}';
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.transaction;
    return Scaffold(
      appBar: AppBar(
        title: Text(existing == null ? 'New transaction' : 'Edit transaction'),
        actions: [
          if (existing != null)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: _isBusy ? null : () => _delete(existing),
            ),
        ],
      ),
      body: PageBody(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SegmentedButton<TransactionType>(
                segments: const [
                  ButtonSegment(
                    value: TransactionType.expense,
                    label: Text('Expense'),
                  ),
                  ButtonSegment(
                    value: TransactionType.income,
                    label: Text('Income'),
                  ),
                ],
                selected: {_type},
                onSelectionChanged: (selected) => _changeType(selected.single),
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _amount,
                      autofocus: existing == null,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(labelText: 'Amount'),
                      validator: _validateAmount,
                      onFieldSubmitted: (_) => _save(),
                    ),
                  ),
                  const SizedBox(width: 16),
                  SizedBox(
                    width: 112,
                    child: DropdownButtonFormField<String>(
                      initialValue: _currency,
                      decoration: const InputDecoration(labelText: 'Currency'),
                      items: [
                        for (final code in {..._currencies, _currency})
                          DropdownMenuItem(value: code, child: Text(code)),
                      ],
                      onChanged: (code) => setState(() => _currency = code!),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ListenableBuilder(
                listenable: widget.ledger,
                builder: (context, _) => DropdownButtonFormField<String>(
                  key: _categoryField,
                  initialValue: _categoryId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Category',
                    suffixIcon: IconButton(
                      tooltip: 'New category',
                      icon: const Icon(Icons.add),
                      onPressed: _isBusy ? null : _addCategory,
                    ),
                  ),
                  items: [
                    for (final category in widget.ledger.categories)
                      if (category.type == _type)
                        DropdownMenuItem(
                          value: category.id,
                          child: Text(category.name),
                        ),
                  ],
                  validator: (id) => id == null ? 'Choose a category' : null,
                  onChanged: (id) => _categoryId = id,
                ),
              ),
              const SizedBox(height: 16),
              InkWell(
                onTap: _pickDate,
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Date',
                    suffixIcon: Icon(Icons.calendar_today_outlined),
                  ),
                  child: Text(DateFormat('EEEE, d MMMM y').format(_date)),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _note,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Note'),
                onFieldSubmitted: (_) => _save(),
              ),
              const SizedBox(height: 24),
              if (_error case final error?) ErrorText(error),
              FilledButton(
                onPressed: _isBusy ? null : _save,
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
