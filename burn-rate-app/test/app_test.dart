import 'dart:async';

import 'package:burn_rate_app/src/app.dart';
import 'package:burn_rate_app/src/connection.dart';
import 'package:burn_rate_app/src/ledger.dart';
import 'package:burn_rate_app/src/transaction_sheet.dart';
import 'package:burn_rate_app/src/updater.dart';
import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:sqlite3/sqlite3.dart';

import 'fake_github.dart';
import 'fake_server.dart';

/// Amounts are formatted with no-break spaces.
Finder _money(String text) => find.byWidgetPredicate(
  (w) =>
      w is Text &&
      (w.data ?? w.textSpan?.toPlainText())?.replaceAll('\u00A0', ' ') == text,
  description: 'amount "$text"',
);

void main() {
  late FakeServer server;
  late BurnRateClient client;
  late LocalStore store;
  late StreamController<void> network;
  final now = DateTime.now();
  final today = DateTime.utc(now.year, now.month, now.day);
  final firstOfMonth = DateTime.utc(now.year, now.month);

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    server = FakeServer();
    client = server.connect(testConnection);
    store = LocalStore(sqlite3.openInMemory());
    network = StreamController<void>.broadcast();
  });

  void usePhone(WidgetTester tester) {
    // 412 x 915 logical pixels
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> start(
    WidgetTester tester, {
    Connection? connection,
    Updater? updater,
  }) async {
    usePhone(tester);
    await tester.pumpWidget(
      BurnRateApp(
        store: store,
        connections: const ConnectionStore(),
        updater: updater ?? Updater(current: ''),
        connection: connection,
        createClient: server.connect,
        networkChanges: network.stream,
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
      date: date ?? firstOfMonth,
      note: note,
    ),
  );

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder inSheet(String text) => find.descendant(
    of: find.byType(TransactionSheet),
    matching: find.text(text),
  );

  Future<void> typeAmount(WidgetTester tester, String keys) async {
    for (final key in keys.split('')) {
      await tester.tap(inSheet(key).last);
    }
    await tester.pumpAndSettle();
  }

  final save = find.widgetWithText(FilledButton, 'Save');
  bool canSave(WidgetTester tester) =>
      tester.widget<FilledButton>(save).onPressed != null;

  testWidgets('first start asks for the server and checks the key', (
    tester,
  ) async {
    await start(tester);
    expect(find.text('Sync now'), findsNothing);

    final address = find.byType(TextFormField).first;
    final key = find.byType(TextFormField).last;
    await tester.enterText(address, 'server.test');
    await tester.enterText(key, 'wrong');
    await tap(tester, find.text('Test and save'));
    expect(find.textContaining('Enter an address like'), findsOneWidget);

    await tester.enterText(address, 'https://server.test');
    await tap(tester, find.text('Test and save'));
    expect(find.text('The server rejected the API key.'), findsOneWidget);
    expect(await const ConnectionStore().load(), isNull);

    await tester.enterText(key, testApiKey);
    await tap(tester, find.text('Test and save'));
    expect(find.text('No transactions this month'), findsOneWidget);
    expect((await const ConnectionStore().load())!.apiKey, testApiKey);
  });

  testWidgets('shows one summary, in PLN, and the amount per category', (
    tester,
  ) async {
    final food = await addCategory('Food');
    final rent = await addCategory('Rent');
    final trips = await addCategory('Trips');
    final pay = await addCategory('Pay', TransactionType.income);
    await addTransaction(food, 1000);
    await addTransaction(food, 250);
    await addTransaction(rent, 5000);
    await addTransaction(pay, 25000);
    await addTransaction(food, 700, currency: 'EUR');
    await addTransaction(trips, 300, currency: 'EUR');
    await start(tester, connection: testConnection);

    expect(find.text('Spent'), findsOneWidget);
    expect(_money('62,50 zł'), findsOneWidget);
    expect(_money('of 250,00 zł earned'), findsOneWidget);
    expect(_money('187,50 zł left'), findsOneWidget);
    expect(_money('Also spent 10,00 €'), findsOneWidget);

    expect(_money('50,00 zł'), findsNWidgets(2)); // category, transaction
    expect(_money('7,00 € + 12,50 zł'), findsOneWidget);
    expect(_money('3,00 €'), findsNWidgets(2));
    expect(find.text('Pay'), findsOneWidget); // only the transaction
    expect(_money('+250,00 zł'), findsOneWidget);
  });

  testWidgets('says when more was spent than earned', (tester) async {
    await addTransaction(await addCategory('Food'), 1000);
    await start(tester, connection: testConnection);
    expect(_money('of 0,00 zł earned'), findsOneWidget);
    expect(_money('10,00 zł over'), findsOneWidget);
  });

  testWidgets('adds a transaction together with its category', (tester) async {
    await start(tester, connection: testConnection);

    await tap(tester, find.text('Add transaction'));
    expect(canSave(tester), isFalse);
    await typeAmount(tester, '045,,999');
    expect(find.text('45,99'), findsOneWidget);
    expect(canSave(tester), isFalse);

    await tap(tester, find.byTooltip('New category'));
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Food');
    await tester.pump();
    await tap(tester, save.last);
    await tester.enterText(find.widgetWithText(TextField, 'Note'), ' Lidl ');
    await tester.pump();
    await tap(tester, save);

    final saved = (await client.transactions.list()).single;
    expect(saved.amount, 4599);
    expect(saved.currency, 'PLN');
    expect(saved.note, 'Lidl');
    expect(saved.date, today);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Lidl'), findsOneWidget);
    expect(find.byIcon(Icons.schedule), findsNothing);
  });

  testWidgets('takes the amount from a keyboard', (tester) async {
    await start(tester, connection: testConnection);
    await tap(tester, find.text('Add transaction'));
    for (final (key, character) in [
      (LogicalKeyboardKey.digit1, '1'),
      (LogicalKeyboardKey.numpad2, '2'),
      (LogicalKeyboardKey.period, '.'),
      (LogicalKeyboardKey.digit5, '5'),
      (LogicalKeyboardKey.digit6, '6'),
    ]) {
      await tester.sendKeyEvent(key, character: character);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pump();
    expect(find.text('12,5'), findsOneWidget);
  });

  testWidgets('takes the amount from a keyboard after other fields', (
    tester,
  ) async {
    await start(tester, connection: testConnection);
    await tap(tester, find.text('Add transaction'));
    Future<void> type(String digit) async {
      await tester.sendKeyEvent(
        LogicalKeyboardKey(digit.codeUnitAt(0)),
        character: digit,
      );
      await tester.pump();
    }

    final note = find.widgetWithText(TextField, 'Note');
    await tap(tester, note);
    await type('1');
    expect(find.bySemanticsLabel('Amount 0'), findsOneWidget);
    await tap(tester, find.text('Income'));
    await type('2');
    expect(find.bySemanticsLabel('Amount 2'), findsOneWidget);

    await tap(tester, find.byTooltip('New category'));
    await type('3');
    await tap(tester, find.text('Cancel'));
    expect(find.bySemanticsLabel('Amount 2'), findsOneWidget);
    await type('4');
    expect(find.bySemanticsLabel('Amount 24'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('drops decimals that a currency does not have', (tester) async {
    await start(tester, connection: testConnection);
    await tap(tester, find.text('Add transaction'));
    await typeAmount(tester, '500,25');
    await tap(tester, find.byTooltip('Currency'));
    await tap(tester, find.text('JPY'));
    expect(find.text('500'), findsOneWidget);
    await typeAmount(tester, ',');
    expect(find.text('500'), findsOneWidget);
  });

  testWidgets('switches months', (tester) async {
    final food = await addCategory('Food');
    final previous = DateTime.utc(now.year, now.month - 1, 15);
    await addTransaction(food, 100, note: 'this month');
    await addTransaction(food, 200, date: previous, note: 'last month');
    await start(tester, connection: testConnection);
    expect(find.text('this month'), findsOneWidget);
    expect(find.text('last month'), findsNothing);

    await tap(tester, find.byTooltip('Previous month'));
    expect(find.text(DateFormat.yMMMM().format(previous)), findsOneWidget);
    expect(find.text('this month'), findsNothing);
    expect(find.text('last month'), findsOneWidget);

    await tap(tester, find.byTooltip('Next month'));
    expect(find.text('this month'), findsOneWidget);
  });

  testWidgets('filters by categories and dates', (tester) async {
    final food = await addCategory('Food');
    final rent = await addCategory('Rent');
    final salary = await addCategory('Salary', TransactionType.income);
    final secondOfMonth = DateTime.utc(now.year, now.month, 2);
    await addTransaction(food, 1000, note: 'bread');
    await addTransaction(food, 2000, date: secondOfMonth, note: 'cheese');
    await addTransaction(rent, 90000, note: 'flat');
    await addTransaction(salary, 500000, note: 'work');
    await start(tester, connection: testConnection);
    expect(_money('of 5 000,00 zł earned'), findsOneWidget);

    final filter = find.byTooltip('Filter');
    final show = find.widgetWithText(FilledButton, 'Show');
    Finder choice(String text) => find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text(text),
    );

    await tap(tester, filter);
    await tap(tester, choice('Food'));
    await tap(tester, show);
    expect(find.text('bread'), findsOneWidget);
    expect(find.text('cheese'), findsOneWidget);
    expect(find.text('flat'), findsNothing);
    expect(find.text('work'), findsNothing);
    expect(_money('30,00 zł'), findsNWidgets(2), reason: 'spent, and on food');
    expect(find.textContaining('earned'), findsNothing);

    await tap(tester, filter);
    await tap(tester, find.byIcon(Icons.calendar_today_outlined));
    await tap(tester, find.text('2'));
    await tap(tester, find.text('2'));
    await tap(tester, find.text('OK'));
    await tap(tester, show);
    expect(
      find.text(DateFormat('d MMMM y').format(secondOfMonth)),
      findsOneWidget,
    );
    expect(find.text('bread'), findsNothing);
    expect(find.text('cheese'), findsOneWidget);
    expect(find.byTooltip('Previous month'), findsNothing);

    await tap(tester, filter);
    await tap(tester, choice('Food'));
    await tap(tester, choice('Rent'));
    await tap(tester, show);
    expect(find.text('No matching transactions'), findsOneWidget);

    await tap(tester, filter);
    await tap(tester, find.text('Clear'));
    expect(find.text(DateFormat.yMMMM().format(now)), findsOneWidget);
    expect(_money('of 5 000,00 zł earned'), findsOneWidget);

    await tap(tester, filter);
    await tap(tester, choice('Salary'));
    await tap(tester, show);
    expect(find.text('Earned'), findsOneWidget);
    expect(find.text('Spent'), findsNothing);
  });

  testWidgets('edits and deletes a transaction', (tester) async {
    final food = await addCategory('Food');
    final pay = await addCategory('Pay', TransactionType.income);
    await addTransaction(food, 123456, note: 'Typo');
    await start(tester, connection: testConnection);

    await tap(tester, find.text('Typo'));
    expect(find.text('1234,56'), findsOneWidget);

    // An expense category is no choice for income.
    await tap(tester, find.text('Income'));
    expect(inSheet('Food'), findsNothing);
    expect(canSave(tester), isFalse);
    await tap(tester, inSheet('Pay'));
    await tester.enterText(find.byType(TextField), '');
    await tap(tester, save);

    final edited = (await client.transactions.list()).single;
    expect(edited.type, TransactionType.income);
    expect(edited.categoryId, pay.id);
    expect(edited.amount, 123456);
    expect(edited.note, isNull);

    await tap(tester, find.text('Pay'));
    await tap(tester, find.byTooltip('Delete'));
    await tap(tester, find.widgetWithText(FilledButton, 'Delete'));
    expect(find.text('No transactions this month'), findsOneWidget);
    expect(await client.transactions.list(), isEmpty);
  });

  testWidgets('works without the server and syncs when it is back', (
    tester,
  ) async {
    await addTransaction(await addCategory('Food'), 100);
    await start(tester, connection: testConnection);

    server.isReachable = false;
    await tap(tester, find.text('Add transaction'));
    await typeAmount(tester, '23,5');
    await tap(tester, inSheet('Food'));
    await tap(tester, save);
    expect(_money('23,50 zł'), findsOneWidget);
    expect(find.byIcon(Icons.schedule), findsOneWidget);
    expect(
      find.textContaining('1 entry waits on this phone and syncs by itself'),
      findsOneWidget,
    );
    expect(store.transactions(), hasLength(2));

    server.isReachable = true;
    network.add(null);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.schedule), findsNothing);
    expect(find.textContaining('Server not reachable'), findsNothing);
    expect(await client.transactions.list(), hasLength(2));
  });

  testWidgets('starts with the stored data when the server is away', (
    tester,
  ) async {
    final food = store.saveCategory(
      const CategoryDraft(name: 'Food', type: TransactionType.expense),
    );
    store.saveTransaction(
      TransactionDraft(
        type: TransactionType.expense,
        amount: 4200,
        currency: 'PLN',
        categoryId: food.id,
        date: firstOfMonth,
      ),
    );
    server.isReachable = false;
    await start(tester, connection: testConnection);
    expect(find.text('Food'), findsNWidgets(2));
  });

  testWidgets('asks which data to keep when the server lost its own', (
    tester,
  ) async {
    await addTransaction(await addCategory('Food'), 100);
    await start(tester, connection: testConnection);
    server.loseEverything();
    network.add(null);
    await tester.pumpAndSettle();
    expect(find.text('Food'), findsNWidgets(2));

    await tap(tester, find.text('Decide'));
    await tap(tester, find.text('Upload'));
    expect(find.text('Decide'), findsNothing);
    expect(await client.transactions.list(), hasLength(1));

    server.loseEverything();
    network.add(null);
    await tester.pumpAndSettle();
    await tap(tester, find.text('Decide'));
    await tap(tester, find.text('Replace'));
    expect(find.text('No transactions this month'), findsOneWidget);
  });

  testWidgets('manages categories', (tester) async {
    final food = await addCategory('Food');
    await addCategory('Rent');
    await addTransaction(food, 100);
    await start(tester, connection: testConnection);
    await tap(tester, find.byTooltip('Settings'));
    expect(find.text('Up to date'), findsOneWidget);
    expect(find.textContaining('Last synced today at'), findsOneWidget);
    await tap(tester, find.text('Categories'));

    await tap(tester, find.text('Rent'));
    await tester.enterText(find.byType(TextField), 'food');
    await tester.pump();
    await tap(tester, save);
    expect(
      find.text("An expense category named 'Food' already exists"),
      findsOneWidget,
    );
    await tap(tester, find.text('Delete'));
    expect(find.text('Rent'), findsNothing);

    await tap(tester, find.text('Food'));
    await tap(tester, find.text('Delete'));
    expect(find.text("'Food' still has transactions"), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Groceries');
    await tester.pump();
    await tap(tester, save);
    expect(find.text('Groceries'), findsOneWidget);

    await tap(tester, find.text('New income category'));
    await tester.enterText(find.byType(TextField), 'Salary');
    await tester.pump();
    await tap(tester, save);

    expect(
      [for (final c in await client.categories.list()) (c.name, c.type)],
      [
        ('Groceries', TransactionType.expense),
        ('Salary', TransactionType.income),
      ],
    );
  });

  testWidgets('offers a newer version and installs it', (tester) async {
    final github = FakeGitHub(version: '0.4.0');
    final updater = github.updater(current: '0.3.0');
    addTearDown(updater.dispose);
    await start(tester, connection: testConnection, updater: updater);
    expect(find.text('Version 0.4.0 is available.'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.text('Update'));
      await updater.finished;
    });
    await tester.pumpAndSettle();
    expect(github.installed, [('BurnRate.apk', FakeGitHub.file)]);

    github.version = '0.3.0';
    await tap(tester, find.byTooltip('Settings'));
    await tester.scrollUntilVisible(
      find.text('Version'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('0.3.0'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Update'), findsOneWidget);
  });

  testWidgets('a build from the source code never looks for updates', (
    tester,
  ) async {
    final github = FakeGitHub(version: '0.4.0');
    final updater = github.updater(current: '');
    addTearDown(updater.dispose);
    await start(tester, connection: testConnection, updater: updater);
    expect(github.requests, isEmpty);
    expect(find.textContaining('is available'), findsNothing);
  });

  testWidgets('the pop-up stores a transaction and says so', (tester) async {
    usePhone(tester);
    store.saveCategory(
      const CategoryDraft(name: 'Food', type: TransactionType.expense),
    );
    final closed = <String?>[];
    final ledger = Ledger(store, month: now);
    addTearDown(ledger.dispose);
    await tester.pumpWidget(
      BurnRateMaterialApp(
        home: QuickAddPage(
          ledger: ledger,
          onClose: ([saved]) => closed.add(saved),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await typeAmount(tester, '7');
    await tap(tester, inSheet('Food'));
    await tap(tester, save);
    expect(closed.single, 'Saved 7,00 PLN, Food');
    expect(store.transactions().single.amount, 700);
    expect(store.pendingChanges(), hasLength(2));

    // Tapping next to the sheet closes it.
    await tester.tapAt(const Offset(200, 40));
    expect(closed, [isNotNull, isNull]);
  });
}
