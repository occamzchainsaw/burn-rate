import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:material_ui/material_ui.dart';

import 'ledger.dart';

Future<bool> confirmDelete(BuildContext context, String what) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete $what?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    ) ??
    false;

/// Lets the user decide which side to keep after an [OtherDatabaseException].
Future<void> chooseDatabase(BuildContext context, Ledger ledger) => showDialog(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('Which data do you want to keep?'),
    content: const Text(
      'The server has other or older data than at the last sync.\n\n'
      "Upload sends everything from this device to the server. The server's "
      'other data stays.\n\n'
      'Replace deletes everything on this device and takes over what the '
      'server has.',
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Not now'),
      ),
      TextButton(
        onPressed: () {
          Navigator.pop(context);
          ledger.useServerData();
        },
        child: const Text('Replace'),
      ),
      FilledButton(
        onPressed: () {
          Navigator.pop(context);
          ledger.uploadEverything();
        },
        child: const Text('Upload'),
      ),
    ],
  ),
);

/// Asks for the name of a new category and saves it. Returns null if
/// cancelled.
Future<Category?> addCategory(
  BuildContext context,
  Ledger ledger,
  TransactionType type,
) => showDialog<Category>(
  context: context,
  builder: (_) => _CategoryDialog(ledger: ledger, type: type),
);

/// Renames or deletes [category].
Future<void> editCategory(
  BuildContext context,
  Ledger ledger,
  Category category,
) => showDialog<Category>(
  context: context,
  builder: (_) =>
      _CategoryDialog(ledger: ledger, type: category.type, category: category),
);

class _CategoryDialog extends StatefulWidget {
  const _CategoryDialog({
    required this.ledger,
    required this.type,
    this.category,
  });

  final Ledger ledger;
  final TransactionType type;

  /// Null for a new one
  final Category? category;

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  late final _name = TextEditingController(text: widget.category?.name ?? '');
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    _run(
      () => widget.ledger.saveCategory(
        CategoryDraft(name: name, type: widget.type),
        id: widget.category?.id,
      ),
    );
  }

  void _run(Category? Function() action) {
    try {
      Navigator.pop(context, action());
    } on StoreException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final category = widget.category;
    return AlertDialog(
      title: Text(
        category == null ? 'New ${widget.type.name} category' : 'Edit category',
      ),
      content: TextField(
        controller: _name,
        autofocus: true,
        maxLength: 50,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          hintText: 'Name',
          counterText: '',
          errorText: _error,
          errorMaxLines: 3,
        ),
        onSubmitted: (_) => _save(),
      ),
      actions: [
        if (category != null)
          TextButton(
            onPressed: () => _run(() {
              widget.ledger.deleteCategory(category.id);
              return null;
            }),
            child: const Text('Delete'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ListenableBuilder(
          listenable: _name,
          builder: (context, _) => FilledButton(
            onPressed: _name.text.trim().isEmpty ? null : _save,
            child: const Text('Save'),
          ),
        ),
      ],
    );
  }
}
