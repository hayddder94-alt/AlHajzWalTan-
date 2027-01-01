import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class AppointmentAlertPage extends StatefulWidget {
  const AppointmentAlertPage({
    super.key,
    required this.when,
    required this.onStop,
    this.audioPath,
  });

  final DateTime when;
  final String? audioPath;
  final Future<void> Function() onStop;

  @override
  State<AppointmentAlertPage> createState() => _AppointmentAlertPageState();
}

class _AppointmentAlertPageState extends State<AppointmentAlertPage> {
  bool busy = false;

  Future<void> _stop() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await widget.onStop();
    } catch (_) {
      if (mounted) {
        setState(() => busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر إيقاف التذكير، حاول مرة أخرى')),
        );
      }
    }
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
              title: const Text('التذكير الصوتي'),
            ),
            body: SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        widget.audioPath == null
                            ? Icons.warning_amber_rounded
                            : Icons.volume_up_rounded,
                        size: 88,
                        color: const Color(0xff176b63),
                      ),
                      const SizedBox(height: 22),
                      const Text(
                        'حان وقت التذكير',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 27,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        DateFormat('yyyy/MM/dd - hh:mm a', 'en').format(widget.when),
                        style: const TextStyle(fontSize: 18),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        widget.audioPath == null
                            ? 'تعذر العثور على ملف التسجيل الصوتي'
                            : 'يتم تشغيل تسجيلك الصوتي الآن',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 17,
                          color: Color(0xff176b63),
                        ),
                      ),
                      const SizedBox(height: 34),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: busy ? null : _stop,
                          icon: const Icon(Icons.stop_circle_outlined),
                          label: const Padding(
                            padding: EdgeInsets.all(14),
                            child: Text('إيقاف الصوت والتذكير'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
