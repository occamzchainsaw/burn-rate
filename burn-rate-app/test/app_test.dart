import 'package:burn_rate_app/src/app.dart';
import 'package:burn_rate_app/src/connection.dart';
import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import 'fake_server.dart';

/// Amounts are formatted with no-break spaces.
Finder _money(String text) => find.byWidgetPredicate(
  (w) => w is Text && w.data?.replaceAll('\u00A0', ' ') == text,
  description: 'amount "$text"',
);

void main() {
  late FakeServer server;
  late BurnRateClient client;
  final now = DateTime.now();
  final thisMonth = DateTime.utc(now.year, now.month);

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    server = FakeServer();
    client = server.connect(testConnection);
  });

  Future<void> start(WidgetTester tester, {Connection? connection}) async {
    // A phone: 412 x 915 logical pixels.
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      BurnRateApp(
        store: const ConnectionStore(),
        connection: connection,
        createClient: server.connect,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<Category> addCategory(
    String name, [
    TransactionType type = TransactionType.expense,
  ]) => client.categories.create(CategoryDraft(name: name, type: type));

  Future<void> addTransaction(
    Category category,
    int amount, {
    String currency = 'PLN',
    DateTime? date,
    String? note,
  }) => client.transactions.create(
    TransactionDraft(
      type: category.type,
      amount: amount,
      currency: currency,
      categoryId: category.id,
      date: date ?? thisMonth,
      note: note,
    ),
  );

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  testWidgets('first start asks for the server and checks the key', (
    tester,
  ) async {
    await start(tester);

    await tester.enterText(field('Address'), 'server.test');
    await tester.enterText(field('API key'), 'wrong');
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Enter an address like'), findsOneWidget);

    await tester.enterText(field('Address'), 'https://server.test');
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    expect(find.text('The server rejected the API key.'), findsOneWidget);
    expect(await const ConnectionStore().load(), isNull);

    await tester.enterText(field('API key'), testApiKey);
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    expect(find.text('No transactions this month'), findsOneWidget);
    expect((await const ConnectionStore().load())!.apiKey, testApiKey);
  });

  testWidgets('adds a transaction together with its category', (tester) async {
    await start(tester, connection: testConnection);

    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter an amount like 45,99'), findsOneWidget);
    expect(find.text('Choose a category'), findsOneWidget);

    await tester.enterText(field('Amount'), '45,99');
    await tester.tap(find.byTooltip('New category'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Food');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
    await tester.pumpAndSettle();
    await tester.enterText(field('Note'), '  Biedronka ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final saved = (await client.transactions.list()).single;
    expect(saved.amount, 4599);
    expect(saved.currency, 'PLN');
    expect(saved.note, 'Biedronka');
    expect(formatDate(saved.date), formatDate(now));

    expect(find.text('Food'), findsOneWidget);
    expect(find.text('Biedronka'), findsOneWidget);
    expect(_money('45,99 zł'), findsNWidgets(2)); // Spent, and the entry
    expect(_money('-45,99 zł'), findsOneWidget); // Difference
  });

  testWidgets('summarises each currency on its own', (tester) async {
    final food = await addCategory('Food');
    final pay = await addCategory('Pay', TransactionType.income);
    await addTransaction(food, 1000);
    await addTransaction(food, 250);
    await addTransaction(pay, 9000);
    await addTransaction(food, 700, currency: 'EUR');
    await start(tester, connection: testConnection);

    expect(_money('12,50 zł'), findsOneWidget);
    expect(_money('77,50 zł'), findsOneWidget);
    expect(_money('-7,00 €'), findsOneWidget);
    expect(_money('+90,00 zł'), findsOneWidget);

    // The totals per category open below the figures. EUR comes first.
    await tester.tap(find.byType(ExpansionTile).last);
    await tester.pumpAndSettle();
    expect(_money('12,50 zł'), findsNWidgets(2));
    expect(_money('+90,00 zł'), findsNWidgets(2));
  });

  testWidgets('switches months', (tester) async {
    final food = await addCategory('Food');
    final previous = DateTime.utc(now.year, now.month - 1, 15);
    await addTransaction(food, 100, note: 'this month');
    await addTransaction(food, 200, date: previous, note: 'last month');
    await start(tester, connection: testConnection);
    expect(find.text('this month'), findsOneWidget);
    expect(find.text('last month'), findsNothing);

    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.text(DateFormat.yMMM().format(previous)), findsOneWidget);
    expect(find.text('this month'), findsNothing);
    expect(find.text('last month'), findsOneWidget);

    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    expect(find.text('this month'), findsOneWidget);
  });

  testWidgets('edits and deletes a transaction', (tester) async {
    final food = await addCategory('Food');
    final pay = await addCategory('Pay', TransactionType.income);
    await addTransaction(food, 123456, note: 'Typo');
    await start(tester, connection: testConnection);

    await tester.tap(find.text('Typo'));
    await tester.pumpAndSettle();
    expect(find.text('1234,56'), findsOneWidget);

    // An expense category is no choice for income.
    await tester.tap(find.text('Income'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a category'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<String>).last);
    await tester.pumpAndSettle();
    expect(find.text('Food'), findsNothing);
    await tester.tap(find.text('Pay').last);
    await tester.pumpAndSettle();
    await tester.enterText(field('Note'), '');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final edited = (await client.transactions.list()).single;
    expect(edited.type, TransactionType.income);
    expect(edited.categoryId, pay.id);
    expect(edited.amount, 123456);
    expect(edited.note, isNull);

    await tester.tap(find.text('Pay'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('No transactions this month'), findsOneWidget);
    expect(await client.transactions.list(), isEmpty);
  });

  testWidgets('manages categories and shows why the server refuses', (
    tester,
  ) async {
    final food = await addCategory('Food');
    await addCategory('Rent');
    await addTransaction(food, 100);
    await start(tester, connection: testConnection);
    await tester.tap(find.byTooltip('Categories'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Rent'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'food');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      find.text("An expense category named 'Food' already exists"),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Delete Rent'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Rent'), findsNothing);

    ScaffoldMessenger.of(tester.element(find.text('Food'))).clearSnackBars();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete Food'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.textContaining('still exist'), findsOneWidget);
    expect(find.text('Food'), findsOneWidget);
  });

  testWidgets('recovers when the server is reachable again', (tester) async {
    await addTransaction(await addCategory('Food'), 100);
    server.isReachable = false;
    await start(tester, connection: testConnection);
    expect(find.textContaining("Can't reach the server."), findsOneWidget);

    server.isReachable = true;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Food'), findsOneWidget);
  });

  testWidgets('keeps the form when saving fails', (tester) async {
    await addCategory('Food');
    await start(tester, connection: testConnection);
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Amount'), '10');
    await tester.tap(find.byType(DropdownButtonFormField<String>).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Food').last);
    await tester.pumpAndSettle();

    server.isReachable = false;
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining("Can't reach the server."), findsOneWidget);
    expect(find.text('10'), findsOneWidget);
  });

  testWidgets('changes the server from the settings', (tester) async {
    await start(tester, connection: testConnection);
    await addTransaction(await addCategory('Food'), 100);

    await tester.tap(find.byTooltip('Server'));
    await tester.pumpAndSettle();
    expect(find.text('https://server.test'), findsOneWidget);
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();

    expect(find.text('Food'), findsOneWidget);
  });
}
