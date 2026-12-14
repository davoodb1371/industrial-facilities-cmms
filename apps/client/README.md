# Flutter client — Android + Windows

The client is a Flutter/Dart application. The repository currently tracks shared Dart source and reproducible bootstrap instructions. Native runner folders are generated from the pinned Flutter SDK during CI and can be generated locally with the same command.

## Requirements

- Flutter stable 3.50.0 (initial proof-of-concept pin)
- Android SDK for Android builds
- Visual Studio with Desktop development with C++ workload for Windows builds

## Bootstrap native platform folders

From this directory:

```powershell
flutter create --platforms=android,windows --org=com.ifcmms .
flutter pub get
```

The generated `android/` and `windows/` folders should be committed after the platform proof of concept is reviewed and accepted.

## Development checks

```powershell
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

## Debug builds

```powershell
flutter build apk --debug
flutter build windows --debug
```

This is only the initial UI shell. It does not yet include authentication, backend connectivity, asset management, maintenance planning, offline persistence, or production-ready navigation.
