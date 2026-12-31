import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import 'describe_error.dart';
import 'device.dart';
import 'dialogs.dart';
import 'filter_sheet.dart';
import 'ledger.dart';
import 'page_body.dart';
import 'theme.dart';
import 'transaction_sheet.dart';
import 'updater.dart';

/// The summary and the bars are in this currency. Amounts in others are shown
/// next to it, never converted.
const mainCurrency = 'PLN';

class MonthPage extends StatelessWidget {
  const MonthPage({
    required this.ledger,
    required this.updater,
    required this.openSettings,
    super.key,
  });

  final Ledger ledger;
  final Updater updater;
  final void Function(BuildContext context) openSettings;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageBody(
      child: Column(
        children: [
          Expanded(
            child: ListenableBuilder(
              listenable: ledger,
              builder: (context, _) => CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(child: _header(context)),
                  if (ledger.transactions.isNotEmpty) ...[
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      sliver: SliverList.list(
                        children: [
                          _Summary(
                            ledger.transactions,
                            isFiltered: ledger.isFiltered,
                          ),
                          const SizedBox(height: 20),
                          _CategoryTotals(ledger),
                        ],
                      ),
                    ),
                    SliverToBoxAdapter(child: _UpdateNotice(updater)),
                    SliverToBoxAdapter(child: _Notice(ledger)),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                      sliver: _TransactionList(ledger),
                    ),
                  ] else ...[
                    SliverToBoxAdapter(child: _UpdateNotice(updater)),
                    SliverToBoxAdapter(child: _Notice(ledger)),
                    if (!ledger.isSyncing)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Text(
                            ledger.isFiltered
                                ? 'No matching transactions'
                                : 'No transactions this month',
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
              icon: const Icon(Icons.add, size: 22),
              label: const Text('Add transaction'),
              onPressed: () => showTransactionSheet(context, ledger),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _header(BuildContext context) {
    final Ledger(:from, :to, :previousMonth, :nextMonth) = ledger;
    final colors = BurnRateColors.of(context);
    // Long dates get smaller on a narrow phone, instead of being cut off.
    final title = Flexible(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          describeDates(from, to),
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                if (ledger.isMonth) ...[
                  IconButton(
                    tooltip: 'Previous month',
                    icon: const Icon(Icons.chevron_left),
                    onPressed: previousMonth == null
                        ? null
                        : () => ledger.showMonth(previousMonth),
                  ),
                  title,
                  IconButton(
                    tooltip: 'Next month',
                    icon: const Icon(Icons.chevron_right),
                    onPressed: nextMonth == null
                        ? null
                        : () => ledger.showMonth(nextMonth),
                  ),
                ] else ...[
                  const SizedBox(width: 12),
                  title,
                ],
              ],
            ),
          ),
          IconButton(
            tooltip: 'Filter',
            isSelected: ledger.isFiltered,
            style: ledger.isFiltered
                ? IconButton.styleFrom(
                    backgroundColor: colors.accent,
                    foregroundColor: colors.onAccent,
                  )
                : null,
            icon: const Icon(Icons.filter_list),
            onPressed: () => showFilterSheet(context, ledger),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => openSettings(context),
          ),
        ],
      ),
    );
  }
}

/// What is spent of what was earned
class _Summary extends StatelessWidget {
  const _Summary(this.transactions, {required this.isFiltered});

  final List<Transaction> transactions;

  /// Whether some transactions are left out. Then comparing with what was
  /// earned only makes sense if there are both.
  final bool isFiltered;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = BurnRateColors.of(context);
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);

    var spent = 0;
    var earned = 0;
    final others = <String>[];
    for (final summary in monthlySummaries(transactions)) {
      if (summary.currency == mainCurrency) {
        spent = summary.spent;
        earned = summary.earned;
      } else {
        final money = MoneyFormat(currencyName: summary.currency);
        others.add(
          [
            if (summary.spent > 0) 'spent ${money.format(summary.spent)}',
            if (summary.earned > 0) 'earned ${money.format(summary.earned)}',
          ].join(', '),
        );
      }
    }
    final money = MoneyFormat(currencyName: mainCurrency);
    final left = earned - spent;
    final onlyEarned = isFiltered && spent == 0 && earned > 0;
    final share = spent >= earned ? 1.0 : spent / earned;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(onlyEarned ? 'Earned' : 'Spent', style: muted),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            money.format(onlyEarned ? earned : spent),
            style: theme.textTheme.displayMedium!.copyWith(
              color: theme.colorScheme.onSurface,
            ),
          ),
        ),
        if (!isFiltered || spent > 0 && earned > 0) ...[
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: Container(
              height: 14,
              color: colors.track,
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: spent == 0 ? 0 : share,
                heightFactor: 1,
                child: ColoredBox(color: colors.bar),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              children: [
                Text(
                  'of ${money.format(earned)} earned',
                  style: muted.copyWith(fontFeatures: amountFeatures),
                ),
                Text(
                  left < 0
                      ? '${money.format(-left)} over'
                      : '${money.format(left)} left',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontFeatures: amountFeatures,
                  ),
                ),
              ],
            ),
          ),
        ],
        for (final other in others)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('Also $other', style: muted),
          ),
      ],
    );
  }
}

/// What was spent per category, largest first
class _CategoryTotals extends StatelessWidget {
  const _CategoryTotals(this.ledger);

  final Ledger ledger;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = BurnRateColors.of(context);

    final main = <String, int>{};
    final others = <String, List<String>>{};
    for (final total in totalsByCategory(
      ledger.transactions.where((t) => t.type == TransactionType.expense),
    )) {
      if (total.currency == mainCurrency) {
        main[total.categoryId] = total.total;
      } else {
        (others[total.categoryId] ??= []).add(
          MoneyFormat(currencyName: total.currency).format(total.total),
        );
      }
    }
    if (main.isEmpty && others.isEmpty) return const Divider();

