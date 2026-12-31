import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import 'device.dart';
import 'ledger.dart';
import 'page_body.dart';
import 'theme.dart';

/// Lets the user choose which transactions are shown.
Future<void> showFilterSheet(BuildContext context, Ledger ledger) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      clipBehavior: Clip.antiAlias,
      constraints: const BoxConstraints(maxWidth: 480),
      builder: (context) => _FilterSheet(ledger),
    );

class _FilterSheet extends StatefulWidget {
  const _FilterSheet(this.ledger);

  final Ledger ledger;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late DateTime _from = widget.ledger.from;
  late DateTime _to = widget.ledger.to;
  late final _categoryIds = {...widget.ledger.categoryIds};

  Future<void> _chooseDates() async {
    final (:first, :last) = widget.ledger.allDates;
    final foreground = Theme.of(context).colorScheme.onSurface;
    final picked = await showDateRangePicker(
      context: context,
      // A sync may have taken away the transactions around the chosen dates.
      firstDate: _from.isBefore(first) ? _from : first,
      lastDate: _to.isAfter(last) ? _to : last,
      initialDateRange: DateTimeRange(start: _from, end: _to),
      currentDate: today(),
      saveText: 'OK',
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          datePickerTheme: DatePickerThemeData(
            // The default grey makes OK look disabled.
            rangePickerHeaderForegroundColor: foreground,
          ),
        ),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    final DateTimeRange(:start, :end) = picked;
    setState(() {
      _from = DateTime.utc(start.year, start.month, start.day);
      _to = DateTime.utc(end.year, end.month, end.day);
    });
  }

  void _show() {
    Navigator.pop(context);
    widget.ledger.filter(from: _from, to: _to, categoryIds: _categoryIds);
  }

  void _clear() {
    Navigator.pop(context);
    widget.ledger.clearFilter();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 0),
          child: Row(
            children: [
              Expanded(
                child: Text('Filter', style: theme.textTheme.titleLarge),
              ),
              TextButton(onPressed: _clear, child: const Text('Clear')),
            ],
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const GroupTitle('Dates'),
                const SizedBox(height: 8),
                _Choice(
                  isWide: true,
                  onTap: _chooseDates,
                  child: Row(
                    children: [
                      Expanded(child: Text(describeDates(_from, _to))),
                      const Icon(Icons.calendar_today_outlined, size: 20),
                    ],
                  ),
                ),
                for (final (type, title) in [
                  (TransactionType.expense, 'Expense categories'),
                  (TransactionType.income, 'Income categories'),
                ])
                  if (widget.ledger.categoriesByUse(type) case final categories
                      when categories.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    GroupTitle(title),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final category in categories)
                          _Choice(
                            isSelected: _categoryIds.contains(category.id),
                            onTap: () => setState(() {
                              if (!_categoryIds.remove(category.id)) {
                                _categoryIds.add(category.id);
                              }
                            }),
                            child: Text(
                              category.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                    ),
                  ],
              ],
            ),
          ),
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            onPressed: _show,
            child: const Text('Show'),
          ),
        ),
      ],
    );
  }
}

/// A bordered box that can be tapped, filled while it is selected
class _Choice extends StatelessWidget {
  const _Choice({
    required this.onTap,
    required this.child,
    this.isSelected = false,
    this.isWide = false,
  });

  final VoidCallback onTap;
  final Widget child;
  final bool isSelected;
  final bool isWide;

  @override
  Widget build(BuildContext context) {
    final colors = BurnRateColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      selected: isSelected,
      button: true,
      child: Material(
        color: isSelected ? colors.accent : scheme.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: isSelected ? colors.accent : scheme.outline),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: isWide ? Alignment.centerLeft : null,
            child: DefaultTextStyle.merge(
              style: TextStyle(
                fontWeight: FontWeight.w500,
                color: isSelected ? colors.onAccent : null,
              ),
              child: isWide ? child : Align(widthFactor: 1, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// A whole month by its name, other dates from the first to the last day
String describeDates(DateTime from, DateTime to) {
  if (from.day == 1 && to == DateTime.utc(from.year, from.month + 1, 0)) {
    return DateFormat.yMMMM().format(from);
  }
  if (from == to) return DateFormat('d MMMM y').format(from);
  final start = DateFormat(
    from.year != to.year
        ? 'd MMM y'
        : from.month != to.month
        ? 'd MMM'
        : 'd',
  ).format(from);
  return '$start – ${DateFormat('d MMM y').format(to)}';
}
