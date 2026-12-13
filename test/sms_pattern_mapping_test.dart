import 'package:flutter_test/flutter_test.dart';
import 'package:nobat_pwa_solo/data/models/sms_message.dart';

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

    test('receipt templates include tracking code', () {
      expect(SmsTemplate.defaultsFor('receipt_approved', 4).last, '{نام مجموعه}');
      expect(SmsTemplate.defaultsFor('receipt_rejected', 4)[2], '{کد پیگیری}');
    });
  });
}
