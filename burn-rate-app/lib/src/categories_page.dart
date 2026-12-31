import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:material_ui/material_ui.dart';

import 'describe_error.dart';
import 'dialogs.dart';
import 'ledger.dart';
import 'page_body.dart';

class CategoriesPage extends StatefulWidget {
  const CategoriesPage({required this.ledger, super.key});

  final Ledger ledger;

  @override
  State<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends State<CategoriesPage> {
  Future<void> _add(TransactionType type) async {
    final name = await askCategoryName(
      context,
      title: 'New ${type.name} category',
    );
    if (name == null) return;
    await _run(
      () => widget.ledger.saveCategory(CategoryDraft(name: name, type: type)),
    );
  }

  Future<void> _rename(Category category) async {
    final name = await askCategoryName(
      context,
      title: 'Rename category',
      initial: category.name,
    );
    if (name == null || name == category.name) return;
    await _run(
      () => widget.ledger.saveCategory(
        CategoryDraft(name: name, type: category.type),
        id: category.id,
      ),
    );
  }

  Future<void> _delete(Category category) async {
    if (!await confirmDelete(context, "'${category.name}'")) return;
    await _run(() => widget.ledger.deleteCategory(category.id));
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } on Exception catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(describeError(e))));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Categories')),
    body: PageBody(
      child: ListenableBuilder(
        listenable: widget.ledger,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final (type, title) in const [
              (TransactionType.expense, 'Expenses'),
              (TransactionType.income, 'Income'),
            ]) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: 'New ${type.name} category',
                    icon: const Icon(Icons.add),
                    onPressed: () => _add(type),
                  ),
                ],
              ),
              for (final category in widget.ledger.categories)
                if (category.type == type)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(category.name),
                    onTap: () => _rename(category),
                    trailing: IconButton(
                      tooltip: 'Delete ${category.name}',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _delete(category),
                    ),
                  ),
              const SizedBox(height: 16),
            ],
          ],
        ),
      ),
    ),
  );
}
