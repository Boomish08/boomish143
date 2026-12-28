# apk/

Release APKs are copied here after a build. Generated artifacts — do not edit by hand.

```powershell
cd ..\Source-Code
flutter build apk --release
Copy-Item ..\Source-Code\build\app\outputs\flutter-apk\app-release.apk .\<app_name>-1.0.0.apk
```

Install on a connected phone with `adb install -r <file>.apk`, or with
`flutter install` from `Source-Code/`.

`Source-Code/android/app/build.gradle.kts` uses the release keystore configured by
`Source-Code/android/key.properties` when that local file is present; otherwise it falls back
to debug signing for local builds. Keep `key.properties` and keystore files out of version
control. A debug-signed APK is not suitable for Play Store publishing.
