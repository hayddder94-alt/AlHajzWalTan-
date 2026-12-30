import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:intl/intl.dart';

class AppointmentAlertPage extends StatefulWidget {
  const AppointmentAlertPage({
    super.key,
    required this.name,
    required this.phone,
    required this.address,
    required this.details,
    required this.when,
    required this.onStop,
    required this.onSnooze,
    this.audioPath,
  });

  final String name;
  final String phone;
  final String address;
  final String details;
  final DateTime when;
  final String? audioPath;
  final Future<void> Function() onStop;
  final Future<void> Function(int minutes) onSnooze;

  @override
  State<AppointmentAlertPage> createState() => _AppointmentAlertPageState();
}

class _AppointmentAlertPageState extends State<AppointmentAlertPage> {
  final tts = FlutterTts();
  bool busy = false;
  String voiceStatus = '';

  @override
  void initState() {
    super.initState();
    if (widget.audioPath == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _speakDetails());
    } else {
      voiceStatus = 'يتم تشغيل التسجيل الصوتي مع التنبيه';
    }
  }

  Future<void> _speakDetails() async {
    final text = [
      widget.name,
      widget.phone,
      widget.address,
      widget.details,
    ].where((part) => part.trim().isNotEmpty).join('، ');
    if (text.isEmpty) return;
    try {
      try {
        await tts.setLanguage('ar-IQ');
      } catch (_) {
        await tts.setLanguage('ar');
      }
      await tts.setSpeechRate(0.45);
      await tts.speak(text);
      if (mounted) setState(() => voiceStatus = 'تتم قراءة تفاصيل الموعد');
    } catch (_) {
      if (mounted) {
        setState(() => voiceStatus = 'تعذر تشغيل القراءة الصوتية على هذا الهاتف');
      }
    }
  }

  Future<void> _stop() async {
    if (busy) return;
    setState(() => busy = true);
    await tts.stop();
    try {
      await widget.onStop();
    } catch (_) {
      if (mounted) {
        setState(() => busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر إيقاف التنبيه، حاول مرة أخرى')),
        );
      }
    }
  }

  Future<void> _snooze(int minutes) async {
    if (busy) return;
    setState(() => busy = true);
    await tts.stop();
    try {
      await widget.onSnooze(minutes);
    } catch (_) {
      if (mounted) {
        setState(() => busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تأجيل التنبيه، تحقق من أذونات Android')),
        );
      }
    }
  }

  @override
  void dispose() {
    tts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: ui.TextDirection.rtl,
    child: PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: const Color(0xfff4f7f6),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('تنبيه موعد مهم'),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Icon(
                Icons.notifications_active,
                size: 68,
                color: Color(0xff176b63),
              ),
              const SizedBox(height: 12),
              const Text(
                'حان وقت متابعة الموعد',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 18),
              Card(
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.name,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(DateFormat('yyyy/MM/dd - hh:mm a', 'en').format(widget.when)),
                      if (widget.phone.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text('الهاتف: ' + widget.phone),
                        ),
                      if (widget.address.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text('العنوان: ' + widget.address),
                        ),
                      if (widget.details.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Text(
                            widget.details,
                            style: const TextStyle(fontSize: 19),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                voiceStatus,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xff176b63)),
              ),
              if (widget.audioPath == null)
                OutlinedButton.icon(
                  onPressed: busy ? null : _speakDetails,
                  icon: const Icon(Icons.volume_up),
                  label: const Text('إعادة قراءة تفاصيل الموعد'),
                ),
              const SizedBox(height: 8),
              const Text(
                'تأجيل التنبيه',
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: busy ? null : () => _snooze(1),
                      child: const Text('دقيقة واحدة'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: busy ? null : () => _snooze(5),
                      child: const Text('5 دقائق'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: busy ? null : _stop,
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('إيقاف التنبيه وإنهاء'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
