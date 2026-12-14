import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:datetime/app/theme/app_palette.dart';
import 'package:datetime/data/models/appointment.dart';
import 'package:datetime/data/models/enums.dart';
import 'package:datetime/features/appointments/presentation/widgets/appointment_tile.dart';

void main() {
  testWidgets('customer name opens its profile and admin confirmation is visible', (tester) async {
    var customerProfileOpened = false;
    final appointment = Appointment(
      id: '00000000-0000-4000-8000-000000000001',
      reference: 'DT-TEST01',
      customerId: '00000000-0000-4000-8000-000000000002',
      customerName: 'مشتری آزمایشی',
      customerPhone: '09120000000',
      serviceIds: const ['service-1'],
      serviceName: 'اصلاح مو',
      employeeId: '00000000-0000-4000-8000-000000000003',
      employeeName: 'آرایشگر',
      startAt: DateTime(2026, 12, 7, 10),
      durationMinutes: 30,
      status: AppointmentStatus.confirmed,
      createdAt: DateTime(2026, 12, 5, 14, 7),
      bookingSource: 'admin',
    );

    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(extensions: const [AppPalette.creamBrown]),
      home: Scaffold(
        body: AppointmentTile(
          appointment: appointment,
          onCustomerTap: () => customerProfileOpened = true,
        ),
      ),
    ));

    await tester.tap(find.text('مشتری آزمایشی'));
    await tester.pump();

    expect(customerProfileOpened, isTrue);
    expect(find.text('تأیید\nادمین'), findsOneWidget);
    expect(find.textContaining('ثبت:'), findsOneWidget);
  });
}
