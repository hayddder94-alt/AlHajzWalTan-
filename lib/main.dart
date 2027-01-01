import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:alarm/alarm.dart';
import 'package:alarm/utils/alarm_set.dart';
import 'package:audioplayers/audioplayers.dart';
import 'appointment_alert_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';

final notices = FlutterLocalNotificationsPlugin();
final appNavigatorKey = GlobalKey<NavigatorState>();
const int testAlarmId = 2147483647;
const _key = 'appointments_v1';
const _alarmMigrationKey = 'alarm_engine_migrated_v1';

int alarmIdFor(String value) {
  var hash = 0x811c9dc5 & 0x7fffffff;
  for (final unit in value.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0x7fffffff;
  }
  if (hash == 0) return 2;
  if (hash == testAlarmId) return testAlarmId - 1;
  return hash;
}

String? _storedAudioName(dynamic value) {
  if (value is! String || value.trim().isEmpty) return null;
  return value.split('/').last;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('en');

  // Keep a visible diagnostic screen instead of a blank route when a widget
  // throws during build. The details are shown on-device for troubleshooting.
  ErrorWidget.builder = (FlutterErrorDetails details) {
    final message = details.exceptionAsString();
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Material(
        color: const Color(0xfff5f7f6),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline, color: Colors.red, size: 48),
                  const SizedBox(height: 12),
                  const Text(
                    'حدث خطأ أثناء فتح الصفحة',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'أغلق هذه الصفحة وارجع للرئيسية. أرسل صورة لهذه الرسالة لفحص سبب المشكلة.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  SelectableText(message, textDirection: ui.TextDirection.ltr),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  };
  await notices.initialize(const InitializationSettings(
    android: AndroidInitializationSettings('@mipmap/ic_launcher')),
    );
  await Alarm.init();
  runApp(const App());
}

class Booking {
  Booking({required this.id, required this.name, required this.phone,
    required this.address, required this.details, required this.when,
    required this.lead, required this.enabled, this.audio});
  final String id;
  String name, phone, address, details;
  DateTime when;
  int lead;
  bool enabled;
  String? audio;
  Map<String, dynamic> toJson() => {'id':id,'name':name,'phone':phone,
    'address':address,'details':details,'when':when.toIso8601String(),
    'lead':lead,'enabled':enabled,'audio':audio};
  factory Booking.fromJson(Map<String,dynamic> j) => Booking(
    id:j['id'],name:j['name']??'',phone:j['phone']??'',
    address:j['address']??'',details:j['details']??'',
    when:DateTime.parse(j['when']),lead:j['lead']??1800,
    enabled:j['enabled']??true,audio:_storedAudioName(j['audio']));
}

class Store {
  Future<List<Booking>> load() async {
    final p=await SharedPreferences.getInstance(), raw=p.getString(_key);
    if(raw==null)return [];
    try { return (jsonDecode(raw) as List).map((e)=>
      Booking.fromJson(Map<String,dynamic>.from(e))).toList(); }
    catch(_){return [];}
  }
  Future<void> save(List<Booking> b) async {
    final p=await SharedPreferences.getInstance();
    await p.setString(_key,jsonEncode(b.map((e)=>e.toJson()).toList()));
  }
}

class AlarmService {
  Future<void> permissions() async {
    final android = notices.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
    await android?.requestExactAlarmsPermission();
    await android?.requestFullScreenIntentPermission();
  }

  Future<AlarmSettings> _settings(
    Booking b,
    DateTime at, {
    String? title,
    String? body,
  }) async {
    String? audioPath;
    if (b.audio != null) {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/${b.audio}');
      if (!await file.exists()) {
        throw StateError('ملف التسجيل الصوتي غير موجود');
      }
      audioPath = file.path;
    }

    return AlarmSettings(
      id: b.id == 'test_alarm' ? testAlarmId : alarmIdFor(b.id),
      dateTime: at,
      assetAudioPath: audioPath,
      loopAudio: true,
      vibrate: true,
      warningNotificationOnKill: false,
      androidFullScreenIntent: true,
      androidStopAlarmOnTermination: false,
      androidStaleAfter: const Duration(hours: 12),
      notificationSettings: NotificationSettings(
        title: title ?? 'تذكير صوتي',
        body: body ?? 'حان وقت تشغيل التسجيل الصوتي',
        stopButton: 'إيقاف التنبيه',
      ),
      volumeSettings: const VolumeSettings.fixed(),
    );
  }

  Future<void> schedule(Booking b) async {
    final id = b.id == 'test_alarm' ? testAlarmId : alarmIdFor(b.id);
    final at = b.when.subtract(Duration(seconds: b.lead));
    if (!b.enabled) {
      await Alarm.stop(id);
      return;
    }
    if (Alarm.ringing.value.containsId(id)) return;
    if (!at.isAfter(DateTime.now())) {
      await Alarm.stop(id);
      return;
    }
    final ok = await Alarm.set(alarmSettings: await _settings(b, at));
    if (!ok) throw StateError('تعذر تسجيل التنبيه في Android');
  }

  Future<void> cancel(Booking b) async {
    await Alarm.stop(alarmIdFor(b.id));
  }

  Future<void> snooze(Booking b, int minutes) async {
    final ok = await Alarm.set(
      alarmSettings: await _settings(
        b,
        DateTime.now().add(Duration(minutes: minutes)),
        title: 'تذكير صوتي مؤجل',
        body: 'تم تأجيل تشغيل التسجيل لمدة ${minutes.toString()} دقيقة',
      ),
    );
    if (!ok) throw StateError('تعذر تأجيل التنبيه');
  }

  Future<void> test() async {
    final now = DateTime.now().add(const Duration(seconds: 5));
    final demo = Booking(
      id: 'test_alarm',
      name: '',
      phone: '',
      address: '',
      details: '',
      when: now,
      lead: 0,
      enabled: true,
    );
    final ok = await Alarm.set(
      alarmSettings: await _settings(
        demo,
        now,
        title: 'اختبار التنبيه',
        body: 'اختبار صوت التنبيه',
      ),
    );
    if (!ok) throw StateError('تعذر تشغيل اختبار التنبيه');
  }
}

class App extends StatelessWidget {
  const App({super.key});
  @override Widget build(BuildContext c)=>MaterialApp(
    title:'الحجز والتنبيه',debugShowCheckedModeBanner:false,
    theme:ThemeData(useMaterial3:true,
      colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xff176b63)),
      scaffoldBackgroundColor:const Color(0xfff5f7f6)),
    navigatorKey:appNavigatorKey,
    home:const Directionality(textDirection:ui.TextDirection.rtl,child:Home()));
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override State<Home> createState()=>_HomeState();
}
class _HomeState extends State<Home> {
  final store=Store(), alarms=AlarmService(), player=AudioPlayer();
  List<Booking> items=[]; bool loading=true;
  StreamSubscription<AlarmSet>? ringSubscription;
  StreamSubscription<AlarmEvent>? eventSubscription;
  int? activeAlarmId;
  bool alertRouteOpen=false;
  @override void initState(){super.initState();
    ringSubscription=Alarm.ringing.listen(_handleRinging);
    eventSubscription=Alarm.events.listen(_handleAlarmEvent);
    _load();}
  Future<void> _load() async {
    final list=await store.load(); if(!mounted)return;
    setState(() { items=list; loading=false; });
    final prefs=await SharedPreferences.getInstance();
    if(prefs.getBool(_alarmMigrationKey)!=true){
      await notices.cancelAll();
      await prefs.setBool(_alarmMigrationKey,true);
    }
    var failedSchedules=0;
    for(final b in list){
      try{await alarms.schedule(b);}catch(_){failedSchedules++;}
    }
    if(failedSchedules>0&&mounted){
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content:Text('تعذر إعداد '+
          failedSchedules.toString()+
          ' تنبيه. راجع أذونات المنبهات الدقيقة وملء الشاشة.')));
    }
    _handleRinging(Alarm.ringing.value);
  }
  void _handleAlarmEvent(AlarmEvent event){
    if(!mounted)return;
    String? message;
    if(event is AlarmDropped){
      message='تعذر تشغيل تنبيه قديم بعد إعادة تشغيل الهاتف.';
    }else if(event is AlarmMoved && event.cause==AlarmEventCause.platformRefusal){
      message='أعاد Android جدولة أحد التنبيهات بسبب قيود النظام.';
    }
    if(message!=null)ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content:Text(message)));
  }
  void _handleRinging(AlarmSet set){
    if(!mounted||loading)return;
    if(activeAlarmId!=null&&!set.containsId(activeAlarmId!)){
      activeAlarmId=null;
      final nav=appNavigatorKey.currentState;
      if(alertRouteOpen&&nav!=null&&nav.canPop())nav.pop();
      alertRouteOpen=false;
    }
    if(set.alarms.isEmpty)return;
    final current=set.alarms.first;
    if(activeAlarmId==current.id)return;
    activeAlarmId=current.id;
    WidgetsBinding.instance.addPostFrameCallback((_){
      if(mounted)_openAlert(current.id);
    });
  }
  Future<void> _openAlert(int id) async {
    final isTest = id == testAlarmId;
    Booking? found;
    if (!isTest) {
      for (final item in items) {
        if (alarmIdFor(item.id) == id) {
          found = item;
          break;
        }
      }
    }
    if (found == null && !isTest) {
      await Alarm.stop(id);
      return;
    }
    final b = found ??
        Booking(
          id: 'test_alarm',
          name: '',
          phone: '',
          address: '',
          details: '',
          when: DateTime.now(),
          lead: 0,
          enabled: true,
        );
    String? audioPath;
    if (b.audio != null) {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/${b.audio}');
      if (await file.exists()) audioPath = file.path;
    }
    if (!mounted || !Alarm.ringing.value.containsId(id)) return;
    final nav = appNavigatorKey.currentState;
    if (nav == null) return;
    alertRouteOpen = true;
    await nav.push<void>(
      MaterialPageRoute(
        builder: (_) => AppointmentAlertPage(
          when: b.when,
          audioPath: audioPath,
          onStop: () async => Alarm.stop(id),
        ),
      ),
    );
    alertRouteOpen = false;
    if (activeAlarmId == id) activeAlarmId = null;
  }

  Future<void> _deleteAudio(String? name)async{
    if(name==null)return;
    try{
      final dir=await getApplicationDocumentsDirectory();
      final file=File(dir.path+'/'+name);
      if(await file.exists())await file.delete();
    }catch(_){}
  }
  Future<void> _playRecording(Booking b)async{
    if(b.audio==null)return;
    final dir=await getApplicationDocumentsDirectory();
    final file=File(dir.path+'/'+b.audio!);
    if(!await file.exists())return;
    await player.stop();
    await player.play(DeviceFileSource(file.path));
  }
  Future<void> _prepareAlarmPermissions() async {
    final prefs=await SharedPreferences.getInstance();
    if(prefs.getBool('alarm_permissions_explained')==true){
      await alarms.permissions();
      return;
    }
    final accepted=await showDialog<bool>(
      context:context,
      builder:(dialogContext)=>AlertDialog(
        title:const Text('السماح بالتنبيهات'),
        content:const Text(
          'حتى يصلك تذكير الموعد عند إغلاق التطبيق أو قفل الشاشة، يحتاج التطبيق إلى إذن الإشعارات والمنبهات الدقيقة وملء الشاشة. قد ينقلك Android إلى صفحة الإعدادات لإكمال السماح.',
        ),
        actions:[
          TextButton(
            onPressed:()=>Navigator.pop(dialogContext,false),
            child:const Text('لاحقاً'),
          ),
          FilledButton(
            onPressed:()=>Navigator.pop(dialogContext,true),
            child:const Text('متابعة'),
          ),
        ],
      ),
    );
    if(accepted==true){
      await prefs.setBool('alarm_permissions_explained',true);
      await alarms.permissions();
    }
  }
  Future<void> _testAlarm()async{
    try{
      await _prepareAlarmPermissions();
      await alarms.test();
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content:Text('سيبدأ اختبار التنبيه بعد 5 ثوانٍ')));
    }catch(e){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content:Text('تعذر اختبار التنبيه: '+e.toString())));
    }
  }
  Future<void> _edit([Booking? old]) async {
    final b=await Navigator.push<Booking>(context,MaterialPageRoute(
      builder:(_)=>Editor(old:old)));
    if(b==null)return;
    setState((){final i=items.indexWhere((x)=>x.id==b.id);
      if(i<0){items.add(b);}else{items[i]=b;}
      items.sort((a,b)=>a.when.compareTo(b.when));});
    await store.save(items);
    if(old?.audio!=null&&old!.audio!=b.audio)await _deleteAudio(old.audio);
    try{
      if(b.enabled)await _prepareAlarmPermissions();
      await alarms.schedule(b);
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content:Text('تم حفظ الموعد وجدولة التنبيه')));
    }catch(e){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content:Text('حُفظ الموعد لكن تعذر جدولة التنبيه: '+e.toString())));
    }
  }
  Future<void> _delete(Booking b) async {
    final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:const Text('حذف التذكير؟'),content:const Text('هل تريد حذف هذا التذكير الصوتي؟'),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),
        child:const Text('إلغاء')),FilledButton(
        onPressed:()=>Navigator.pop(c,true),child:const Text('حذف'))]));
    if(yes!=true)return;
    await alarms.cancel(b);
    await _deleteAudio(b.audio);
    setState(()=>items.removeWhere((x)=>x.id==b.id));await store.save(items);
  }
  @override void dispose(){ringSubscription?.cancel();eventSubscription?.cancel();player.dispose();super.dispose();}
  @override Widget build(BuildContext c) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'التذكير الصوتي',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.mic),
        label: const Text('تذكير جديد'),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(15, 18, 15, 90),
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: const Color(0xff176b63),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.mic, color: Colors.white, size: 32),
                        SizedBox(height: 10),
                        Text(
                          'سجّل صوتك وحدد وقت التذكير',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 5),
                        Text(
                          'سيتم تشغيل التسجيل تلقائياً عند حلول الوقت.',
                          style: TextStyle(color: Colors.white70),
      Widget _card(Booking b) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.record_voice_over, color: Color(0xff176b63)),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'تذكير صوتي',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                  ),
                ),
                Switch(
                  value: b.enabled,
                  onChanged: (value) async {
                    setState(() => b.enabled = value);
                    await store.save(items);
                    try {
                      if (value) {
                        await _prepareAlarmPermissions();
                        await alarms.schedule(b);
                      } else {
                        await alarms.cancel(b);
                      }
                    } catch (e) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('تعذر تحديث التذكير: $e')),
                        );
                      }
                    }
                  },
                ),
                PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'edit') _edit(b);
                    if (value == 'delete') _delete(b);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('تعديل')),
                    PopupMenuItem(value: 'delete', child: Text('حذف')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.calendar_month, size: 19),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    DateFormat('yyyy/MM/dd - hh:mm a', 'en').format(b.when),
                    style: const TextStyle(fontSize: 16),
                  ),
                ),
                IconButton(
                  tooltip: 'استماع إلى التسجيل',
                  onPressed: b.audio == null ? null : () => _playRecording(b),
                  icon: const Icon(Icons.play_circle_fill, size: 30),
                ),
              ],
            ),
            Text(
              b.enabled ? 'سيعمل التذكير في الوقت المحدد' : 'التذكير متوقف',
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class Editor extends StatefulWidget {
  const Editor({super.key, this.old});
  final Booking? old;

  @override
  State<Editor> createState() => _EditorState();
}

class _EditorState extends State<Editor> {
  final recorder = AudioRecorder();
  DateTime when = DateTime.now().add(const Duration(hours: 1));
  bool enabled = true;
  bool recording = false;
  String? audio;

  @override
  void initState() {
    super.initState();
    final old = widget.old;
    if (old != null) {
      when = old.when;
      enabled = old.enabled;
      audio = old.audio;
    }
  }

  Future<void> _date() async {
    final today = DateTime.now();
    final firstDate = DateTime(today.year, today.month, today.day);
    final selected = await showDatePicker(
      context: context,
      initialDate: when.isBefore(firstDate) ? firstDate : when,
      firstDate: firstDate,
      lastDate: DateTime.now().add(const Duration(days: 1095)),
    );
    if (selected != null) {
      setState(() {
        when = DateTime(
          selected.year,
          selected.month,
          selected.day,
          when.hour,
          when.minute,
        );
      });
    }
  }

  Future<void> _time() async {
    final selected = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(when),
    );
    if (selected != null) {
      setState(() {
        when = DateTime(
          when.year,
          when.month,
          when.day,
          selected.hour,
          selected.minute,
        );
      });
    }
  }

  Future<void> _record() async {
    if (recording) {
      try {
        final path = await recorder.stop();
        if (!mounted) return;
        setState(() {
          recording = false;
          audio = path?.split('/').last;
        });
      } catch (error) {
        if (mounted) {
          setState(() => recording = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('تعذر إيقاف التسجيل: $error')),
          );
        }
      }
      return;
    }

    try {
      if (!await recorder.hasPermission()) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('اسمح للتطبيق باستخدام الميكروفون')),
          );
        }
        return;
      }
      final dir = await getApplicationDocumentsDirectory();
      final path =
          '${dir.path}/reminder_${DateTime.now().microsecondsSinceEpoch}.m4a';
      await recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: path,
      );
      if (mounted) {
        setState(() {
          recording = true;
          audio = path.split('/').last;
        });
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر بدء التسجيل: $error')),
        );
      }
    }
  }

  Future<void> _save() async {
    if (recording) {
      try {
        final path = await recorder.stop();
        recording = false;
        if (path != null) audio = path.split('/').last;
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('تعذر حفظ التسجيل: $error')),
          );
        }
        return;
      }
    }

    if (audio == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('سجّل الصوت أولاً قبل حفظ التذكير')),
      );
      return;
    }
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$audio');
    if (!await file.exists() || await file.length() == 0) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('التسجيل غير صالح. أعد التسجيل')),
        );
      }
      return;
    }
    if (!when.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اختر وقتاً في المستقبل')),
      );
      return;
    }

    if (!mounted) return;
    Navigator.pop(
      context,
      Booking(
        id: widget.old?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
        name: '',
        phone: '',
        address: '',
        details: '',
        when: when,
        lead: 0,
        enabled: enabled,
        audio: audio,
      ),
    );
  }

  @override
  void dispose() {
    if (recording) recorder.stop();
    recorder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(widget.old == null ? 'تذكير صوتي جديد' : 'تعديل التذكير'),
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.all(15),
          child: FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save),
            label: const Padding(
              padding: EdgeInsets.all(13),
              child: Text('حفظ التذكير'),
            ),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    Icon(
                      recording ? Icons.mic : Icons.mic_none,
                      size: 54,
                      color: recording ? Colors.red : const Color(0xff176b63),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      recording
                          ? 'جارٍ تسجيل صوتك...'
                          : audio == null
                              ? 'سجّل الرسالة الصوتية التي تريد سماعها لاحقاً'
                              : 'تم إرفاق تسجيل صوتي بهذا التذكير',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _record,
                        icon: Icon(recording ? Icons.stop : Icons.fiber_manual_record),
                        label: Text(recording ? 'إنهاء التسجيل' : 'بدء التسجيل'),
                      ),
                    ),
                    if (audio != null && !recording)
                      TextButton.icon(
                        onPressed: () => setState(() => audio = null),
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('إزالة التسجيل'),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'وقت التذكير',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _date,
                    icon: const Icon(Icons.calendar_month),
                    label: Text(DateFormat('yyyy/MM/dd', 'en').format(when)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _time,
                    icon: const Icon(Icons.access_time),
                    label: Text(DateFormat('hh:mm a', 'en').format(when)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('تفعيل التذكير'),
              value: enabled,
              onChanged: (value) => setState(() => enabled = value),
            ),
            const SizedBox(height: 8),
            const Text(
              'عند حلول الوقت المحدد، سيظهر التنبيه ويُشغّل التسجيل الصوتي تلقائياً.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey),
            ),
          ],
        ),
      );
}
