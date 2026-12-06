import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'package:cable_khata/main.dart';
import 'package:cable_khata/models/customer.dart';
import 'package:cable_khata/models/ledger_record.dart';
import 'package:cable_khata/screens/khatabook_import_screen.dart';
import 'package:cable_khata/services/khatabook_pdf_parser.dart';
import 'package:cable_khata/services/khata_store.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Billing & CustomerLedger calculations', () {
    test('tracks multi-month dues, partial payments, and advance credit', () {
      final customer = Customer(
        id: 'c1',
        name: 'Ramesh',
        mobile: '9876543210',
        monthlyFee: 300,
        startMonth: '2026-10',
        monthlyBills: const [
          MonthlyBill(monthKey: '2026-10', amount: 300),
          MonthlyBill(monthKey: '2026-11', amount: 300),
          MonthlyBill(monthKey: '2026-12', amount: 350),
        ],
      );

      final referenceDate = DateTime(2026, 12, 6);

      // Partial payment covering Oct (300) + part of Nov (150).
      final partialLedger = CustomerLedger.compute(
        customer,
        [
          CustomerPayment(
            id: 'p1',
            customerId: 'c1',
            amount: 450,
            date: referenceDate,
            method: PaymentMethod.upi,
          ),
        ],
        now: referenceDate,
      );

      expect(partialLedger.totalBilled, 950);
      expect(partialLedger.totalPaid, 450);
      expect(partialLedger.totalDue, 500);
      expect(partialLedger.advanceCredit, 0);
      expect(partialLedger.currentMonthDue, 350);
      expect(partialLedger.unpaidMonthsCount, 2);
      expect(partialLedger.monthStatuses[0].state, BillMonthState.paid);
      expect(partialLedger.monthStatuses[1].state, BillMonthState.partial);
      expect(partialLedger.monthStatuses[1].remaining, 150);
      expect(partialLedger.monthStatuses[2].state, BillMonthState.unpaid);

      // Advance payment exceeding total billed.
      final advanceLedger = CustomerLedger.compute(
        customer,
        [
          CustomerPayment(
            id: 'p1',
            customerId: 'c1',
            amount: 1200,
            date: referenceDate,
          ),
        ],
        now: referenceDate,
      );

      expect(advanceLedger.totalDue, 0);
      expect(advanceLedger.advanceCredit, 250);
      expect(advanceLedger.unpaidMonthsCount, 0);
    });
  });

  group('KhataStore migration and dashboard', () {
    test('migrates v1 SharedPreferences customers and payments losslessly',
        () async {
      final now = DateTime(2026, 12, 6, 10, 30);
      SharedPreferences.setMockInitialValues({
        'customers': ['Suresh Kumar|9998887776|300.0'],
        'payments_9998887776': ['150.0'],
        'transactions': jsonEncode([
          {
            'name': 'Suresh Kumar',
            'amount': 150.0,
            'type': 'Customer Payment',
            'description': 'Cable bill payment',
            'date': now.toIso8601String(),
          },
        ]),
        'lent_records': jsonEncode([
          {'name': 'Vikram', 'amount': 500.0, 'description': 'Wire advance'},
        ]),
      });

      final store = KhataStore();
      await store.load(now: now);

      expect(store.customers.length, 1);
      final migrated = store.customers.first;
      expect(migrated.name, 'Suresh Kumar');
      expect(migrated.mobile, '9998887776');
      expect(migrated.monthlyFee, 300);

      final ledger = store.ledgerFor(migrated, now: now);
      expect(ledger.totalPaid, 150);
      expect(ledger.totalDue, 150);

      final metrics = store.getDashboardMetrics(now: now);
      expect(metrics.todayReceived, 150);
      expect(metrics.todayPending, 150);
      expect(metrics.totalOutstandingDues, 150);
      expect(metrics.totalCustomers, 1);
      expect(metrics.totalLentOutstanding, 500);
    });

    test('updating customer plan preserves past monthly bills', () async {
      final store = KhataStore();
      final oct = DateTime(2026, 10, 5);
      await store.load(now: oct);

      final customer = await store.addCustomer(
        name: 'Anita',
        mobile: '9123456789',
        monthlyFee: 300,
        startMonth: '2026-10',
        now: DateTime(2026, 12, 6),
      );

      await store.updateCustomer(
        customerId: customer.id,
        name: 'Anita',
        mobile: '9123456789',
        monthlyFee: 400,
        billingDay: 5,
        updateCurrentMonthBill: true,
        now: DateTime(2026, 12, 6),
      );

      final updated = store.customerById(customer.id)!;
      expect(updated.monthlyBills.length, 3);
      expect(updated.monthlyBills[0].amount, 300);
      expect(updated.monthlyBills[1].amount, 300);
      expect(updated.monthlyBills[2].amount, 400);
    });

    test('tracks lent/borrowed repayments and settlement status', () async {
      final store = KhataStore();
      await store.load();

      final record = await store.addLentBorrowed(
        type: LentBorrowedType.lent,
        name: 'Mohan',
        amount: 1000,
        category: 'Equipment',
      );
      expect(record.isSettled, isFalse);

      await store.recordLentBorrowedRepayment(
        recordId: record.id,
        type: LentBorrowedType.lent,
        amount: 400,
        method: PaymentMethod.upi,
      );
      expect(store.lentRecords.first.remainingAmount, 600);
      expect(store.lentRecords.first.isSettled, isFalse);

      await store.recordLentBorrowedRepayment(
        recordId: record.id,
        type: LentBorrowedType.lent,
        amount: 600,
      );
      expect(store.lentRecords.first.remainingAmount, 0);
      expect(store.lentRecords.first.isSettled, isTrue);
    });

    test('computes daily, weekly, monthly, method, and income/expense reports',
        () async {
      final store = KhataStore();
      final today = DateTime(2026, 12, 6, 11, 0);
      final threeDaysAgo = DateTime(2026, 12, 3, 15, 0);
      await store.load(now: today);

      final c1 = await store.addCustomer(
        name: 'Kiran',
        mobile: '9000000001',
        monthlyFee: 300,
        now: today,
      );
      final c2 = await store.addCustomer(
        name: 'Manoj',
        mobile: '9000000002',
        monthlyFee: 400,
        now: today,
      );

      await store.addCustomerPayment(
        customerId: c1.id,
        amount: 300,
        method: PaymentMethod.upi,
        date: today,
      );
      await store.addCustomerPayment(
        customerId: c2.id,
        amount: 150,
        method: PaymentMethod.cash,
        date: threeDaysAgo,
      );
      await store.addOtherTransaction(
        name: 'Booster Purchase',
        amount: 200,
        isIncome: false,
        date: today,
      );

      final report = store.getReportSummary(now: today);
      expect(report.dailyReceived, 300);
      expect(report.weeklyReceived, 450);
      expect(report.monthlyReceived, 450);
      expect(report.monthlyBilled, 700);
      expect(report.paymentMethodTotals[PaymentMethod.upi], 300);
      expect(report.paymentMethodTotals[PaymentMethod.cash], 150);
      expect(report.pendingCustomers.length, 1);
      expect(report.pendingCustomers.first.customer.name, 'Manoj');
      expect(report.totalPendingDues, 250);
      expect(report.businessIncome, 450);
      expect(report.businessExpenses, 200);
      expect(report.netCashFlow, 250);
    });
  });

  testWidgets('CableKhataApp renders 5 navigation tabs and opens Reports',
      (WidgetTester tester) async {
    final store = KhataStore();
    await store.load();
    await store.addCustomer(
      name: 'Rajesh',
      mobile: '9876500001',
      monthlyFee: 350,
    );

    await tester.pumpWidget(CableKhataApp(store: store));
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Customers'), findsWidgets);
    expect(find.text('Transactions'), findsOneWidget);
    expect(find.text('Lent & Borrowed'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('₹350'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('Rajesh'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Rajesh'), findsOneWidget);

    await tester.tap(find.byTooltip('Reports & Analytics'));
    await tester.pumpAndSettle();
    expect(find.text('Reports & Analytics'), findsOneWidget);
    expect(find.text('Collections'), findsOneWidget);
    expect(find.text('Pending Dues'), findsOneWidget);
  });

  testWidgets('Add Customer dialog saves cleanly without disposal errors',
      (WidgetTester tester) async {
    final store = KhataStore();
    await store.load();

    await tester.pumpWidget(CableKhataApp(store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Customer Name'),
      'Sunil Verma',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Mobile Number'),
      '9876501234',
    );

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(store.customers.length, 1);
    expect(store.customers.first.name, 'Sunil Verma');
    await tester.scrollUntilVisible(
      find.text('Sunil Verma'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Sunil Verma'), findsOneWidget);
  });

  group('Khatabook PDF import', () {
    test('extracts text from a real PDF, parses entries, and imports to store',
        () async {
      final store = KhataStore();
      await store.load(now: DateTime(2026, 12, 6));
      await store.addCustomer(
        name: 'Ramesh Kumar',
        mobile: '9876543210',
        monthlyFee: 300,
      );

      // Generate a real PDF in memory using Syncfusion PDF.
      final doc = PdfDocument();
      final page = doc.pages.add();
      page.graphics.drawString(
        'Khatabook Statement\n'
        '01 Dec 2026 | Ramesh Kumar | 9876543210 | You Got Rs. 300 | UPI\n'
        '02 Dec 2026 | Vikram Singh | You Gave Rs. 500 | Cable wire advance\n'
        'Total You Got Rs. 300',
        PdfStandardFont(PdfFontFamily.helvetica, 12),
      );
      final pdfBytes = Uint8List.fromList(await doc.save());
      doc.dispose();

      final extractedText =
          KhatabookPdfParser.extractTextFromPdfBytes(pdfBytes);
      final parsed = KhatabookPdfParser.parseExtractedText(
        extractedText,
        existingCustomers: store.customers,
      );

      expect(parsed.length, 2);
      expect(parsed[0].name, 'Ramesh Kumar');
      expect(parsed[0].amount, 300);
      expect(parsed[0].type, ImportedEntryType.customerPayment);
      expect(parsed[0].method, PaymentMethod.upi);
      expect(parsed[0].matchedCustomerId, store.customers.first.id);

      expect(parsed[1].name, 'Vikram Singh');
      expect(parsed[1].amount, 500);
      expect(parsed[1].type, ImportedEntryType.moneyLent);

      final importedCount = await store.importVerifiedPdfEntries(parsed);
      expect(importedCount, 2);
      expect(store.payments.length, 1);
      expect(store.lentRecords.length, 1);
      expect(store.transactions.length, 2);
    });

    testWidgets('KhatabookImportScreen lets user verify and import entries',
        (WidgetTester tester) async {
      final store = KhataStore();
      await store.load();

      final initialEntries = [
        ImportedPdfEntry(
          id: 'e1',
          name: 'Deepak',
          mobile: '9811122233',
          amount: 350,
          date: DateTime(2026, 12, 5),
          type: ImportedEntryType.customerPayment,
          method: PaymentMethod.cash,
          description: 'Nov bill',
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: KhatabookImportScreen(
            store: store,
            initialEntries: initialEntries,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Deepak • ₹350'), findsOneWidget);
      expect(find.text('Verify & Import (1)'), findsOneWidget);

      await tester.tap(find.text('Verify & Import (1)'));
      await tester.pumpAndSettle();

      expect(store.customers.length, 1);
      expect(store.customers.first.name, 'Deepak');
      expect(store.payments.length, 1);
      expect(store.payments.first.amount, 350);
    });
  });

  group('Persistence & Backup/Restore', () {
    test('persists across KhataStore reloads and backup/restore round-trip',
        () async {
      final store1 = KhataStore();
      await store1.load(now: DateTime(2026, 12, 6));
      await store1.updateSettings(
        businessName: 'Patel Cable Network',
        defaultMonthlyFee: 350,
      );
      final c = await store1.addCustomer(
        name: 'Sohan',
        mobile: '9822233344',
        monthlyFee: 350,
      );
      await store1.addCustomerPayment(
        customerId: c.id,
        amount: 200,
        method: PaymentMethod.upi,
      );

      final backupJson = store1.exportBackupJson();

      // Simulate app restart with fresh KhataStore reading SharedPreferences.
      final store2 = KhataStore();
      await store2.load(now: DateTime(2026, 12, 6));
      expect(store2.businessName, 'Patel Cable Network');
      expect(store2.defaultMonthlyFee, 350);
      expect(store2.customers.length, 1);
      expect(store2.payments.length, 1);

      // Simulate restore into a clean store.
      SharedPreferences.setMockInitialValues({});
      final store3 = KhataStore();
      await store3.load();
      await store3.importBackupJson(backupJson);
      expect(store3.businessName, 'Patel Cable Network');
      expect(store3.customers.first.name, 'Sohan');
      expect(store3.payments.first.amount, 200);
    });

    test('deletes transactions and tracks month-end due reminders', () async {
      final store = KhataStore();
      final midMonth = DateTime(2026, 12, 6, 9, 0);
      final monthEnd = DateTime(2026, 12, 30, 9, 0);
      await store.load(now: midMonth);

      final c = await store.addCustomer(
        name: 'Asha',
        mobile: '9800011122',
        monthlyFee: 300,
        billingDay: 1,
        now: midMonth,
      );
      final payment = await store.addCustomerPayment(
        customerId: c.id,
        amount: 100,
        date: midMonth,
      );
      expect(store.transactions.length, 1);
      expect(store.ledgerFor(c, now: midMonth).totalDue, 200);

      // Delete transaction also removes linked payment and restores due.
      await store.deleteTransaction(store.transactions.first.id);
      expect(payment.amount, 100);
      expect(store.transactions, isEmpty);
      expect(store.payments, isEmpty);
      expect(store.ledgerFor(c, now: midMonth).totalDue, 300);

      // Mid-month: no reminders triggered.
      expect(store.getDueRemindersForToday(now: midMonth), isEmpty);

      // Month-end: lists Asha (due > 0), then clears once marked reminded.
      expect(store.getDueRemindersForToday(now: monthEnd).length, 1);
      await store.markRemindedToday(c.id, now: monthEnd);
      expect(store.getDueRemindersForToday(now: monthEnd), isEmpty);
    });
  });
}
