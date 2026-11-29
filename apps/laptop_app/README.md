# laptop_app

NGP Memories on Windows and macOS: embeds `memories_server`, shows the pairing QR, per-phone
coverage and live progress, and keeps receiving backups from the tray / menu bar.

```sh
flutter pub get
flutter run -d windows        # or -d macos
flutter test
flutter analyze && dart format --set-exit-if-changed .
```

Settings live in the app support folder (`settings.json`, certificate in `tls/`); the library
index lives in `<library>/.ngp/`.
