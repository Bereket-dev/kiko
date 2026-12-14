# Kiko

Call CRM for Ethiopian sales teams — leads, call plans, reminders, and encrypted backup.

## Build

```bash
flutter pub get
flutter run
```

### Release (Android)

1. Create an upload keystore, then copy `android/key.properties.example` → `android/key.properties` and fill in the values.
2. Build:

```bash
flutter build appbundle --release
# or
flutter build apk --release
```

Release builds use R8 minify/shrink and strip verbose native `Log.d` / `Log.v` output.

## Docs

- `docs/privacy-policy.md`
- `docs/play-policy-package.md`
- `docs/device-matrix.md`
