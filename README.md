<p align="center">
  <img src="assets/NGP_Memories_Logo_Transparent.png" alt="NGP Memories" width="360">
</p>

# NGP Memories

**[العربية](#العربية) · [English](#english)**

---

## العربية

ينسخ NGP Memories صورك ومقاطع الفيديو والألبومات من هاتفك إلى حاسوبك عبر شبكة الواي فاي نفسها، ويتحقق من كل ملف بعد وصوله، ويتيح لك استرجاعها على هاتف جديد. **بلا سحابة، وبلا حساب، وبلا إنترنت.**

### لماذا يمكنك الوثوق به

هذا المستودع موجود لكي تتحقق بنفسك، لا لكي تصدّقنا فحسب.

| الادعاء | أين تتحقق منه في الكود |
|---|---|
| لا يتصل التطبيق إلا بأجهزة على شبكتك المحلية. يرفض الهاتف أي عنوان غير محلي، ويرفض الحاسوب أي طلب يأتي من خارج الشبكة المحلية. | `packages/memories_core/lib/src/util/local_network.dart` و `packages/memories_server/lib/src/http/memories_api.dart` |
| الاتصال بين الهاتف والحاسوب مشفّر (TLS)، والهاتف يقبل شهادة حاسوبك فقط (تثبيت الشهادة عند الاقتران برمز QR). | `packages/memories_core/lib/src/client/memories_client.dart` |
| لا تحليلات، ولا إعلانات، ولا تتبّع، ولا تقارير أعطال تُرسل إلى أي جهة. ماسح رمز QR (Google ML Kit) يعمل على الهاتف نفسه، وقد أُزيلت خدمة الإحصائيات التابعة له. | `pubspec.yaml` لكل تطبيق، و `apps/phone_app/android/app/src/main/AndroidManifest.xml` |
| لا يُحتسب أي ملف «محفوظًا» إلا بعد إعادة قراءته من قرص الحاسوب ومقارنة بصمته (SHA-256). | `packages/memories_server/lib/src/http/memories_api.dart` (verify) |
| حذف صورة من الهاتف لا يحذفها من الحاسوب أبدًا. | `docs/decisions/0002-cumulative-library.md` |

**تحقّق بنفسك دون قراءة الكود:** افصل الراوتر عن الإنترنت (أو استخدم نقطة اتصال الهاتف دون بيانات)، وسيستمر التطبيق في العمل كالمعتاد.

### كيف يعمل

1. شغّل تطبيق الحاسوب، فيعرض رمز QR.
2. امسح الرمز من تطبيق الهاتف مرة واحدة لإقران الجهازين.
3. ينسخ الهاتف الملفات الجديدة إلى الحاسوب، ويستأنف من حيث توقف إن انقطع الاتصال.
4. يخبرك التطبيق بدقة: «صورك حتى يوم الخميس محفوظة ومتحقَّق منها، وبقيت ١٧ صورة».

### المكونات

| المجلد | المحتوى |
|---|---|
| `apps/phone_app` | تطبيق الهاتف (Flutter، Android و iOS) |
| `apps/laptop_app` | تطبيق الحاسوب (Flutter، Windows و macOS) |
| `packages/memories_core` | البروتوكول، والنماذج، ومحرّكا النسخ والاسترجاع (Dart فقط) |
| `packages/memories_server` | خادم HTTPS الذي يعمل على الحاسوب (Dart فقط) |
| `docs/legal` | سياسة الخصوصية وشروط الاستخدام |
| `docs/decisions` | قرارات التصميم المهمة وأسبابها |

### البناء والاختبارات

يتطلب [fvm](https://fvm.app) (الإصدار في `.fvmrc`).

```bash
fvm flutter pub get
cd packages/memories_core   && fvm dart test && cd ../..
cd packages/memories_server && fvm dart test && cd ../..
cd apps/phone_app  && fvm flutter test && cd ../..
cd apps/laptop_app && fvm flutter test && cd ../..
```

اختبار `packages/memories_server/test/e2e/cut_and_resume_test.dart` يقرن هاتفًا، ويقطع الاتصال في منتصف فيديو، ويتحقق من الاستئناف ومن تطابق كل ملف، ثم يسترجع كل شيء على هاتف ثانٍ.

### الإبلاغ عن ثغرة

راجع [SECURITY.md](SECURITY.md).

### الرخصة

الكود منشور **للقراءة والتحقق فقط**. لا يُسمح باستخدامه أو نسخه أو تعديله أو توزيعه دون إذن. راجع [LICENSE](LICENSE).

---

## English

NGP Memories copies your photos, videos and albums from your phone to your computer over the same Wi-Fi network, verifies every file after it arrives, and lets you restore them to a new phone. **No cloud, no account, no internet.**

### Why you can trust it

This repository exists so you can check for yourself instead of taking our word for it.

| Claim | Where to check it in the code |
|---|---|
| The app only talks to devices on your local network. The phone refuses any non-local address, and the computer refuses any request from outside the local network. | `packages/memories_core/lib/src/util/local_network.dart` and `packages/memories_server/lib/src/http/memories_api.dart` |
| Phone and computer talk over TLS, and the phone accepts only your computer's certificate (pinned when you pair with the QR code). | `packages/memories_core/lib/src/client/memories_client.dart` |
| No analytics, no ads, no tracking, no crash reports sent anywhere. The QR scanner (Google ML Kit) runs on the phone, and its usage-statistics service is removed. | Each app's `pubspec.yaml`, and `apps/phone_app/android/app/src/main/AndroidManifest.xml` |
| A file counts as backed up only after it is read back from the computer's disk and its SHA-256 matches. | `packages/memories_server/lib/src/http/memories_api.dart` (verify) |
| Deleting a photo on the phone never deletes it from the computer. | `docs/decisions/0002-cumulative-library.md` |

**Check it without reading code:** disconnect your router from the internet (or use the phone's hotspot with mobile data off). The app keeps working as usual.

### How it works

1. Start the computer app. It shows a QR code.
2. Scan it once from the phone app to pair the two devices.
3. The phone copies new files to the computer and resumes where it stopped if the connection drops.
4. The app tells you exactly where you stand: "Your photos up to Thursday are backed up and verified, 17 left."

### Layout

| Folder | What it holds |
|---|---|
| `apps/phone_app` | Phone app (Flutter, Android and iOS) |
| `apps/laptop_app` | Computer app (Flutter, Windows and macOS) |
| `packages/memories_core` | Protocol, models, backup and restore engines (pure Dart) |
| `packages/memories_server` | The HTTPS server that runs on the computer (pure Dart) |
| `docs/legal` | Privacy policy and terms of use |
| `docs/decisions` | Important design decisions and why they were made |

### Build and test

Needs [fvm](https://fvm.app) (version in `.fvmrc`).

```bash
fvm flutter pub get
cd packages/memories_core   && fvm dart test && cd ../..
cd packages/memories_server && fvm dart test && cd ../..
cd apps/phone_app  && fvm flutter test && cd ../..
cd apps/laptop_app && fvm flutter test && cd ../..
```

`packages/memories_server/test/e2e/cut_and_resume_test.dart` pairs a phone, cuts the connection in the middle of a video, checks the upload resumes and every file matches, then restores everything to a second phone.

### Reporting a vulnerability

See [SECURITY.md](SECURITY.md).

### License

The source is published **for reading and verification only**. You may not use, copy, modify or distribute it without permission. See [LICENSE](LICENSE).
