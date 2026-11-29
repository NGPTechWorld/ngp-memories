import 'package:get/get.dart';

import 'package:laptop_app/core/utils/string_manager.dart';
import 'package:laptop_app/data/models/app_failure.dart';

/// What every repository returns instead of throwing.
class AppResponse<T> {
  AppResponse({required this.success, this.data, this.failure});

  AppResponse.ok(T this.data) : success = true;

  AppResponse.fail(AppFailure this.failure) : success = false;

  bool success;
  T? data;
  AppFailure? failure;

  /// Translated, ready to show as is.
  String getErrorMessage() =>
      (failure?.messageKey ?? StringManager.errorGeneric).tr;
}
