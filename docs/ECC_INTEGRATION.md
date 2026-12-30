# تكامل ECC مع الحجز والتنبيه

## ما الذي أُضيف؟
- مرجع موثق إلى مستودع ECC الرسمي: https://github.com/affaan-m/ECC
- إرشادات تثبيت ECC كإضافة Codex أصلية في بيئة المطوّر.
- قواعد تطوير داخل AGENTS.md لدورة التخطيط وTDD والتنفيذ ومراجعة التغييرات والتحقق.
- وظيفة AgentShield ضمن GitHub Actions لفحص إعدادات الوكلاء وMCP والخطافات والأسرار والصلاحيات.

## التثبيت في Codex
نفّذ في بيئة Codex التي تستخدمها لتطوير المستودع:

```bash
codex plugin marketplace add affaan-m/ECC
codex plugin add ecc@ecc
codex plugin list --json
```

للتحديث:
```bash
codex plugin marketplace upgrade ecc
codex plugin add ecc@ecc
```

هذه الخطوات تثبّت الإضافة في بيئة Codex نفسها؛ لا يمكن لملفات GitHub وحدها تثبيت إضافة على جهاز المطوّر أو داخل حساب ChatGPT. لا تضف طريقة المزامنة القديمة فوق الإضافة الأصلية. راجع تعليمات ECC الرسمية قبل تفعيل hooks أو إعداد MCP.

## ما الذي يفحصه AgentShield؟
الفحص في CI مخصص لأسطح إعدادات الوكلاء: ملفات الوكلاء والمهارات، hooks، إعدادات MCP، الصلاحيات، وبعض أنماط الأسرار. مستوى الفشل مضبوط على medium فما فوق.

## ما الذي لا يفحصه؟
- ليس بديلاً عن Flutter analyze أو flutter test أو بناء APK.
- لا يثبت أن منبهات Android تعمل على شاشة القفل أو بعد إعادة التشغيل.
- لا يعني أن كل 329 مهارة و72 وكيلاً قد تم استدعاؤها في كل تغيير.
- لا يمثل تدقيقاً أمنياً شاملاً لكود التطبيق أو اعتمادياته.

## بوابات الجودة الحالية
- dart format
- flutter analyze
- flutter test --coverage
- flutter build apk --release
- AgentShield security scan

## مبدأ الأمان
استخدم مصادر ECC الرسمية فقط. راجع أي hooks أو MCP servers قبل منحها الثقة، ولا تخزن مفاتيح التوقيع أو بيانات الزبائن في المستودع. نتائج AgentShield تُعامل كمدخلات للمراجعة وليست تصريحاً تلقائياً بتطبيق إصلاحات.
