import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import 'categories_page.dart';
import 'describe_error.dart';
import 'ledger.dart';
import 'page_body.dart';
import 'transaction_page.dart';

class MonthPage extends StatelessWidget {
  const MonthPage({
    required this.ledger,
    required this.openSettings,
    super.key,
  });

  final Ledger ledger;
  final void Function(BuildContext context) openSettings;

  void _showMonth(int offset) => ledger.showMonth(
    DateTime.utc(ledger.month.year, ledger.month.month + offset),
  );

  void _openTransaction(BuildContext context, [Transaction? transaction]) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              TransactionPage(ledger: ledger, transaction: transaction),
        ),
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ledger,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Previous month',
          icon: const Icon(Icons.chevron_left),
          onPressed: () => _showMonth(-1),
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            Flexible(
              child: Text(
                DateFormat.yMMM().format(ledger.month),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              tooltip: 'Next month',
              icon: const Icon(Icons.chevron_right),
              onPressed: () => _showMonth(1),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Reload',
            icon: const Icon(Icons.refresh),
            onPressed: ledger.isLoading ? null : ledger.load,
          ),
          IconButton(
            tooltip: 'Categories',
            icon: const Icon(Icons.label_outline),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => CategoriesPage(ledger: ledger),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Server',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => openSettings(context),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: ledger.isLoading
              ? const LinearProgressIndicator()
              : const SizedBox(height: 4),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Add'),
        onPressed: () => _openTransaction(context),
      ),
      body: PageBody(child: _body(context)),
    ),
  );

  Widget _body(BuildContext context) {
    if (ledger.error case final error?) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            ErrorText(describeError(error)),
            OutlinedButton(
              onPressed: ledger.load,
              child: const Text('Try again'),
            ),
          ],
        ),
      );
    }

    final transactions = ledger.transactions;
    if (transactions.isEmpty) {
      return Center(
        child: Text(ledger.isLoading ? '' : 'No transactions this month'),
      );
    }

    final totals = totalsByCategory(transactions);
    return ListView(
      // Room for the button, so it never covers the last amount.
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
      children: [
        for (final summary in monthlySummaries(transactions))
          _SummaryCard(
            summary: summary,
            totals: [
              for (final total in totals)
                if (total.currency == summary.currency) total,
            ],
            ledger: ledger,
          ),
        for (final (index, transaction) in transactions.indexed) ...[
          if (index == 0 || transactions[index - 1].date != transaction.date)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                DateFormat('EEEE, d MMMM').format(transaction.date),
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
          _TransactionTile(
            transaction: transaction,
            category: ledger.categoryById(transaction.categoryId),
            onTap: () => _openTransaction(context, transaction),
          ),
        ],
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.summary,
    required this.totals,
    required this.ledger,
  });

  final MonthSummary summary;
  final List<CategoryTotal> totals;
  final Ledger ledger;

  @override
  Widget build(BuildContext context) {
    final money = MoneyFormat(currencyName: summary.currency);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        shape: const Border(),
        title: Row(
          children: [
            _Figure('Spent', money.format(summary.spent)),
            _Figure('Earned', money.format(summary.earned)),
            _Figure('Difference', money.format(summary.difference)),
          ],
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          for (final type in TransactionType.values)
            for (final total in totals)
              if (ledger.categoryById(total.categoryId) case final category?
                  when category.type == type)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(child: Text(category.name)),
                      Text(_signed(money, type, total.total)),
                    ],
                  ),
                ),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.only(right: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: text.labelMedium),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: text.titleMedium),
            ),
          ],
        ),
      ),
    );
  }
}

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({
    required this.transaction,
    required this.category,
    required this.onTap,
  });

  final Transaction transaction;
  final Category? category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final money = MoneyFormat(currencyName: transaction.currency);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(category?.name ?? 'Unknown category'),
      subtitle: switch (transaction.note) {
        null => null,
        final note => Text(note),
      },
      trailing: Text(
        _signed(money, transaction.type, transaction.amount),
        style: Theme.of(context).textTheme.bodyLarge,
      ),
      onTap: onTap,
    );
  }
}

/// Expenses are the normal case, so only income gets a sign.
String _signed(MoneyFormat money, TransactionType type, int amount) =>
    switch (type) {
      TransactionType.expense => money.format(amount),
      TransactionType.income => '+${money.format(amount)}',
    };
