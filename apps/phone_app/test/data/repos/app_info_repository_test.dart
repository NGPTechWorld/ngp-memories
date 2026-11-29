import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:phone_app/data/repos/app_info_repository.dart';

import '../../support/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MemoryCacheService cache;
  late ImpAppInfoRepository repo;

  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'NGP Memories',
      packageName: 'com.ngptechworld.memories',
      version: '1.2.0',
      buildNumber: '7',
      buildSignature: '',
    );
    cache = MemoryCacheService();
    repo = ImpAppInfoRepository(cache: cache);
  });

  test('legal texts are picked by document and language', () async {
    expect(
      (await repo.legalText(LegalDocument.privacy, 'ar')).data,
      startsWith('# سياسة الخصوصية'),
    );
    expect(
      (await repo.legalText(LegalDocument.privacy, 'en')).data,
      startsWith('# Privacy Policy'),
    );
    expect(
      (await repo.legalText(LegalDocument.terms, 'ar')).data,
      startsWith('# شروط الاستخدام'),
    );
    expect(
      (await repo.legalText(LegalDocument.terms, 'en')).data,
      startsWith('# Terms of Use'),
    );
  });

  test('an unknown language falls back to Arabic', () async {
    expect(
      (await repo.legalText(LegalDocument.terms, 'fr')).data,
      startsWith('# شروط الاستخدام'),
    );
  });

  test('version from the package', () async {
    expect((await repo.version()).data, '1.2.0');
  });

  test('the privacy notice is remembered once seen', () async {
    expect(repo.privacyNoticeSeen, isFalse);
    expect((await repo.markPrivacyNoticeSeen()).success, isTrue);
    expect(repo.privacyNoticeSeen, isTrue);
    expect(ImpAppInfoRepository(cache: cache).privacyNoticeSeen, isTrue);
  });
}
