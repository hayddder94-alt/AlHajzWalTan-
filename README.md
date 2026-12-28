# الحجز والتنبيه

مشروع Flutter لتطبيق عربي لإدارة الحجوزات والتنبيهات. يحتوي المستودع حاليًا على هيكل بداية بسيط ومهيأ لمتابعة التطوير باستخدام Codex.

## المتطلبات

- Flutter SDK حديث

## التشغيل

لإنشاء ملفات المنصات أول مرة:

```sh
flutter create --platforms=android,ios,web,linux,macos,windows .
```

ثم نزّل التبعيات وشغّل التطبيق:

```sh
flutter pub get
flutter run
```

## التحقق

```sh
dart format .
flutter analyze
flutter test
```

تعليمات العمل الخاصة بـ Codex موجودة في [`AGENTS.md`](AGENTS.md).
