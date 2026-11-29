import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:phone_app/core/services/gallery/gallery_service.dart';
import 'package:phone_app/core/themes/theme_manager.dart';
import 'package:phone_app/data/entity/backup_status_entity.dart';
import 'package:phone_app/data/enums/attempt_result.dart';
import 'package:phone_app/data/repos/backup_repository.dart';
import 'package:phone_app/features/home/coverage_card_model.dart';
import 'package:phone_app/features/home/widgets/coverage_card.dart';
import 'package:phone_app/features/widgets/status_chip.dart';

import '../../support/feature_fakes.dart';

void main() {
  // Saturday afternoon, local time.
  final now = DateTime(2026, 11, 28, 15);

  setUpAll(loadTranslations);
  setUp(() => Get.locale = const Locale('ar'));

  CoverageSnapshotEntity snapshot(
    CoverageKind kind, {
    DateTime? day,
    int photos = 0,
    int videos = 0,
    bool limited = false,
    int unreadablePhotos = 0,
    int unreadableVideos = 0,
    String deviceId = 'dev-1',
    String cert = 'cert',
    bool albumFilter = false,
  }) => CoverageSnapshotEntity(
    albumFilterActive: albumFilter,
    kind: kind,
    day: day,
    remainingPhotos: photos,
    remainingVideos: videos,
    limitedAccess: limited,
    computedAt: now.toUtc(),
    deviceId: deviceId,
    certSha256: cert,
    unreadablePhotos: unreadablePhotos,
    unreadableVideos: unreadableVideos,
  );

  CoverageCardModel build({
    CoverageSnapshotEntity? coverage,
    bool limited = false,
    GalleryAccess? access,
    int changed = 0,
    BackupProgress? progress,
    LastAttemptEntity? last,
    String lang = 'ar',
  }) => buildCoverageCard(
    coverage: coverage,
    access: access ?? (limited ? GalleryAccess.limited : GalleryAccess.full),
    changedSinceSnapshot: changed,
    deviceId: 'dev-1',
    certSha256: 'cert',
    laptopName: 'لابتوب محمد',
    progress: progress,
    lastAttempt: last,
    languageCode: lang,
    now: now,
  );

  group('CoverageCardModel', () {
    test('all safe with full access: the brand sentence and a check', () {
      final model = build(coverage: snapshot(CoverageKind.allSafe));
      expect(
        model.headline,
        'كل صورك وفيديوهاتك محفوظة على الحاسوب ومتحقَّق منها.',
      );
      expect(model.showCheck, isTrue);
      expect(model.headlineTone, CardTone.verified);
      expect(model.remainingPhotos, isNull);
      expect(model.notes, isEmpty);
      expect(model.showAllowAccess, isFalse);
      expect(model.laptopLine, 'على لابتوب محمد');
    });

    test('all visible safe under limited access is never "all safe"', () {
      for (final model in [
        build(coverage: snapshot(CoverageKind.allSafe), limited: true),
        build(coverage: snapshot(CoverageKind.allSafe, limited: true)),
      ]) {
        expect(model.headline, isNot(contains('كل صورك وفيديوهاتك محفوظة')));
        expect(model.showCheck, isFalse);
        expect(model.headlineTone, CardTone.pending);
        expect(model.notes, isNotEmpty);
      }
    });

    test('an album choice adds a note and keeps the snapshot round trip', () {
      final saved = snapshot(CoverageKind.allSafe, albumFilter: true);
      final model = build(coverage: saved);
      expect(model.notes, ['يجري النسخ وفق اختيارك للألبومات.']);
      expect(model.showCheck, isTrue);
      expect(
        CoverageSnapshotEntity.fromMap(saved.toMap()).albumFilterActive,
        isTrue,
      );
      expect(
        CoverageSnapshotEntity.fromMap(
          snapshot(CoverageKind.allSafe).toMap()..remove('album_filter_active'),
        ).albumFilterActive,
        isFalse,
      );
    });

    test('a snapshot of another pairing is not shown', () {
      for (final other in [
        snapshot(CoverageKind.allSafe, deviceId: 'old-device'),
        snapshot(CoverageKind.allSafe, cert: 'old-laptop'),
      ]) {
        final model = build(coverage: other);
        expect(model.headline, 'لا توجد بعد نسخة متحقَّق منها على الحاسوب');
        expect(model.showCheck, isFalse);
      }
    });

    test('denied access downgrades all safe', () {
      final model = build(
        coverage: snapshot(CoverageKind.allSafe),
        access: GalleryAccess.denied,
      );
      expect(model.showCheck, isFalse);
      expect(model.headlineTone, CardTone.pending);
      expect(model.headline, isNot(contains('كل صورك وفيديوهاتك محفوظة')));
      expect(model.notes.first, startsWith('لا يملك التطبيق إذنًا'));
      expect(model.showAllowAccess, isTrue);
    });

    test('photos added since the scan downgrade all safe and the date', () {
      final safe = build(coverage: snapshot(CoverageKind.allSafe), changed: 3);
      expect(safe.showCheck, isFalse);
      expect(
        safe.headline,
        'الصور التي فحصناها محفوظة ومتحقَّق منها، لكن هناك صورًا أخرى لم تُفحص بعد.',
      );
      expect(
        safe.notes,
        contains('٣ صورة أو فيديو جديد أو معدّل لم يُفحص بعد.'),
      );
      final through = build(
        coverage: snapshot(
          CoverageKind.coveredThrough,
          day: DateTime(2026, 11, 26),
        ),
        changed: 1,
      );
      expect(through.showCheck, isFalse);
      expect(through.headlineTone, CardTone.pending);
    });

    test('unreadable files never allow all safe', () {
      final model = build(
        coverage: snapshot(
          CoverageKind.allSafe,
          unreadablePhotos: 1,
          unreadableVideos: 1,
        ),
      );
      expect(model.showCheck, isFalse);
      expect(model.headline, isNot(contains('كل صورك وفيديوهاتك محفوظة')));
      expect(model.notes, contains('تعذّرت قراءة ٢ ملف، لذا لم تُحسب محفوظة.'));
    });

    test('nothing visible under limited access is not safe', () {
      // CoverageCalculator says AllSafe for an empty list.
      final model = build(
        coverage: snapshot(CoverageKind.allSafe),
        limited: true,
      );
      expect(model.showCheck, isFalse);
      expect(model.headlineTone, CardTone.pending);
    });

    test('covered through Thursday with 17 photos left', () {
      final model = build(
        coverage: snapshot(
          CoverageKind.coveredThrough,
          day: DateTime(2026, 11, 26),
          photos: 17,
        ),
      );
      expect(model.headline, 'صورك حتى الخميس محفوظة ومتحقَّق منها');
      expect(model.showCheck, isTrue);
      expect(model.remainingPhotos, 17);
      expect(model.remainingVideos, isNull);
    });

    test('videos left are counted separately', () {
      final model = build(
        coverage: snapshot(CoverageKind.noVerified, photos: 3, videos: 2),
      );
      expect(model.headline, 'لا توجد بعد نسخة متحقَّق منها على الحاسوب');
      expect(model.showCheck, isFalse);
      expect(model.remainingPhotos, 3);
      expect(model.remainingVideos, 2);
    });

    test('no coverage yet', () {
      final model = build();
      expect(model.headline, 'لا توجد بعد نسخة متحقَّق منها على الحاسوب');
      expect(model.statusText, 'لم نجرّب النسخ بعد');
    });

    test('while uploading: chip and verified count in Arabic digits', () {
      final model = build(
        coverage: snapshot(CoverageKind.noVerified, photos: 25),
        progress: const BackupProgress(
          stage: BackupStage.uploading,
          filesDone: 8,
          filesTotal: 25,
        ),
      );
      expect(model.statusLabel, 'جارٍ النسخ');
      expect(model.statusText, 'تم التحقق من ٨ من أصل ٢٥ ملف في هذه الدفعة');
      expect(model.statusTone, CardTone.copying);
    });

    test('cut and resumed', () {
      expect(
        build(
          progress: const BackupProgress(stage: BackupStage.waitingForLaptop),
        ).statusText,
        'انقطع الاتصال. ننتظر عودته لنتابع…',
      );
      expect(
        build(
          progress: const BackupProgress(
            stage: BackupStage.uploading,
            resumedAfterCut: true,
          ),
        ).statusText,
        'عاد الاتصال. نتابع النسخ من حيث توقف.',
      );
    });

    test('last attempt on Thursday did not find the laptop', () {
      final model = build(
        last: LastAttemptEntity(
          at: DateTime(2026, 11, 26, 21).toUtc(),
          result: AttemptResult.laptopNotFound,
        ),
      );
      expect(model.statusText, startsWith('آخر محاولة الخميس'));
      expect(model.statusText, endsWith('، لم نعثر على الحاسوب'));
    });

    test('an interrupted attempt says the next one resumes', () {
      final model = build(
        last: LastAttemptEntity(
          at: DateTime(2026, 11, 28, 3).toUtc(),
          result: AttemptResult.interrupted,
        ),
      );
      expect(model.statusText, contains('انقطعت'));
      expect(model.statusTone, CardTone.pending);
    });

    test('English', () {
      Get.locale = const Locale('en');
      final model = build(
        coverage: snapshot(
          CoverageKind.coveredThrough,
          day: DateTime(2026, 11, 26),
          photos: 1,
        ),
        lang: 'en',
      );
      expect(
        model.headline,
        'Your photos up to Thursday are backed up and verified',
      );
    });
  });

  group('CoverageCard widget (RTL)', () {
    Future<void> pump(WidgetTester tester, CoverageCardModel model) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: ThemeManager.light('ar'),
          home: Scaffold(
            body: SingleChildScrollView(
              child: CoverageCard(
                model: model,
                languageCode: 'ar',
                onAllowAllPhotos: () {},
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('verified: check, sentence, laptop, count, status', (
      tester,
    ) async {
      await pump(
        tester,
        build(
          coverage: snapshot(
            CoverageKind.coveredThrough,
            day: DateTime(2026, 11, 26),
            photos: 17,
          ),
          progress: const BackupProgress(
            stage: BackupStage.uploading,
            filesDone: 8,
            filesTotal: 25,
          ),
        ),
      );
      final headline = find.byKey(const ValueKey('coverage-headline'));
      expect(Directionality.of(tester.element(headline)), TextDirection.rtl);
      expect(find.text('صورك حتى الخميس محفوظة ومتحقَّق منها'), findsOneWidget);
      expect(find.byKey(const ValueKey('coverage-check')), findsOneWidget);
      expect(find.text('على لابتوب محمد'), findsOneWidget);
      expect(find.text('١٧'), findsOneWidget);
      expect(find.text('صورة متبقية على الهاتف'), findsOneWidget);
      expect(find.text('جارٍ النسخ'), findsOneWidget);
      expect(
        find.text('تم التحقق من ٨ من أصل ٢٥ ملف في هذه الدفعة'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('coverage-notes')), findsNothing);

      // RTL: the check mark sits on the right of the sentence.
      final check = tester.getCenter(
        find.byKey(const ValueKey('coverage-check')),
      );
      final text = tester.getCenter(headline);
      expect(check.dx, greaterThan(text.dx));
    });

    testWidgets('limited access: no check, the note and its action', (
      tester,
    ) async {
      await pump(
        tester,
        build(coverage: snapshot(CoverageKind.allSafe), limited: true),
      );
      expect(find.byKey(const ValueKey('coverage-check')), findsNothing);
      expect(
        find.text('كل صورك وفيديوهاتك محفوظة على الحاسوب ومتحقَّق منها.'),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('coverage-notes')), findsOneWidget);
      expect(find.text('اسمح بكل الصور'), findsOneWidget);
    });

    testWidgets('no backup yet: separate photo and video counts', (
      tester,
    ) async {
      await pump(
        tester,
        build(
          coverage: snapshot(CoverageKind.noVerified, photos: 3, videos: 2),
        ),
      );
      expect(
        find.text('لا توجد بعد نسخة متحقَّق منها على الحاسوب'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('remaining-photos')), findsOneWidget);
      expect(find.byKey(const ValueKey('remaining-videos')), findsOneWidget);
      expect(find.text('٣'), findsOneWidget);
      expect(find.text('٢'), findsOneWidget);
    });
  });
}
