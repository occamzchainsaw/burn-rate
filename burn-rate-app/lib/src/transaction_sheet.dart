import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import 'device.dart';
import 'dialogs.dart';
import 'ledger.dart';
import 'theme.dart';

const _currencies = [
  'PLN', 'EUR', 'USD', 'GBP', 'CHF', 'CZK', 'DKK', 'HUF', 'JPY', 'NOK', //
  'RON', 'SEK', 'TRY', 'UAH',
];

const _maxWidth = 480.0;

/// Adds a transaction, or edits [transaction], in a sheet over the page.
Future<void> showTransactionSheet(
  BuildContext context,
  Ledger ledger, [
  Transaction? transaction,
]) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
  clipBehavior: Clip.antiAlias,
  constraints: const BoxConstraints(maxWidth: _maxWidth),
  builder: (context) => TransactionSheet(
    ledger: ledger,
    transaction: transaction,
    onClose: ([_]) => Navigator.pop(context),
  ),
);

class TransactionSheet extends StatefulWidget {
  const TransactionSheet({
    required this.ledger,
    required this.onClose,
    this.transaction,
    super.key,
  });

  final Ledger ledger;

  /// The transaction to edit, or null for a new one
  final Transaction? transaction;

  /// Called when done, with a text about what was saved if something was
  final void Function([String? saved]) onClose;

  @override
  State<TransactionSheet> createState() => _TransactionSheetState();
}

class _TransactionSheetState extends State<TransactionSheet> {
  late TransactionType _type;
  late String _currency;
  late DateTime _date;
  late final TextEditingController _note;
  final _noteFocus = FocusNode();
  String? _categoryId;

  /// The amount as typed, with a comma
  late String _amount;

  MoneyFormat get _money => MoneyFormat(currencyName: _currency);

  @override
  void initState() {
    super.initState();
    final existing = widget.transaction;
    _type = existing?.type ?? TransactionType.expense;
    _currency = existing?.currency ?? _currencies.first;
    _date = existing?.date ?? today();
    _categoryId = existing?.categoryId;
    _note = TextEditingController(text: existing?.note ?? '');
    _amount = existing == null ? '' : _money.formatPlain(existing.amount);
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _note.dispose();
    _noteFocus.dispose();
    super.dispose();
  }

  void _press(String key) {
    final decimals = _money.decimalDigits;
    final parts = _amount.split(',');
    setState(() {
      switch (key) {
        case ',':
          if (parts.length == 1 && decimals > 0) {
            _amount = '${_amount.isEmpty ? '0' : _amount},';
          }
        case _ when parts.length == 2:
          if (parts[1].length < decimals) _amount += key;
        case _ when _amount == '0':
          _amount = key;
        case _ when _amount.length < 9:
          _amount += key;
      }
    });
  }

  void _deleteDigit() {
    if (_amount.isEmpty) return;
    setState(() => _amount = _amount.substring(0, _amount.length - 1));
  }

  /// A computer's keyboard works like the number pad, whatever has the focus.
  /// Only the note, and a dialog on top, get the keys themselves.
  bool _onKey(KeyEvent event) {
    if (event is KeyUpEvent ||
        _noteFocus.hasFocus ||
        ModalRoute.isCurrentOf(context) == false) {
      return false;
    }
    final character = event.character;
    if (character != null && RegExp(r'^[0-9]$').hasMatch(character)) {
      _press(character);
    } else if (character == ',' || character == '.') {
      _press(',');
    } else if (event.logicalKey == LogicalKeyboardKey.backspace) {
      _deleteDigit();
    } else {
      return false;
    }
    return true;
  }

