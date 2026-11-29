# NGP Memories phone app

Flutter app (Android + iOS) that backs up photos, videos and albums to the paired laptop over
Wi-Fi and restores them to a new phone. Built on `packages/memories_core`; GetX with the NGP
`core / data / features` layout.

## Run

    flutter pub get
    flutter run

## Check

    flutter analyze
    dart format --set-exit-if-changed lib test
    flutter test

Repository tests start a real `memories_server` on localhost. What only a device can prove is in
`../../docs/on-device-checklist.md` (phone section).

## Notes

- App id `com.ngptechworld.memories`, minSdk 24, targetSdk 36, iOS 14.
- Launcher icons: `dart run flutter_launcher_icons` (from `assets/images/app_icon*.png`).
- `android/gradle.properties` sets `workmanager.enableDataSyncForegroundService=true` (background
  runs as a dataSync foreground service).
- Windows build machines whose pub cache and project sit on different drives need
  `kotlin.incremental=false` in `%USERPROFILE%\.gradle\gradle.properties` (Kotlin incremental
  caches fail across drive roots). It is a machine setting, not part of the repo.
- In-app runs use `RunService` (Kotlin, `MainActivity` channel `com.ngptechworld.memories/run_service`),
  a dataSync foreground service that stops itself on the Android 15+ `onTimeout` and tells Dart,
  which records the attempt as interrupted.

## Known limits

- **Android restore keeps one album per photo.** MediaStore stores a file in one folder, and the
  folder is the album: a photo that was in several albums comes back into the first one only
  (`DCIM/<album>`). iOS adds it to every album.
- "Newest item per `localId`" for restore relies on the order of `GET /v1/library`
  (`latestPerLocalId` in `lib/data/repos/restore_repository.dart`, the only place to change if
  the contract changes).
