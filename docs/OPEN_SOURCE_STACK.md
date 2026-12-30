# المصادر والمكونات مفتوحة المصدر

تم اختيار المكتبات التالية لأنها تخدم متطلبات التطبيق مباشرة، مع تجنب إضافة خدمات سحابية غير مطلوبة.

| المكتبة | الإصدار المحدد في المشروع | الدور |
|---|---:|---|
| [alarm](https://github.com/gdelataillade/alarm) | 5.15.0 | جدولة المنبهات الأصلية، تشغيل الصوت والاهتزاز، شاشة القفل، إعادة الجدولة بعد إعادة التشغيل، والتأجيل |
| [flutter_local_notifications](https://github.com/MaikuB/flutter_local_notifications) | 19.4.2 | طلب أذونات الإشعارات والمنبهات الدقيقة وملء الشاشة، وإلغاء تنبيهات النسخة السابقة |
| [flutter_tts](https://github.com/dlutton/flutter_tts) | 4.2.5 | قراءة بيانات الموعد عند عدم وجود تسجيل صوتي |
| [speech_to_text](https://github.com/csdcorp/speech_to_text) | 7.5.0 | إملاء ملاحظات العمل باللغة العربية عبر خدمة التعرف على الكلام في الجهاز |
| [record](https://github.com/llfbandit/record) | 6.1.1 | تسجيل الملاحظات الصوتية محلياً |
| [audioplayers](https://github.com/bluefireteam/audioplayers) | 6.5.0 | تشغيل التسجيل من بطاقة الموعد |
| [shared_preferences](https://github.com/flutter/packages) | 2.5.3 | حفظ بيانات المواعيد محلياً |
| [path_provider](https://github.com/flutter/packages) | 2.1.5 | تحديد مجلد ملفات التطبيق الخاص للتسجيلات |
| [intl](https://github.com/dart-lang/i18n) | 0.20.2 | تنسيق التاريخ والوقت |

## لماذا اختير alarm؟

الحزمة تعالج مشكلة أساسية في التطبيقات التي تعتمد على إشعار عادي: تشغيل المنبه عبر Android AlarmManager وخدمة foreground، مع دعم الإقلاع من جديد وإعادة جدولة المواعيد، وقراءة حالة المنبهات والأحداث التي يقررها النظام. كما تدعم استخدام ملف صوتي محلي من مجلد التطبيق كصوت للمنبه.

المصدر: https://pub.dev/packages/alarm
المستودع: https://github.com/gdelataillade/alarm
الرخصة: MIT.

## ملاحظات الترخيص والسياسات

- alarm وflutter_tts وaudioplayers منشورة برخصة MIT.
- flutter_local_notifications وspeech_to_text وrecord وshared_preferences منشورة برخصة BSD-3-Clause.
- يجب الاحتفاظ بإشعارات حقوق النشر ونصوص الرخص الأصلية ضمن أي توزيع يتطلب ذلك.
- إذن USE_FULL_SCREEN_INTENT خاضع لسياسات Android ومتجر Google Play؛ وجوده في Manifest لا يضمن منحه لكل التطبيقات أو الأجهزة.
- لا يتم تضمين مفاتيح توقيع أو أسرار داخل المستودع.