  void _setCurrency(String code) => setState(() {
    _currency = code;
    // Yen, for example, have no decimals.
    final [whole, ...fraction] = _amount.split(',');
    final decimals = _money.decimalDigits;
    if (fraction.isNotEmpty) {
      _amount = decimals == 0
          ? whole
          : '$whole,${fraction.single.characters.take(decimals)}';
    }
  });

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
    final created = await addCategory(context, widget.ledger, _type);
    if (created != null && mounted) setState(() => _categoryId = created.id);
  }

  /// In minor units, or null while it can't be saved
  int? get _minorUnits {
    final digits = _amount.endsWith(',')
        ? _amount.substring(0, _amount.length - 1)
        : _amount;
    final amount = _money.parse(digits);
    return amount == null || amount == 0 ? null : amount;
  }

  void _save(int amount, Category category) {
    final note = _note.text.trim();
    widget.ledger.saveTransaction(
      TransactionDraft(
        type: _type,
        amount: amount,
        currency: _currency,
        categoryId: category.id,
        date: _date,
        note: note.isEmpty ? null : note,
      ),
      id: widget.transaction?.id,
    );
    widget.onClose(
      'Saved ${_money.formatPlain(amount)} $_currency, ${category.name}',
    );
  }

  Future<void> _delete(Transaction transaction) async {
    if (!await confirmDelete(context, 'this transaction') || !mounted) return;
    widget.ledger.deleteTransaction(transaction.id);
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final gestureBar = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: ListenableBuilder(
        listenable: widget.ledger,
        builder: (context, _) {
          // A sync can delete it.
          final category = switch (_categoryId) {
            null => null,
            final id => widget.ledger.categoryById(id),
          };
          final amount = _minorUnits;
          return SingleChildScrollView(
            padding: EdgeInsets.only(top: 16, bottom: 24 + gestureBar),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 14,
              children: [
                Padding(
                  // The X itself is in line with what is below it.
                  padding: const EdgeInsets.only(left: 20, right: 8),
                  child: _topRow(),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 14,
                    children: [
                      _amountRow(),
                      _categoryChips(),
                      _dateAndNote(),
                      // The note's keyboard needs the room.
                      if (keyboard == 0)
                        _NumberPad(onPress: _press, onDelete: _deleteDigit),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(56),
                        ),
                        onPressed: amount == null || category == null
                            ? null
                            : () => _save(amount, category),
                        child: const Text('Save'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _topRow() => Row(
    children: [
      _TypeSwitch(
        value: _type,
        onChanged: (type) => setState(() {
          _type = type;
          _categoryId = null;
        }),
      ),
      const Spacer(),
      if (widget.transaction case final existing?)
        IconButton(
          tooltip: 'Delete',
          icon: const Icon(Icons.delete_outline),
          onPressed: () => _delete(existing),
        ),
      IconButton(
        tooltip: 'Close',
        icon: const Icon(Icons.close),
        onPressed: widget.onClose,
      ),
    ],
  );

  Widget _amountRow() {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              // The 0 is only there until something is typed.
              textDirection: _amount.isEmpty ? TextDirection.rtl : null,
              children: [
                Text(
                  _amount.isEmpty ? '0' : _amount,
                  semanticsLabel: 'Amount ${_amount.isEmpty ? '0' : _amount}',
                  style: theme.textTheme.displayMedium!.copyWith(
                    fontSize: 48,
                    color: _amount.isEmpty
                        ? theme.colorScheme.onSurfaceVariant
                        : theme.colorScheme.onSurface,
                  ),
                ),
                if (!isAndroid) _Cursor(_noteFocus),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        PopupMenuButton<String>(
          tooltip: 'Currency',
          initialValue: _currency,
          onSelected: _setCurrency,
          itemBuilder: (_) => [
            for (final code in {..._currencies, _currency})
              PopupMenuItem(value: code, child: Text(code)),
          ],
          child: _Box(
            height: 48,
            child: Text(
              _currency,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }

  Widget _categoryChips() => ConstrainedBox(
    // Two rows, so the keys below stay put. More than four rows scroll.
    constraints: const BoxConstraints(minHeight: 96, maxHeight: 200),
    child: SingleChildScrollView(
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final category in widget.ledger.categoriesByUse(_type))
            _CategoryChip(
              name: category.name,
              isSelected: category.id == _categoryId,
              onTap: () => setState(() => _categoryId = category.id),
            ),
          Tooltip(
            message: 'New category',
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _addCategory,
              child: CustomPaint(
                painter: _DashedBorder(Theme.of(context).colorScheme.outline),
                child: const SizedBox.square(
                  dimension: 44,
                  child: Icon(Icons.add, size: 20),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _dateAndNote() => Row(
    children: [
      Tooltip(
        message: 'Date',
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: _pickDate,
          child: _Box(
            height: 48,
            child: Text(
              isToday(_date) ? 'Today' : DateFormat('E d MMM').format(_date),
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: TextField(
          controller: _note,
          focusNode: _noteFocus,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Note'),
        ),
      ),
    ],
  );
}

class _TypeSwitch extends StatelessWidget {
  const _TypeSwitch({required this.value, required this.onChanged});

  final TransactionType value;
  final ValueChanged<TransactionType> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: BurnRateColors.of(context).track,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (final (type, label) in const [
            (TransactionType.expense, 'Expense'),
            (TransactionType.income, 'Income'),
          ])
            Semantics(
              selected: type == value,
              button: true,
              child: Material(
                color: type == value
                    ? scheme.surfaceContainerLowest
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
                child: InkWell(
                  borderRadius: BorderRadius.circular(9),
                  onTap: type == value ? null : () => onChanged(type),
                  child: SizedBox(
                    width: 104,
                    height: 44,
                    child: Center(
                      child: Text(
                        label,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.name,
    required this.isSelected,
    required this.onTap,
  });

  final String name;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = BurnRateColors.of(context);
    return Semantics(
      selected: isSelected,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: _Box(
          height: 44,
          color: isSelected ? colors.accent : null,
          child: Text(
            name,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w500,
              color: isSelected ? colors.onAccent : null,
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows on a computer that the amount can be typed, while the note doesn't have
/// the keyboard.
class _Cursor extends StatelessWidget {
  const _Cursor(this.noteFocus);

  final FocusNode noteFocus;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: noteFocus,
    builder: (context, _) => Container(
      width: 2,
      height: 44,
      margin: const EdgeInsets.symmetric(horizontal: 2),
      color: noteFocus.hasFocus ? null : BurnRateColors.of(context).mark,
    ),
  );
}

/// A bordered box as wide as its child
class _Box extends StatelessWidget {
  const _Box({required this.height, required this.child, this.color});

  final double height;
  final Widget child;

  /// Fills the box instead of the border
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Ink(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: color ?? scheme.surfaceContainerLowest,
        border: Border.all(color: color ?? scheme.outline),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Align(widthFactor: 1, child: child),
    );
  }
}

class _DashedBorder extends CustomPainter {
  const _DashedBorder(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke;
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.5),
          const Radius.circular(12),
        ),
      );
    for (final line in outline.computeMetrics()) {
      for (var at = 0.0; at < line.length; at += 6) {
        canvas.drawPath(line.extractPath(at, at + 3), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder oldDelegate) => color != oldDelegate.color;
}

class _NumberPad extends StatelessWidget {
  const _NumberPad({required this.onPress, required this.onDelete});

  final void Function(String key) onPress;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 6,
    children: [
      for (final row in const [
        ['1', '2', '3'],
        ['4', '5', '6'],
        ['7', '8', '9'],
        [',', '0', '⌫'],
      ])
        Row(
          spacing: 6,
          children: [
            for (final key in row)
              Expanded(
                child: Material(
                  color: BurnRateColors.of(context).key,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: key == '⌫' ? onDelete : () => onPress(key),
                    child: SizedBox(
                      height: 52,
                      child: Center(
                        child: key == '⌫'
                            ? const Icon(
                                Icons.backspace_outlined,
                                semanticLabel: 'Delete digit',
                              )
                            : Text(
                                key,
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
    ],
  );
}

/// The sheet on its own, for the pop-up over other apps
class QuickAddPage extends StatelessWidget {
  const QuickAddPage({required this.ledger, required this.onClose, super.key});

  final Ledger ledger;
  final void Function([String? saved]) onClose;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    resizeToAvoidBottomInset: false,
    body: AnnotatedRegion(
      value: systemBars(context, icons: Brightness.light),
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: onClose,
              child: const ColoredBox(color: Colors.black54),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _maxWidth),
                child: Material(
                  color: Theme.of(context).colorScheme.surface,
                  clipBehavior: Clip.antiAlias,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(24),
                  ),
                  child: TransactionSheet(ledger: ledger, onClose: onClose),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
