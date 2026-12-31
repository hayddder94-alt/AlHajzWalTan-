import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:alhajz_wal_tanbih/main.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
  });
  group('Appointment editor rendering', () {
    testWidgets('new appointment editor renders all primary controls', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Editor()));
      await tester.pumpAndSettle();

      expect(find.text('إضافة موعد'), findsOneWidget);
      expect(find.text('اسم الزبون *'), findsOneWidget);
      expect(find.text('رقم الهاتف'), findsOneWidget);
      expect(find.text('العنوان / المنطقة'), findsOneWidget);
      expect(find.text('تفاصيل العمل والملاحظات'), findsOneWidget);
      expect(find.text('حفظ الموعد'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('existing appointment editor loads saved values', (tester) async {
      final old = Booking(
        id: 'editor-test',
        name: 'زبون اختبار',
        phone: '07700000000',
        address: 'النجف',
        details: 'فحص محرر الموعد',
        when: DateTime.now().add(const Duration(days: 1)),
        lead: 300,
        enabled: true,
      );
      await tester.pumpWidget(MaterialApp(home: Editor(old: old)));
      await tester.pumpAndSettle();

      expect(find.text('تعديل الموعد'), findsOneWidget);
      expect(find.text('زبون اختبار'), findsOneWidget);
      expect(find.text('07700000000'), findsOneWidget);
      expect(find.text('فحص محرر الموعد'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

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
