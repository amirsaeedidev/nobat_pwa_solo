import 'package:flutter_test/flutter_test.dart';
import '../../support/test_seed.dart';
import 'package:datetime/data/models/employee.dart';

void main() {
  group('Datamonck solo salon persistence', () {
    test('seeds exactly one owner linked to every service', () {
      final db = testDatabase();
      final owner = db.employees.single;
      expect(owner.isActive, isTrue);
      expect(owner.serviceIds.length, db.services.length);
      for (final service in db.services) {
        expect(service.employeeIds, contains(owner.id));
      }
    });

    test('archives the owner with appointment history instead of deleting', () {
      final db = testDatabase();
      final owner = db.employees.single;
      db.deleteEmployee(owner.id);
      final archived = db.employeeById(owner.id);
      expect(archived, isNotNull);
      expect(archived!.isActive, isFalse);
    });

    test('removes an owner without appointment history and cleans service links', () {
      final db = testDatabase();
      const id = 'emp-operation-no-history';
      db.addEmployee(const Employee(
        id: id,
        fullName: 'مالک آزمایشی',
        phone: '09120000099',
        serviceIds: ['srv-color'],
      ));
      expect(db.employeeById(id), isNotNull);
      db.deleteEmployee(id);
      expect(db.employeeById(id), isNull);
      expect(db.services.every((service) => !service.employeeIds.contains(id)), isTrue);
    });
  });
}
