import 'package:get/get.dart';

/// Which of home, files, devices and settings is shown.
class ShellController extends GetxController {
  final RxInt tabIndex = 0.obs;

  void selectTab(int index) => tabIndex.value = index;
}
