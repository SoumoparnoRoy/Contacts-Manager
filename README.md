# Contacts Manager

An offline-first Flutter contacts app for Android, backed by a local SQLite database and a sync queue.

Flutter 3.47.9 (stable), Dart 3.13.7.

## Generated code

The drift, freezed and json_serializable outputs (`*.g.dart`, `*.freezed.dart`) are committed, so a fresh clone runs with `flutter pub get` and `flutter test` and no code generation step. After changing an annotated file, regenerate them with:

```
dart run build_runner build --delete-conflicting-outputs
```

They are excluded from `flutter analyze` and from the format check.
