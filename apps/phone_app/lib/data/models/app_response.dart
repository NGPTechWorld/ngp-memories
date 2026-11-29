import 'package:get/get.dart';

import '/core/utils/string_manager.dart';
import '/data/models/app_failure.dart';

/// What every repository returns instead of throwing.
class AppResponse<T> {
  const AppResponse._(this.success, this.data, this.failure);

  const AppResponse.ok(T data) : this._(true, data, null);

  const AppResponse.fail(AppFailure failure) : this._(false, null, failure);

  final bool success;
  final T? data;
  final AppFailure? failure;

  String getErrorMessage() =>
      (failure?.messageKey ?? StringManager.errorGeneric).tr;
}
