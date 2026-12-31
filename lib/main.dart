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
import 'package:speech_to_text/speech_to_text.dart';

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

  AlarmSettings _settings(Booking b, DateTime at, {String? title, String? body}) {
    final summary = [b.address.trim(), b.details.trim()]
      .where((part) => part.isNotEmpty).join(' — ');
    return AlarmSettings(
      id: b.id == 'test_alarm' ? testAlarmId : alarmIdFor(b.id),
      dateTime: at,
      assetAudioPath: b.audio,
      loopAudio: true,
      vibrate: true,
      warningNotificationOnKill: false,
      androidFullScreenIntent: true,
      androidStopAlarmOnTermination: false,
      androidStaleAfter: const Duration(hours: 12),
      notificationSettings: NotificationSettings(
        title: title ?? 'موعد زبون: ' + b.name,
        body: body ?? (summary.isEmpty ? 'حان وقت متابعة الموعد' : summary),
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
    final ok = await Alarm.set(alarmSettings: _settings(b, at));
    if (!ok) throw StateError('تعذر تسجيل التنبيه في Android');
  }

  Future<void> cancel(Booking b) async {
    await Alarm.stop(alarmIdFor(b.id));
  }

  Future<void> snooze(Booking b, int minutes) async {
    final ok = await Alarm.set(
      alarmSettings: _settings(
        b,
        DateTime.now().add(Duration(minutes: minutes)),
        title: 'تأجيل موعد: ' + b.name,
        body: 'تم تأجيل التنبيه لمدة ' + minutes.toString() + ' دقيقة',
      ),
    );
    if (!ok) throw StateError('تعذر تأجيل التنبيه');
  }

  Future<void> test() async {
    final now = DateTime.now().add(const Duration(seconds: 5));
    final demo = Booking(
      id: 'test_alarm', name: 'اختبار التنبيه', phone: '', address: '',
      details: 'إذا ظهر هذا التنبيه وسمعت الصوت، فإن محرك التنبيهات يعمل.',
      when: now, lead: 0, enabled: true,
    );
    final ok = await Alarm.set(
      alarmSettings: _settings(
        demo, now,
        title: 'اختبار الحجز والتنبيه',
        body: 'سيظهر اختبار التنبيه خلال خمس ثوانٍ',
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
  String _leadLabel(int seconds) => seconds < 60 ? '$seconds ثانية' : seconds < 3600 ? '${seconds ~/ 60} دقيقة' : '${seconds ~/ 3600} ساعة';
  final store=Store(), alarms=AlarmService(), player=AudioPlayer();
  List<Booking> items=[]; bool loading=true; Timer? clock;
  DateTime now=DateTime.now();
  StreamSubscription<AlarmSet>? ringSubscription;
  StreamSubscription<AlarmEvent>? eventSubscription;
  int? activeAlarmId;
  bool alertRouteOpen=false;
  @override void initState(){super.initState();
    ringSubscription=Alarm.ringing.listen(_handleRinging);
    eventSubscription=Alarm.events.listen(_handleAlarmEvent);
    _load();
    clock=Timer.periodic(const Duration(seconds:30),(_){
      if(mounted)setState(()=>now=DateTime.now());});}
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
    final isTest=id==testAlarmId;
    Booking? found;
    if(!isTest){
      for(final item in items){
        if(alarmIdFor(item.id)==id){found=item;break;}
      }
    }
    if(found==null&&!isTest){await Alarm.stop(id);return;}
    final b=found??Booking(id:'test_alarm',name:'اختبار التنبيه',phone:'',
      address:'',details:'إذا ظهر هذا التنبيه وسمعت الصوت، فإن محرك التنبيهات يعمل.',
      when:DateTime.now(),lead:0,enabled:true);
    String? audioPath;
    if(b.audio!=null){
      final dir=await getApplicationDocumentsDirectory();
      final file=File(dir.path+'/'+b.audio!);
      if(await file.exists())audioPath=file.path;
    }
    if(!mounted||!Alarm.ringing.value.containsId(id))return;
    final nav=appNavigatorKey.currentState;
    if(nav==null)return;
    alertRouteOpen=true;
    await nav.push<void>(MaterialPageRoute(builder:(_)=>AppointmentAlertPage(
      name:b.name,phone:b.phone,address:b.address,details:b.details,
      when:b.when,audioPath:audioPath,
      onStop:()async{await Alarm.stop(id);},
      onSnooze:(minutes)async{
        if(isTest){
          await Alarm.set(alarmSettings:AlarmSettings(id:testAlarmId,
            dateTime:DateTime.now().add(Duration(minutes:minutes)),
            loopAudio:true,vibrate:true,androidFullScreenIntent:true,
            androidStopAlarmOnTermination:false,
            notificationSettings:const NotificationSettings(
              title:'اختبار مؤجل',body:'اختبار التنبيه المؤجل',
              stopButton:'إيقاف التنبيه'),
            volumeSettings:const VolumeSettings.fixed()));
        }else{await alarms.snooze(b,minutes);}
      })));
    alertRouteOpen=false;
    if(activeAlarmId==id)activeAlarmId=null;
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
      title:const Text('حذف الموعد؟'),content:Text('حذف موعد '+b.name+'؟'),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),
        child:const Text('إلغاء')),FilledButton(
        onPressed:()=>Navigator.pop(c,true),child:const Text('حذف'))]));
    if(yes!=true)return;
    await alarms.cancel(b);
    await _deleteAudio(b.audio);
    setState(()=>items.removeWhere((x)=>x.id==b.id));await store.save(items);
  }
  @override void dispose(){clock?.cancel();ringSubscription?.cancel();eventSubscription?.cancel();player.dispose();super.dispose();}
  @override Widget build(BuildContext c){
    final future=items.where((b)=>b.when.isAfter(now)).length;
    return Scaffold(appBar:AppBar(title:const Text('الحجز والتنبيه',
      style:TextStyle(fontWeight:FontWeight.bold)),actions:[
      IconButton(tooltip:'اختبار التنبيه',icon:const Icon(Icons.notifications_active_outlined),
        onPressed:_testAlarm)]),
      floatingActionButton:FloatingActionButton.extended(onPressed:()=>_edit(),
        icon:const Icon(Icons.add),label:const Text('موعد جديد')),
      body:loading?const Center(child:CircularProgressIndicator()):
      RefreshIndicator(onRefresh:_load,child:ListView(padding:
        const EdgeInsets.fromLTRB(15,8,15,90),children:[
        Container(padding:const EdgeInsets.all(18),
          decoration:BoxDecoration(color:const Color(0xff176b63),
            borderRadius:BorderRadius.circular(18)),
          child:Row(children:[const Expanded(child:Text('نظّم مواعيد عملك بسهولة',
            style:TextStyle(color:Colors.white,fontSize:18,fontWeight:FontWeight.bold))),
            Column(children:[Text('$future',style:const TextStyle(
              color:Colors.white,fontSize:27,fontWeight:FontWeight.bold)),
              const Text('مواعيد قادمة',style:TextStyle(color:Colors.white70))])])),
        const SizedBox(height:18),
        Row(children:[const Expanded(child:Text('المواعيد',
          style:TextStyle(fontWeight:FontWeight.bold,fontSize:19))),
          Text(items.length.toString()+' موعد')]),
        const SizedBox(height:8),
        if(items.isEmpty)const Card(child:Padding(padding:EdgeInsets.all(25),
          child:Text('لا توجد مواعيد. اضغط «موعد جديد» للبدء.',
            textAlign:TextAlign.center)))
        else ...items.map(_card),
      ])));
  }
  Widget _card(Booking b){
    final d=b.when.difference(now);
    final remaining=d.isNegative?'موعد سابق':(d.inDays>0?
      'متبقي '+d.inDays.toString()+' يوم و'+(d.inHours%24).toString()+' ساعة':
      d.inHours>0?'متبقي '+d.inHours.toString()+' ساعة و'+
      (d.inMinutes%60).toString()+' دقيقة':'متبقي '+d.inMinutes.toString()+' دقيقة');
    return Card(color:Colors.white,elevation:0,margin:const EdgeInsets.only(bottom:10),
      child:Padding(padding:const EdgeInsets.all(13),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[Expanded(child:Text(b.name,style:const TextStyle(
          fontWeight:FontWeight.bold,fontSize:17))),
          Switch(value:b.enabled,onChanged:(v)async{
            setState(()=>b.enabled=v);
            await store.save(items);
            try{
              if(v){await _prepareAlarmPermissions();await alarms.schedule(b);}
              else{await alarms.cancel(b);}
            }catch(e){
              if(mounted)ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content:Text('تعذر تحديث التنبيه: '+e.toString())));
            }
          }),
          PopupMenuButton<String>(onSelected:(v){if(v=='edit')_edit(b);
            if(v=='delete')_delete(b);},itemBuilder:(_)=>const[
            PopupMenuItem(value:'edit',child:Text('تعديل')),
            PopupMenuItem(value:'delete',child:Text('حذف'))])]),
        if(b.phone.isNotEmpty)Text('☎  '+b.phone),
        if(b.address.isNotEmpty)Text('⌖  '+b.address),
        if(b.details.isNotEmpty)Text(b.details),
        const Divider(),
        Text(DateFormat('yyyy/MM/dd - hh:mm a','en').format(b.when)),
        Row(children:[Expanded(child:Text(remaining,
          style:const TextStyle(color:Color(0xff176b63),fontWeight:FontWeight.w600))),
          if(b.audio!=null)IconButton(icon:const Icon(Icons.play_circle_outline),
            onPressed:()=>_playRecording(b)) ]),
        Text(b.enabled?'التنبيه قبل الموعد بـ '+_leadLabel(b.lead):
          'التنبيه متوقف',style:const TextStyle(color:Colors.grey,fontSize:12))
      ])));
  }
}

