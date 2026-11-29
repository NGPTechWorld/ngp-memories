import 'package:get/get.dart';

/// Navigation behind a seam so controllers can be unit-tested without a `GetMaterialApp`.
class AppNavigator {
  const AppNavigator();

  Future<void> offAll(String route, {Object? arguments}) async {
    await Get.offAllNamed<void>(route, arguments: arguments);
  }

  /// Pushes [route] on top of the current one.
  Future<void> to(String route, {Object? arguments}) async {
    await Get.toNamed<void>(route, arguments: arguments);
  }
}
