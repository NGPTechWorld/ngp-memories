import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:laptop_app/core/utils/assets.dart';
import 'package:laptop_app/core/utils/string_manager.dart';

/// The NGP Memories lockup (double album mark + wordmark).
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.height = 72});

  final double height;

  @override
  Widget build(BuildContext context) => Image.asset(
    AppAssets.logo,
    height: height,
    semanticLabel: StringManager.appTitle.tr,
  );
}
