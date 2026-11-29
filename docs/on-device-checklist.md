# On-device checklist

What only real devices can prove. One section per app; tick each item on the target OS before a
release.

## Laptop app (Windows + macOS)

Checked on Windows 11 (debug build, 2026-11-28): the server listens on `0.0.0.0:47321`, the TLS
fingerprint equals `tls/certificate.pem`, an unauthenticated `GET /v1/ping` is `401`, `dns-sd -L`
shows `_ngpmemories._tcp` with `name` and `cert_sha256` in TXT, closing the window hides it while
the port stays open, and a second instance shows "already running" without a second server.
Everything below is still open.

### Windows
- [ ] First run on a clean account: default folder is `%USERPROFILE%\Pictures\NGP Memories`, name is
      the computer name, port 47321; "Choose folder" opens the system picker.
- [ ] Windows Firewall prompt appears on first start; after "Allow", a phone on the same Wi-Fi
      reaches the laptop. With "Cancel", the app still says "ready" (it cannot tell): note what
      the phone shows.
- [ ] Phone scans the QR, pairs, the QR refreshes by itself; the phone appears in Devices.
- [ ] Backup from a real phone: coverage card shows «جاري النسخ», the batch line counts up, the
      file progress bar moves; files land in `<library>/<phone>/<yyyy>/<mm>/`.
- [ ] Cut the Wi-Fi mid-video, restore it: the transfer resumes (no restart from 0 in the log).
- [ ] Laptop with several adapters (Wi-Fi + Ethernet + WSL/Hyper-V/VPN): the dropdown lists only
      real adapters, Wi-Fi first; a code for the other address also pairs.
- [ ] Port 47321 taken by another program: the status card says which port is used instead, and
      the phone still finds the laptop through mDNS.
- [ ] Tray: left click opens the window, right click shows Open / Quit in the app language
      (switch the language in settings and check again); Quit stops the server (port closed).
- [ ] Sleep and wake: after resume the server still answers; mDNS still advertises.
- [ ] Remove a phone in Devices: the phone gets "pair again"; its files stay in the library; a
      second phone's restore still lists them.
- [ ] Corrupt `<library>/.ngp/index/devices.json` by hand: the app shows the error screen with the
      file path, "Open folder" opens `.ngp/index`, "Try again" works after restoring the file.
- [ ] Delete `tls/private_key.pem` in the app support folder: the next start shows the red
      "certificate replaced, pair again" banner and phones must pair again.
- [ ] HiDPI (150 %, 200 %) and the narrow layout under 900 px; Arabic RTL and English LTR.
- [ ] Dark mode follows the system; the QR stays dark-on-light and scans.

### macOS (not built yet: code, entitlements and Info.plist are written but unbuilt)
- [ ] `flutter build macos` succeeds; the app is signed with the sandbox entitlements
      (network server + client, Pictures read-write, user-selected read-write).
- [ ] The local network permission prompt shows `NSLocalNetworkUsageDescription`; the phone
      reaches the laptop after "Allow".
- [ ] Bonjour advertising works under the sandbox (`NSBonjourServices` = `_ngpmemories._tcp`).
- [ ] Default library `~/Pictures/NGP Memories` resolves to the real Pictures folder (not the
      container) and is writable.
- [ ] A library folder outside Pictures, picked by the user, is still writable **after a
      restart**. Expected to fail today: the sandbox needs a security-scoped bookmark, which the
      app does not store yet.
- [ ] Menu bar icon: click opens the window, Open / Quit work; closing the window keeps the
      process alive (`applicationShouldTerminateAfterLastWindowClosed` returns false).
- [ ] The computer name default drops `.local`.

## Phone app (`apps/phone_app`)

Automated tests cover the repositories against a real `memories_server` on localhost, the
controllers with fakes, the coverage card in RTL and the theme against the tokens. They cannot
cover the plugins below.

### Install and first run
- [ ] Fresh install opens the pairing screen in Arabic, RTL, with IBM Plex Sans Arabic
      (checked 2026-11-28 on a 25080RABDG, Android 17 / API 37, debug build).
- [ ] Settings → English switches the whole app to LTR and IBM Plex Sans, and back.
- [ ] Launcher icon (adaptive on Android, full on iOS) shows the two-card mark with room for the mask.

### Pairing (camera, TLS, secure storage)
- [ ] «امسح رمز QR» asks for the camera once; denying shows «ما فينا نفتح الكاميرا…».
- [ ] Scanning the laptop QR pairs and shows «تم الربط مع …»; the laptop lists the phone.
- [ ] Scanning any other QR shows «هاد مو رمز NGP Memories…» and keeps the camera open.
- [ ] Scanning an expired code (older than 10 minutes) shows the expired-code message.
- [ ] Kill and reopen the app: it goes straight to home (pairing survived in Keystore / Keychain).
- [ ] Delete the laptop's certificate (new cert on next start): the phone shows «هاد مو اللابتوب
      تبعك» and «اربط من جديد» leads back to the QR scan.
