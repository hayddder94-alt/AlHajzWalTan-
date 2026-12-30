import 'package:flutter_test/flutter_test.dart';
import 'package:alhajz_wal_tanbih/main.dart';

void main() {
  group('Booking persistence', () {
    test('JSON round trip keeps appointment data and normalizes old audio paths', () {
      final booking = Booking(
        id: '1712345678901234',
        name: 'أحمد',
        phone: '07700000000',
        address: 'النجف',
        details: 'تأسيس ماء',
        when: DateTime(2027, 1, 5, 10),
        lead: 1800,
        enabled: true,
        audio: 'voice.m4a',
      );

      final restored = Booking.fromJson(booking.toJson());

      expect(restored.name, booking.name);
      expect(restored.phone, booking.phone);
      expect(restored.address, booking.address);
      expect(restored.details, booking.details);
      expect(restored.when, booking.when);
      expect(restored.lead, 1800);
      expect(restored.audio, 'voice.m4a');
    });

    test('legacy absolute audio path is migrated to a documents-relative name', () {
      final restored = Booking.fromJson({
        'id': '1712345678901234',
        'name': 'زبون',
        'when': DateTime(2027, 1, 5, 10).toIso8601String(),
        'audio': '/data/user/0/app/app_flutter/voice.m4a',
      });

      expect(restored.audio, 'voice.m4a');
      expect(restored.lead, 1800);
    });
  });

  group('Alarm identifier', () {
    test('IDs are stable and fit Android signed 32-bit alarm identifiers', () {
      final first = alarmIdFor('1712345678901234');
      final second = alarmIdFor('1712345678901234');

      expect(first, second);
      expect(first, greaterThan(0));
      expect(first, lessThanOrEqualTo(2147483647));
      expect(first, isNot(2147483647));
    });

    test('different booking IDs normally map to different alarm IDs', () {
      expect(
        alarmIdFor('booking-one'),
        isNot(alarmIdFor('booking-two')),
      );
    });
  });
}
