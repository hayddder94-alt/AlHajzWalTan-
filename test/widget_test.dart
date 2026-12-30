import 'package:flutter_test/flutter_test.dart';
import 'package:alhajz_wal_tanbih/main.dart';
void main() {
  test('Booking JSON round trip keeps customer and appointment data', () {
    final b=Booking(id:'1',name:'أحمد',phone:'07700000000',
      address:'النجف',details:'تأسيس ماء',when:DateTime(2027,1,5,10),
      lead:30,enabled:true,audio:'/tmp/voice.m4a');
    final restored=Booking.fromJson(b.toJson());
    expect(restored.name,b.name);
    expect(restored.phone,b.phone);
    expect(restored.when,b.when);
    expect(restored.audio,b.audio);
  });
}
