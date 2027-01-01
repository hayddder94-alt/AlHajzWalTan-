import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:alhajz_wal_tanbih/main.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
  });

  group('Voice reminder editor', () {
    testWidgets('new reminder shows recording and exact date/time controls only',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Editor()));
      await tester.pumpAndSettle();

      expect(find.text('تذكير صوتي جديد'), findsOneWidget);
      expect(find.text('بدء التسجيل'), findsOneWidget);
      expect(find.text('وقت التذكير'), findsOneWidget);
      expect(find.text('حفظ التذكير'), findsOneWidget);
      expect(find.text('اسم الزبون *'), findsNothing);
      expect(find.text('رقم الهاتف'), findsNothing);
      expect(find.text('العنوان / المنطقة'), findsNothing);
      expect(find.text('إملاء الملاحظات بالصوت'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('existing reminder loads its date and remains editable',
        (tester) async {
      final old = Booking(
        id: 'reminder-editor-test',
        name: '',
        phone: '',
        address: '',
        details: '',
        when: DateTime.now().add(const Duration(days: 1)),
        lead: 0,
        enabled: true,
        audio: 'voice.m4a',
      );
      await tester.pumpWidget(MaterialApp(home: Editor(old: old)));
      await tester.pumpAndSettle();

      expect(find.text('تعديل التذكير'), findsOneWidget);
      expect(find.text('تم إرفاق تسجيل صوتي بهذا التذكير'), findsOneWidget);
      expect(find.text('حفظ التذكير'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('cannot save a reminder without a voice recording',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Editor()));
      await tester.tap(find.text('حفظ التذكير'));
      await tester.pump();

      expect(find.text('سجّل الصوت أولاً قبل حفظ التذكير'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Reminder persistence', () {
    test('JSON round trip keeps reminder time and audio reference', () {
      final reminder = Booking(
        id: '1712345678901234',
        name: '',
        phone: '',
        address: '',
        details: '',
        when: DateTime(2027, 1, 5, 10),
        lead: 0,
        enabled: true,
        audio: 'voice.m4a',
      );

      final restored = Booking.fromJson(reminder.toJson());

      expect(restored.when, reminder.when);
      expect(restored.lead, 0);
      expect(restored.audio, 'voice.m4a');
      expect(restored.enabled, isTrue);
    });

    test('legacy absolute audio path is normalized to a local file name', () {
      final restored = Booking.fromJson({
        'id': '1712345678901234',
        'name': '',
        'when': DateTime(2027, 1, 5, 10).toIso8601String(),
        'audio': '/data/user/0/app/app_flutter/voice.m4a',
        'lead': 0,
      });

      expect(restored.audio, 'voice.m4a');
      expect(restored.lead, 0);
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

    test('different reminder IDs normally map to different alarm IDs', () {
      expect(
        alarmIdFor('reminder-one'),
        isNot(alarmIdFor('reminder-two')),
      );
    });
  });
}
