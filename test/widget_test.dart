import 'package:flutter_test/flutter_test.dart';
import 'package:alhajz_wal_tanbih/main.dart';

void main() {
  testWidgets('shows the Arabic app welcome screen', (tester) async {
    await tester.pumpWidget(const AlHajzWalTanbihApp());

    expect(find.text('الحجز والتنبيه'), findsOneWidget);
    expect(find.text('حجوزاتك وتنبيهاتك في مكان واحد'), findsOneWidget);
  });
}
