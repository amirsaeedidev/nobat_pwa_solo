import 'package:flutter_test/flutter_test.dart';
import 'package:datetime/data/models/sms_message.dart';
import 'package:datetime/data/models/business_settings.dart';
import 'package:datetime/data/mock/app_database.dart';
import 'package:datetime/data/repositories/sms_repository.dart';
import 'package:datetime/features/sms/presentation/providers/sms_provider.dart';

void main() {
  group('Melipayamak pattern variable mappings', () {
    test('confirmation values follow the approved {0}..{5} order', () {
      expect(
        SmsTemplate.defaultsFor('confirmation', 6),
        [
          '{نام مشتری}',
          '{نام خدمت}',
          '{تاریخ نوبت}',
          '{ساعت نوبت}',
          '{کد پیگیری}',
          '{نام مجموعه}',
        ],
      );
    });

    test('reschedule includes old and new date/time in order', () {
      expect(
        SmsTemplate.defaultsFor('reschedule', 7),
        [
          '{نام مشتری}',
          '{نام خدمت}',
          '{تاریخ قبلی}',
          '{ساعت قبلی}',
          '{تاریخ جدید}',
          '{ساعت جدید}',
          '{نام مجموعه}',
        ],
      );
    });

    test('24-hour reminder uses the existing reminder template key', () {
      expect(
        SmsTemplate.defaultsFor('reminder', 5),
        [
          '{نام مشتری}',
          '{نام خدمت}',
          '{ساعت نوبت}',
          '{تاریخ نوبت}',
          '{نام مجموعه}',
        ],
      );
    });

    test('12-hour reminder follows its configured five-value order', () {
      expect(
        SmsTemplate.defaultsFor('reminder-12h', 5),
        [
          '{نام مشتری}',
          '{نام خدمت}',
          '{ساعت نوبت}',
          '{تاریخ نوبت}',
          '{نام مجموعه}',
        ],
      );
    });

    test('receipt templates include tracking code', () {
      expect(SmsTemplate.defaultsFor('receipt_approved', 4).last, '{نام مجموعه}');
      expect(SmsTemplate.defaultsFor('receipt_rejected', 4)[2], '{کد پیگیری}');
    });
  });

  test('disabled notification preferences prevent their automatic SMS events', () async {
    final db = AppDatabase();
    db.updateSettings(db.settings.copyWith(
      notifications: const NotificationSettings(
        confirmationEnabled: false,
        reminderEnabled: false,
        cancellationEnabled: false,
        rescheduleEnabled: false,
      ),
    ));
    for (final key in [
      'booking_received',
      'confirmation',
      'cancellation',
      'reschedule',
      'reminder',
      'reminder-12h',
      'reminder-2h',
    ]) {
      db.updateTemplate(SmsTemplate(key: key, label: key, body: 'test'));
    }
    final provider = SmsProvider(MockSmsRepository(db), db);
    await provider.load();

    final values = <String, String>{
      '{نام مشتری}': 'مشتری آزمایشی',
      '{نام خدمت}': 'اصلاح مو',
      '{تاریخ نوبت}': '1405/09/25',
      '{ساعت نوبت}': '10:30',
      '{کد پیگیری}': 'TEST-123',
      '{نام مجموعه}': 'مجموعه آزمایشی',
      '{تاریخ قبلی}': '1405/09/24',
      '{ساعت قبلی}': '09:30',
      '{تاریخ جدید}': '1405/09/25',
      '{ساعت جدید}': '10:30',
    };

    for (final key in [
      'booking_received',
      'confirmation',
      'cancellation',
      'reschedule',
      'reminder',
      'reminder-12h',
      'reminder-2h',
    ]) {
      final result = await provider.sendTemplate(
        templateKey: key,
        recipient: 'مشتری آزمایشی',
        phone: '09120000000',
        appointmentId: 'appointment-test',
        values: values,
      );
      expect(result, isNull, reason: 'notification toggle should block $key');
    }

    expect(db.smsMessages, isEmpty);
    provider.dispose();
  });
}
