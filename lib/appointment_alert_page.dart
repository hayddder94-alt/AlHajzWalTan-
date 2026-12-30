import 'dart:io';
import 'dart:ui' as ui;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

class AppointmentAlertPage extends StatefulWidget {
  const AppointmentAlertPage({
    super.key,
    required this.name,
    required this.phone,
    required this.address,
    required this.details,
    this.audioPath,
    required this.onSnooze,
  });
  final String name;
  final String phone;
  final String address;
  final String details;
  final String? audioPath;
  final Future<void> Function(int minutes) onSnooze;

  @override
  State<AppointmentAlertPage> createState() => _AppointmentAlertPageState();
}

class _AppointmentAlertPageState extends State<AppointmentAlertPage> {
  final player = AudioPlayer();
  String status = 'تنبيه موعد';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => playVoice());
  }

  Future<void> playVoice() async {
    final path = widget.audioPath;
    if (path == null || !await File(path).exists()) {
      if (mounted) setState(() => status = 'لا يوجد تسجيل صوتي لهذا الموعد');
      return;
    }
    try {
      await player.play(DeviceFileSource(path));
      if (mounted) setState(() => status = 'يتم تشغيل الملاحظة الصوتية');
    } catch (_) {
      if (mounted) setState(() => status = 'تعذر تشغيل التسجيل');
    }
  }

  @override
  void dispose() {
    player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: ui.TextDirection.rtl,
    child: Scaffold(
    backgroundColor: const Color(0xfff4f7f6),
    appBar: AppBar(title: const Text('تنبيه موعد مهم')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Icon(Icons.notifications_active, size: 68, color: Color(0xff176b63)),
          const SizedBox(height: 12),
          const Text('حان وقت متابعة الموعد',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 18),
          Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                  if (widget.phone.isNotEmpty) Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text('الهاتف: ' + widget.phone)),
                  if (widget.address.isNotEmpty) Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text('العنوان: ' + widget.address)),
                  if (widget.details.isNotEmpty) Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(widget.details, style: const TextStyle(fontSize: 19))),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(status, textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xff176b63))),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: playVoice,
            icon: const Icon(Icons.play_arrow),
            label: const Text('تشغيل التسجيل الصوتي'),
          ),
          Row(children: [
            Expanded(child: OutlinedButton(
              onPressed: () async { await widget.onSnooze(1); if (mounted) Navigator.pop(context); },
              child: const Text('تأجيل دقيقة'))),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton(
              onPressed: () async { await widget.onSnooze(5); if (mounted) Navigator.pop(context); },
              child: const Text('تأجيل 5 دقائق'))),
          ]),
          OutlinedButton.icon(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.check),
            label: const Text('تمت مراجعة الموعد'),
          ),
        ],
      ),
    ),
  ));
}