class Editor extends StatefulWidget {
  const Editor({super.key,this.old}); final Booking? old;
  @override State<Editor> createState()=>_EditorState();
}
class _EditorState extends State<Editor>{
  final keyForm=GlobalKey<FormState>();
  final name=TextEditingController(),phone=TextEditingController(),
    address=TextEditingController(),details=TextEditingController();
  final recorder=AudioRecorder();
  DateTime when=DateTime.now().add(const Duration(hours:1));
  int lead=1800;bool enabled=true,recording=false,listening=false;String? audio;
  final speech=SpeechToText();
  @override void initState(){super.initState();final b=widget.old;if(b!=null){
    name.text=b.name;phone.text=b.phone;address.text=b.address;
    details.text=b.details;when=b.when;lead=b.lead;enabled=b.enabled;audio=b.audio;}}
  Future<void> _date()async{final d=await showDatePicker(context:context,
    initialDate:when,firstDate:DateTime.now().subtract(const Duration(days:1)),
    lastDate:DateTime.now().add(const Duration(days:1095)));
    if(d!=null)setState(()=>when=DateTime(d.year,d.month,d.day,when.hour,when.minute));}
  Future<void> _time()async{final t=await showTimePicker(context:context,
    initialTime:TimeOfDay.fromDateTime(when));
    if(t!=null)setState(()=>when=DateTime(when.year,when.month,when.day,t.hour,t.minute));}
  Future<void> _dictate() async {
    if(listening){await speech.stop();if(mounted)setState(()=>listening=false);return;}
    if(recording){final p=await recorder.stop();setState((){recording=false;audio=p?.split('/').last??audio;});}
    final available=await speech.initialize(
      onStatus:(status){if(mounted)setState(()=>listening=status=='listening');},
      onError:(error){if(mounted)setState(()=>listening=false);});
    if(!available){if(mounted)ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content:Text('خدمة تحويل الكلام غير متاحة على الجهاز')));return;}
    final locales=await speech.locales();
    if(locales.isEmpty){if(mounted)ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content:Text('لا توجد لغة للتعرف على الكلام مثبتة')));return;}
    final arabic=locales.where((l)=>l.localeId.toLowerCase().startsWith('ar')).toList();
    if(arabic.isEmpty){if(mounted)ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content:Text('ثبت حزمة التعرف على الكلام باللغة العربية')));return;}
    final locale=arabic.firstWhere((l)=>l.localeId.toLowerCase()=='ar-iq',
      orElse:()=>arabic.first).localeId;
    await speech.listen(onResult:(result){details.text=result.recognizedWords;},
      listenOptions:SpeechListenOptions(localeId:locale,
        listenFor:const Duration(minutes:1),pauseFor:const Duration(seconds:3),
        listenMode:ListenMode.dictation,partialResults:true,onDevice:false));
    if(mounted)setState(()=>listening=speech.isListening);
  }
  Future<void> _record()async{
    if(recording){final p=await recorder.stop();setState(() { recording=false; audio=p?.split('/').last??audio; });return;}
    if(!await recorder.hasPermission()){if(mounted)ScaffoldMessenger.of(context)
      .showSnackBar(const SnackBar(content:Text('اسمح باستخدام الميكروفون')));return;}
    final dir=await getApplicationDocumentsDirectory();
    final path=dir.path+'/booking_'+DateTime.now().microsecondsSinceEpoch.toString()+'.m4a';
    await recorder.start(const RecordConfig(encoder:AudioEncoder.aacLc),path:path);
    setState(() { recording=true; audio=path.split('/').last; });
  }
  Future<void> _save()async{
    if(recording){final p=await recorder.stop();recording=false;if(p!=null)audio=p.split('/').last;}
    if(listening)await speech.stop();
    if(!keyForm.currentState!.validate())return;
    if(!when.isAfter(DateTime.now())){ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content:Text('اختر موعداً في المستقبل')));return;}
    Navigator.pop(context,Booking(id:widget.old?.id??
      DateTime.now().microsecondsSinceEpoch.toString(),name:name.text.trim(),
      phone:phone.text.trim(),address:address.text.trim(),details:details.text.trim(),
      when:when,lead:lead,enabled:enabled,audio:audio));}
  @override void dispose(){if(recording)recorder.stop();if(listening)speech.stop();recorder.dispose();
    name.dispose();phone.dispose();address.dispose();details.dispose();super.dispose();}
  @override Widget build(BuildContext c)=>Scaffold(
    appBar:AppBar(title:Text(widget.old==null?'إضافة موعد':'تعديل الموعد')),
    bottomNavigationBar:SafeArea(minimum:const EdgeInsets.all(15),
      child:FilledButton.icon(onPressed:_save,icon:const Icon(Icons.save),
        label:const Padding(padding:EdgeInsets.all(13),child:Text('حفظ الموعد')))),
    body:Form(key:keyForm,child:ListView(padding:const EdgeInsets.all(15),
      children:[
      const Text('بيانات الزبون',style:TextStyle(fontSize:17,fontWeight:FontWeight.bold)),
      const SizedBox(height:10),
      TextFormField(controller:name,decoration:const InputDecoration(
        labelText:'اسم الزبون *',prefixIcon:Icon(Icons.person_outline)),
        validator:(v)=>v==null||v.trim().isEmpty?'أدخل اسم الزبون':null),
      const SizedBox(height:10),
      TextField(controller:phone,keyboardType:TextInputType.phone,
        decoration:const InputDecoration(labelText:'رقم الهاتف',prefixIcon:Icon(Icons.phone))),
      const SizedBox(height:10),
      TextField(controller:address,decoration:const InputDecoration(
        labelText:'العنوان / المنطقة',prefixIcon:Icon(Icons.location_on_outlined))),
      const SizedBox(height:6),
      Wrap(spacing:6,runSpacing:4,children:[
        'النجف','الكوفة','المناذرة','الحيدرية'
      ].map((area)=>ChoiceChip(
        label:Text(area),
        selected:address.text==area,
        onSelected:(selected)=>setState(()=>address.text=selected?area:''),
      )).toList()),
      const SizedBox(height:10),
      TextField(controller:details,minLines:2,maxLines:4,decoration:
        const InputDecoration(labelText:'تفاصيل العمل والملاحظات',alignLabelWithHint:true)),
      const SizedBox(height:8),
      OutlinedButton.icon(onPressed:_dictate,
        icon:Icon(listening?Icons.stop_circle:Icons.mic),
        label:Text(listening?'إيقاف الإملاء الصوتي':'إملاء الملاحظات بالصوت')),
      const Text('يتطلب الإملاء خدمة التعرف على الكلام في الهاتف، وقد يحتاج إلى الإنترنت أو تنزيل حزمة اللغة العربية.',
        style:TextStyle(fontSize:12,color:Colors.grey)),
      const SizedBox(height:20),
      const Text('موعد العمل',style:TextStyle(fontSize:17,fontWeight:FontWeight.bold)),
      const SizedBox(height:10),
      Row(children:[Expanded(child:OutlinedButton.icon(onPressed:_date,
        icon:const Icon(Icons.calendar_month),
        label:Text(DateFormat('yyyy/MM/dd','en').format(when)))),
        const SizedBox(width:8),Expanded(child:OutlinedButton.icon(onPressed:_time,
        icon:const Icon(Icons.access_time),
        label:Text(DateFormat('hh:mm a','en').format(when))))]),
      const SizedBox(height:10),
      DropdownButtonFormField<int>(value:lead,decoration:
        const InputDecoration(labelText:'التذكير قبل الموعد'),
        items:const[DropdownMenuItem(value:15,child:Text('15 ثانية')),
          DropdownMenuItem(value:300,child:Text('5 دقائق')),
          DropdownMenuItem(value:1800,child:Text('30 دقيقة')),
          DropdownMenuItem(value:3600,child:Text('ساعة'))],
        onChanged:(v)=>setState(()=>lead=v??1800)),
      SwitchListTile(title:const Text('تفعيل التنبيه'),value:enabled,
        onChanged:(v)=>setState(()=>enabled=v)),
      const SizedBox(height:12),
      Card(child:ListTile(leading:Icon(recording?Icons.stop:Icons.mic,
        color:recording?Colors.red:Colors.teal),
        title:Text(recording?'إيقاف التسجيل':'تسجيل ملاحظة صوتية'),
        subtitle:Text(recording?'جارٍ التسجيل...':audio==null?
          'سجّل تفاصيل العمل بصوتك':'يوجد تسجيل محفوظ'),
        onTap:_record,trailing:IconButton(onPressed:_record,
          icon:Icon(recording?Icons.stop:Icons.fiber_manual_record))))
    ])));
}
