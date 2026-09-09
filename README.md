# eden_bible

Eden Bible is a Flutter Bible app with optional Supabase authentication and an Eden AI gateway.

## Run With Authentication

Registration and sign-in require Supabase values at build time. Do not place secrets in source control. Start the app with your project URL and publishable/anon key:

```powershell
flutter run --dart-define=SUPABASE_URL=https://your-project.supabase.co --dart-define=SUPABASE_ANON_KEY=your-publishable-or-anon-key
```

Without these defines, the app intentionally runs in offline mode and registration/sign-in are unavailable.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
