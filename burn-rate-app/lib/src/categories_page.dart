import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:material_ui/material_ui.dart';

import 'dialogs.dart';
import 'ledger.dart';
import 'page_body.dart';

class CategoriesPage extends StatelessWidget {
  const CategoriesPage({required this.ledger, super.key});

  final Ledger ledger;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageBody(
      child: Column(
        children: [
          const PageTitle('Categories'),
          Expanded(
            child: ListenableBuilder(
              listenable: ledger,
              builder: (context, _) => ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                children: [
                  ..._group(context, TransactionType.expense, 'Expenses'),
                  const SizedBox(height: 24),
                  ..._group(context, TransactionType.income, 'Income'),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );

  List<Widget> _group(
    BuildContext context,
    TransactionType type,
    String title,
  ) {
    final theme = Theme.of(context);
    return [
      GroupTitle(title),
      const SizedBox(height: 6),
      for (final category in ledger.categories)
        if (category.type == type) ...[
          InkWell(
            onTap: () => editCategory(context, ledger, category),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      category.name,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Icon(
                    Icons.edit_outlined,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant,
                    semanticLabel: 'Edit',
                  ),
                ],
              ),
            ),
          ),
          const Divider(),
        ],
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: const Size(0, 52),
          ),
          icon: const Icon(Icons.add, size: 20),
          label: Text('New ${type.name} category'),
          onPressed: () => addCategory(context, ledger, type),
        ),
      ),
    ];
  }
}
