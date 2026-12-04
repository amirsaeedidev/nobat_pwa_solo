import 'package:flutter_test/flutter_test.dart';
import 'support/test_seed.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:datetime/data/repositories/global_search_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('GlobalSearchRepository', () {
    test('normalizes Persian and Arabic digits and common Arabic letter forms', () {
      expect(
        GlobalSearchRepository.normalize('ي ك ۱۲۳۴۵۶۷۸۹۰ ٠١٢'),
        GlobalSearchRepository.normalize('ی ک 1234567890 012'),
      );
      expect(GlobalSearchRepository.normalize('نیم‌فاصله'), 'نیمفاصله');
    });

    test('searches local offline customer, service, category and appointment data', () async {
      final db = testDatabase();
      final repository = GlobalSearchRepository(db);

      final customer = db.customers.first;
      final customerResults = await repository.search(customer.fullName);
      expect(customerResults.any((item) =>
          item.type == GlobalSearchType.customer && item.id == customer.id), isTrue);

      final service = db.services.first;
      final serviceResults = await repository.search(service.title);
      expect(serviceResults.any((item) =>
          item.type == GlobalSearchType.service && item.id == service.id), isTrue);

      final categoryResults = await repository.search(service.category, type: GlobalSearchType.category);
      expect(categoryResults.any((item) =>
          item.type == GlobalSearchType.category && item.title == service.category), isTrue);

      final appointment = db.appointments.first;
      final appointmentResults = await repository.search(appointment.reference);
      expect(appointmentResults.any((item) =>
          item.type == GlobalSearchType.appointment && item.id == appointment.id), isTrue);
    });

    test('matches phone numbers written with Persian digits', () async {
      final db = testDatabase();
      final customer = db.customers.first;
      const digits = '۰۱۲۳۴۵۶۷۸۹';
      final persianPhone = customer.phone.replaceAllMapped(
        RegExp(r'\d'),
        (match) => digits[int.parse(match.group(0)!)],
      );
      final results = await GlobalSearchRepository(db).search(persianPhone);
      expect(results.any((item) =>
          item.type == GlobalSearchType.customer && item.id == customer.id), isTrue);
    });



    test('searches finance documents and activity history', () async {
      final db = testDatabase();
      final repository = GlobalSearchRepository(db);

      final expense = db.businessExpenses.first;
      final expenseResults = await repository.search(expense.sourceDocumentId);
      expect(expenseResults.any((item) =>
          item.type == GlobalSearchType.transaction && item.id == expense.id), isTrue);

      final activity = db.activityLogs.first;
      final activityResults = await repository.search(activity.title);
      expect(activityResults.any((item) =>
          item.type == GlobalSearchType.activity && item.id == activity.id), isTrue);
    });


    test('local search completes without waiting for any network service', () async {
      final db = testDatabase();
      final repository = GlobalSearchRepository(db);
      final stopwatch = Stopwatch()..start();
      final results = await repository.search('سارا');
      stopwatch.stop();

      expect(results, isNotEmpty);
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 2)));
    });

    test('persists, deduplicates and clears recent searches per account', () async {
      final db = testDatabase();
      final repository = GlobalSearchRepository(db);
      await repository.rememberSearch('سارا');
      await repository.rememberSearch('  سارا  ');
      await repository.rememberSearch('۰۹۱۲');

      expect(await repository.recentSearches(), ['۰۹۱۲', 'سارا']);
      await repository.clearHistory();
      expect(await repository.recentSearches(), isEmpty);
    });
  });
}
