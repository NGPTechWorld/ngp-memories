import 'package:flutter/services.dart';
import 'package:get/get.dart';

import 'package:laptop_app/data/enums/legal_document.dart';
import 'package:laptop_app/data/models/app_failure.dart';
import 'package:laptop_app/data/models/app_response.dart';

/// The markdown text of a legal page in a language.
abstract class LegalRepository {
  Future<AppResponse<String>> load(LegalDocument document, String languageCode);
}

class ImpLegalRepository extends GetxService implements LegalRepository {
  ImpLegalRepository({required this._bundle});

  final AssetBundle _bundle;

  /// Arabic is the default locale: a language without its own text gets the Arabic one.
  static const _fallbackLanguage = 'ar';

  @override
  Future<AppResponse<String>> load(
    LegalDocument document,
    String languageCode,
  ) async {
    for (final language in {languageCode, _fallbackLanguage}) {
      try {
        return AppResponse.ok(
          await _bundle.loadString(LegalDocument.assetPath(document, language)),
        );
      } on Object {
        // Try the fallback, then fail below.
      }
    }
    return AppResponse.fail(const AppFailure(FailureCode.unknown));
  }
}
