import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '/core/services/cache/cache_keys.dart';
import '/core/services/cache/cache_service.dart';
import '/data/models/app_failure.dart';
import '/data/models/app_response.dart';

enum LegalDocument { privacy, terms }

/// The app's own information: legal texts, version and the first-launch privacy notice.
abstract class AppInfoRepository {
  /// The markdown of [document] in [languageCode] (Arabic when the language has no text).
  Future<AppResponse<String>> legalText(
    LegalDocument document,
    String languageCode,
  );

  /// The app version, e.g. "1.0.0".
  Future<AppResponse<String>> version();

  bool get privacyNoticeSeen;

  Future<AppResponse<void>> markPrivacyNoticeSeen();

  /// The system photo permission dialog was already shown once in this install.
  bool get galleryAccessAsked;

  Future<AppResponse<void>> markGalleryAccessAsked();
}

class ImpAppInfoRepository implements AppInfoRepository {
  ImpAppInfoRepository({
    required this._cache,
    AssetBundle? bundle,
    Future<PackageInfo> Function()? packageInfo,
  }) : _bundle = bundle ?? rootBundle,
       _packageInfo = packageInfo ?? PackageInfo.fromPlatform;

  final CacheService _cache;
  final AssetBundle _bundle;
  final Future<PackageInfo> Function() _packageInfo;

  static const _languages = {'ar', 'en'};

  static String assetPath(LegalDocument document, String languageCode) {
    final lang = _languages.contains(languageCode) ? languageCode : 'ar';
    return 'assets/legal/${document.name}_$lang.md';
  }

  @override
  Future<AppResponse<String>> legalText(
    LegalDocument document,
    String languageCode,
  ) async {
    try {
      return AppResponse.ok(
        await _bundle.loadString(assetPath(document, languageCode)),
      );
    } on Object catch (error) {
      return AppResponse.fail(AppFailure(FailureKind.unexpected, '$error'));
    }
  }

  @override
  Future<AppResponse<String>> version() async {
    try {
      return AppResponse.ok((await _packageInfo()).version);
    } on Object catch (error) {
      return AppResponse.fail(AppFailure(FailureKind.unexpected, '$error'));
    }
  }

  @override
  bool get privacyNoticeSeen => _cache.getData(key: kPrivacyNoticeSeen) == true;

  @override
  Future<AppResponse<void>> markPrivacyNoticeSeen() async {
    try {
      final saved = await _cache.saveData(key: kPrivacyNoticeSeen, value: true);
      return saved
          ? const AppResponse.ok(null)
          : const AppResponse.fail(AppFailure(FailureKind.unexpected));
    } on Object catch (error) {
      return AppResponse.fail(AppFailure(FailureKind.unexpected, '$error'));
    }
  }

  @override
  bool get galleryAccessAsked =>
      _cache.getData(key: kGalleryAccessAsked) == true;

  @override
  Future<AppResponse<void>> markGalleryAccessAsked() async {
    try {
      final saved = await _cache.saveData(
        key: kGalleryAccessAsked,
        value: true,
      );
      return saved
          ? const AppResponse.ok(null)
          : const AppResponse.fail(AppFailure(FailureKind.unexpected));
    } on Object catch (error) {
      return AppResponse.fail(AppFailure(FailureKind.unexpected, '$error'));
    }
  }
}