- [ ] Remove the phone on the laptop (token revoked): the phone asks to pair again.

### Finding the laptop
- [ ] Laptop on the same Wi-Fi with a new IP (DHCP change): the phone finds it by mDNS
      (`_ngpmemories._tcp`, TXT `cert_sha256`) and remembers the new address.
- [ ] iOS: the first search shows the Local Network prompt (`NSLocalNetworkUsageDescription`).
- [ ] Laptop closed: home says «ما لقينا اللابتوب…» and the card shows «آخر محاولة …، ما لقينا اللابتوب».

### Photo library
- [ ] Android 14+ / iOS: choose «Select photos» (limited). The card never says «كل صورك وفيديوهاتك
      محفوظة…», shows the limited-access note and «اسمح بكل الصور» opens Settings.
- [ ] Full access: the inventory count on the laptop equals the phone's photos + videos.
- [ ] Album membership arrives on the laptop (`albums.json`), including a photo in two albums (iOS).
- [ ] Originals keep their GPS EXIF (Android `ACCESS_MEDIA_LOCATION` granted): the laptop file's
      SHA-256 equals the phone file's.
- [ ] Second scan of a large library is fast (hash cache hit); editing one photo re-hashes only it.
- [ ] iCloud-only photos (iOS "Optimise storage"): note how long `originFile` takes; they must not
      be counted as safe until uploaded.

### Backup run
- [ ] «ابدأ النسخ»: progress bar, «جاري النسخ · تمّ التحقّق من X من أصل Y ملف بهالدفعة».
- [ ] Android: a «عم ننسخ صورك على اللابتوب» notification stays while the run is active, also with
      the app in the background; it disappears when the run ends. Android 13+ asks for notifications.
- [ ] Turn Wi-Fi off mid-video: «انقطع الاتصال…»; back on within 30 s: «رجع الاتصال. عم نكمّل النسخ
      من محل ما وقف.» and the laptop log shows the upload resumed from its offset.
- [ ] Laptop disk full: the phone stops with «مساحة اللابتوب خلصت…»; nothing new counts as verified.
- [ ] After the run the coverage sentence names the right day and the remaining counts match.

### Modes (background)
- [ ] Android automatic: with the app closed and the phone on Wi-Fi, a run happens within ~1 h
      (`adb shell dumpsys jobscheduler | grep memories`) and «آخر نسخة …» updates on reopen.
- [ ] Android scheduled (set to a few minutes ahead): the run starts at the slot with a
      notification, and the next week's slot is queued (`…scheduled.next`).
- [ ] Android: background runs show WorkManager's dataSync foreground notification; a run longer
      than 10 minutes is not killed.
- [ ] iOS scheduled: the reminder «صار وقت نسخة الخميس…» fires at the chosen time even when the
      background task does not run. Background task runs are best effort; note what happened.
- [ ] Unpair: no more background runs and no more reminders.

### Foreground service limits (Android 14+ / 15+, target SDK 36)
- [ ] In-app run longer than the dataSync budget (Android 15+: about 6 h per 24 h; force it with
      `adb shell cmd activity set-fgs-timeout` or `device_config put activity_manager
      data_sync_fgs_timeout_duration 60000` on a test phone): the notification disappears, the app
      does not crash, the home card says the run was interrupted, and the next run resumes from
      the laptop's offset.
- [ ] Same for a background run: WorkManager stops the worker, the last attempt shows
      «آخر محاولة … انقطعت…», and the next slot is still queued.
- [ ] Start a background run while the app was never opened since boot (Android 12+ may refuse
      `setForeground` with `ForegroundServiceStartNotAllowedException`): the worker still runs as a
      plain worker (workmanager logs the refusal) and records its attempt.
- [ ] Android 17 (API 37): photo/video permission dialog offers full and partial access; partial
      access shows the limited-access note and never «كل صورك…».
- [ ] App start with a scheduled run pending: `adb shell dumpsys jobscheduler | grep memories`
      shows the same job before and after opening the app (not replaced).
- [ ] Pair with another laptop or unpair and pair again: the card starts at «لسه ما في نسخة…»,
      not the old laptop's coverage.
- [ ] Take a new photo after a backup, reopen the app: the check mark goes away and the card says
      the new photo has not been checked yet.

### Restore on a new phone
- [ ] Pair a second phone → «رجّع صوري من اللابتوب» → pick the source phone → progress → «رجعنا
      صورك وفيديوهاتك وألبوماتك على هالموبايل.».
- [ ] Restored photos show in the gallery with their original date and in their albums
      (Android: `DCIM/<album>`, first album only, and the done screen says so; iOS: every album).
- [ ] Android: Settings → System → Backup does not include NGP Memories data (`allowBackup=false`).
- [ ] A photo edited on the old phone comes back once, in its edited version.
- [ ] The first backup from the new phone uploads nothing and says all safe.
- [ ] Phone storage full during restore shows «مساحة الموبايل خلصت…»; running restore again finishes.
