import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '/features/splash/splash_controller.dart';
import '/features/widgets/brand_mark.dart';

class SplashPage extends GetView<SplashController> {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: BrandMark()));
  }
}