    final money = MoneyFormat(currencyName: mainCurrency);
    final largest = main.values.firstOrNull ?? 0;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.symmetric(
          horizontal: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          spacing: 10,
          children: [
            for (final id in {...main.keys, ...others.keys})
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 5,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          ledger.categoryById(id)?.name ?? 'Unknown category',
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: [
                                ...?others[id],
                                if (main[id] != null && others[id] != null) '',
                              ].join(' + '),
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                            if (main[id] case final total?)
                              TextSpan(text: money.format(total)),
                          ],
                        ),
                        style: const TextStyle(fontFeatures: amountFeatures),
                      ),
                    ],
                  ),
                  if (main[id] case final total?)
                    FractionallySizedBox(
                      widthFactor: total / largest,
                      child: Container(
                        height: 4,
                        decoration: BoxDecoration(
                          color: colors.mark,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Tells about a failed sync, if there is something to know or to do.
class _Notice extends StatelessWidget {
  const _Notice(this.ledger);

  final Ledger ledger;

  @override
  Widget build(BuildContext context) {
    final waiting = ledger.pendingIds.length;
    final (text, action) = switch (ledger.syncError) {
      OtherDatabaseException() => (
        describeError(const OtherDatabaseException()),
        TextButton(
          onPressed: () => chooseDatabase(context, ledger),
          child: const Text('Decide'),
        ),
      ),
      ApiConnectionException() when waiting > 0 => (
        'Server not reachable. ${waiting == 1 ? '1 entry waits' : '$waiting entries wait'} '
            'on this $deviceName and ${waiting == 1 ? 'syncs by itself' : 'sync by themselves'}.',
        null,
      ),
      null || ApiConnectionException() => switch (ledger.problem) {
        null => (null, null),
        final problem => (
          problem,
          IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close),
            onPressed: ledger.dismissProblem,
          ),
        ),
      },
      final error => (describeError(error), null),
    };
    if (text == null) return const SizedBox(height: 16);
    final colors = BurnRateColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: _Banner(
        background: colors.warning,
        foreground: colors.onWarning,
        icon: Icons.cloud_off_outlined,
        text: text,
        action: action,
      ),
    );
  }
}

/// Offers a newer version of the app.
class _UpdateNotice extends StatelessWidget {
  const _UpdateNotice(this.updater);

  final Updater updater;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: updater,
    builder: (context, _) {
      final release = updater.available;
      if (release == null) return const SizedBox.shrink();
      return _Banner(
        background: BurnRateColors.of(context).key,
        foreground: Theme.of(context).colorScheme.onSurface,
        icon: Icons.download_outlined,
        text: describeUpdate(updater),
        action: updater.progress == null
            ? TextButton(
                onPressed: updater.install,
                child: Text(updater.canInstall ? 'Update' : 'Download'),
              )
            : null,
      );
    },
  );
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.background,
    required this.foreground,
    required this.icon,
    required this.text,
    required this.action,
  });

  final Color background;
  final Color foreground;
  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(20, 20, 20, 0),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(12),
    ),
    child: IconTheme(
      data: IconThemeData(color: foreground),
      child: Row(
        spacing: 12,
        children: [
          Icon(icon, size: 22),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 15, color: foreground),
            ),
          ),
          ?action,
        ],
      ),
    ),
  );
}

class _TransactionList extends StatelessWidget {
  const _TransactionList(this.ledger);

  final Ledger ledger;

  @override
  Widget build(BuildContext context) {
    final transactions = ledger.transactions;
    return SliverList.builder(
      itemCount: transactions.length,
      itemBuilder: (context, index) {
        final transaction = transactions[index];
        final row = _TransactionRow(
          transaction: transaction,
          category: ledger.categoryById(transaction.categoryId),
          isWaiting:
              ledger.pendingIds.contains(transaction.id) && !ledger.isSyncing,
          onTap: () => showTransactionSheet(context, ledger, transaction),
        );
        if (index > 0 && transactions[index - 1].date == transaction.date) {
          return row;
        }
        return Padding(
          padding: EdgeInsets.only(top: index == 0 ? 0 : 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [GroupTitle(_day(transaction.date)), row],
          ),
        );
      },
    );
  }

  String _day(DateTime date) {
    if (isToday(date)) return 'Today';
    return DateFormat(
      ledger.isMonth
          ? 'EEEE d'
          : ledger.from.year == ledger.to.year
          ? 'EEEE d MMMM'
          : 'EEEE d MMMM y',
    ).format(date);
  }
}

class _TransactionRow extends StatelessWidget {
  const _TransactionRow({
    required this.transaction,
    required this.category,
    required this.isWaiting,
    required this.onTap,
  });

  final Transaction transaction;
  final Category? category;

  /// Not on the server yet
  final bool isWaiting;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final amount = MoneyFormat(currencyName: transaction.currency)
        .format(transaction.amount);
    // Expenses are the normal case, so only income is marked.
    final isIncome = transaction.type == TransactionType.income;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    category?.name ?? 'Unknown category',
                    style: theme.textTheme.titleMedium,
                  ),
                  if (transaction.note case final note?)
                    Text(
                      note,
                      style: theme.textTheme.bodySmall!.copyWith(color: muted),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (isWaiting) ...[
              Icon(
                Icons.schedule,
                size: 16,
                color: muted,
                semanticLabel: 'Waiting to sync',
              ),
              const SizedBox(width: 8),
            ],
            Text(
              isIncome ? '+$amount' : amount,
              style: theme.textTheme.titleMedium!.copyWith(
                color: isIncome ? BurnRateColors.of(context).income : null,
                fontFeatures: amountFeatures,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
