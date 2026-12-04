import 'package:flutter_test/flutter_test.dart';
import 'support/test_seed.dart';
import 'package:datetime/data/models/appointment.dart';
import 'package:datetime/data/models/customer.dart';
import 'package:datetime/data/models/enums.dart';
import 'package:datetime/data/models/employee_finance.dart';
import 'package:datetime/data/models/service.dart';

void main() {
  group('همگام‌سازی داده ابری', () {
    test('replaceCloudState داده واقعی را جایگزین و آمار مشتری را بازمحاسبه می‌کند', () {
      final db = testDatabase();
      final start = DateTime.now().subtract(const Duration(days: 2));
      const customerId = 'cloud-customer-1';

      db.replaceCloudState(
        customers: [
          Customer(
            id: customerId,
            fullName: 'مشتری ابری',
            phone: '09120000001',
            createdAt: start,
          ),
        ],
        services: const [
          Service(id: 'cloud-service-1', title: 'خدمت ابری', price: 300000, durationMinutes: 45),
        ],
        appointments: [
          Appointment(
            id: 'cloud-appointment-1',
            reference: 'DT-CLOUD-1',
            customerId: customerId,
            customerName: 'مشتری ابری',
            customerPhone: '09120000001',
            serviceIds: const ['cloud-service-1'],
            serviceName: 'خدمت ابری',
            employeeId: 'cloud-owner-1',
            employeeName: 'مالک',
            startAt: start,
            durationMinutes: 45,
            status: AppointmentStatus.completed,
            price: 300000,
          ),
        ],
        financeEntries: [
          EmployeeFinanceEntry(
            id: 'pay-1',
            employeeId: 'cloud-owner-1',
            appointmentId: 'cloud-appointment-1',
            serviceId: 'cloud-service-1',
            createdAt: start,
            type: FinanceEntryType.commission,
            methodSnapshot: 'pos',
            basisSnapshot: 'afterDiscount',
            grossAmount: 300000,
            discountAmount: 0,
            receivedAmount: 300000,
            calculationBase: 300000,
            rateBps: 0,
            fixedAmount: 0,
            commissionAmount: 0,
            companyShare: 300000,
          ),
        ],
      );

      expect(db.customers.length, 1);
      expect(db.customers.single.visitCount, 1);
      expect(db.customers.single.totalSpent, 300000);
      expect(db.services.single.title, 'خدمت ابری');
      expect(db.serviceCategories, contains('عمومی'));
      expect(db.appointments.single.reference, 'DT-CLOUD-1');
      expect(db.employeeFinanceEntries.single.receivedAmount, 300000);
      expect(db.appointments.any((item) => item.id == 'apt-fixed-today-0'), isFalse);
    });

    test('replaceCloudState با clear حافظه را پاک می‌کند', () {
      final db = testDatabase();
      expect(db.customers, isNotEmpty);

      db.replaceCloudState(clear: true);

      expect(db.customers, isEmpty);
      expect(db.appointments, isEmpty);
      expect(db.services, isEmpty);
      expect(db.employeeFinanceEntries, isEmpty);
      expect(db.smsMessages, isEmpty);
    });
  });
}
