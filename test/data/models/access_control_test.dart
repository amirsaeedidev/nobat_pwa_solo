import 'package:flutter_test/flutter_test.dart';
import '../../support/test_seed.dart';

void main() {
  group('کنترل دسترسی آرایشگاه تک‌نفره', () {
    test('تنها یک حساب مالک با دسترسی کامل وجود دارد', () {
      final db = testDatabase();

      expect(db.accessAccounts.length, 1);
      final account = db.currentAccessAccount;
      expect(account.roleId, 'global_admin');
      expect(account.employeeId, db.employees.single.id);
      expect(db.currentAccessRoleName, 'مدیر کل');
    });

    test('مالک به همه مسیرها و مجوزهای کسب‌وکار دسترسی دارد', () {
      final db = testDatabase();

      expect(db.hasPermission('appointments.create'), isTrue);
      expect(db.hasPermission('customers.edit'), isTrue);
      expect(db.hasPermission('services.manage'), isTrue);
      expect(db.hasPermission('finance.income.view'), isTrue);
      expect(db.canOpenRoute('/appointments/new'), isTrue);
      expect(db.canOpenRoute('/settings/business'), isTrue);
      expect(db.canOpenRoute('/reports'), isTrue);
      expect(db.canOpenNavigation('/customers'), isTrue);
      expect(db.canOpenNavigation('/calendar'), isTrue);
    });

    test('مسیرهای حذف‌شده پرسنلی دیگر قابل باز شدن نیستند', () {
      final db = testDatabase();

      expect(db.canOpenRoute('/employees'), isFalse);
      expect(db.canOpenNavigation('/employees'), isFalse);
      expect(db.canOpenRoute('/my-wallet'), isFalse);
    });
  });
}
