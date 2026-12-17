import 'package:flutter_test/flutter_test.dart';
import 'package:nobat_pwa_solo/data/models/appointment.dart';

Appointment appointmentWithReference(String reference) => Appointment(
      id: 'test-id',
      reference: reference,
      customerId: 'customer-id',
      customerName: 'مشتری تست',
      customerPhone: '09120000000',
      serviceIds: const ['service-id'],
      serviceName: 'خدمت تست',
      employeeId: 'employee-id',
      employeeName: 'پرسنل تست',
      startAt: DateTime(2026, 12, 17, 10),
      durationMinutes: 30,
    );

void main() {
  group('appointment tracking references', () {
    test('keeps a six digit reference as a String including leading zeroes', () {
      final appointment = appointmentWithReference('004281');
      expect(appointment.reference, '004281');
      expect(appointment.toJson()['reference'], '004281');
      expect(Appointment.fromJson(appointment.toJson()).reference, '004281');
    });

    test('search matches new numeric references typed with Persian digits', () {
      expect(
        const AppointmentFilter(query: '۰۰۴۲۸۱').matches(appointmentWithReference('004281')),
        isTrue,
      );
    });

    test('search remains compatible with legacy references', () {
      expect(
        const AppointmentFilter(query: 'DT-ABC123456789').matches(
          appointmentWithReference('DT-ABC123456789'),
        ),
        isTrue,
      );
    });
  });
}
