# Notifyloop

Notifyloop is an offline-first Flutter Android app for event professionals to manage
bookings, payment schedules, event dates, and customer reminders.

## Download

[Download Notifyloop for Android (v1.0.0)](https://github.com/Boomish08/boomish143/raw/main/apk/notifyloop-1.0.0.apk)

- Package: `com.notifyloop.app`
- Minimum Android version: Android 7.0 (API 24)
- APK size: approximately 52.4 MB

Download the APK on your Android device, open it, and approve installation when Android
prompts you. Install only APKs from a source you trust.

## Features

- Create, edit, search, filter, and delete bookings.
- Track advances, partial payments, payment deadlines, and outstanding balances.
- Review upcoming events and payment deadlines in a calendar.
- Configure local event and payment reminders.
- Create and restore local JSON backups, and export bookings to CSV.
- Use the app with local storage; a fresh install starts with no demo bookings.

## Build and verify

Run these commands from `Source-Code/`:

```powershell
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

The generated APK is at
`Source-Code/build/app/outputs/flutter-apk/app-release.apk`. See [`apk/README.md`](apk/README.md)
for artifact and signing details.
