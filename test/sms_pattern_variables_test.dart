import 'package:flutter_test/flutter_test.dart';

import '../lib/data/models/sms_message.dart';

void main() {
  group('MeliPayamak pattern variable mapping', () {
    test('every semantic key round-trips through its Persian label', () {
      for (final entry in SmsTemplate.patternVariableLabels.entries) {
        expect(SmsTemplate.variableLabel(entry.key), entry.value);
        expect(SmsTemplate.variableKeyFromLabel(entry.value), entry.key);
      }
    });

    test('already-normalized variable keys remain unchanged', () {
      expect(SmsTemplate.variableKeyFromLabel('service_name'), 'service_name');
      expect(SmsTemplate.variableKeyFromLabel('appointment_date'), 'appointment_date');
    });

    test('unknown variable keys are preserved for explicit validation', () {
      expect(SmsTemplate.variableLabel('custom_unknown'), 'custom_unknown');
      expect(SmsTemplate.variableKeyFromLabel('custom_unknown'), 'custom_unknown');
    });
  });
}
