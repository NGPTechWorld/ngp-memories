import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:laptop_app/core/themes/memories_tokens.dart';
import 'package:laptop_app/core/utils/string_manager.dart';
import 'package:laptop_app/data/enums/loading_state_enum.dart';
import 'package:laptop_app/features/splash/splash_controller.dart';
import 'package:laptop_app/features/widgets/brand_logo.dart';
import 'package:laptop_app/features/widgets/state_views.dart';

class SplashPage extends GetView<SplashController> {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: tokens.contentMaxWidth * 0.6),
          child: Padding(
            padding: EdgeInsetsDirectional.all(tokens.pageDesktop),
            child: Obx(
              () => switch (controller.state.value) {
                LoadingState.hasError => _ErrorView(controller: controller),
                _ => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const BrandLogo(),
                    SizedBox(height: tokens.sectionGap),
                    const LoadingCard(),
                  ],
                ),
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.controller});

  final SplashController controller;

  @override
  Widget build(BuildContext context) {
    final failure = controller.failure.value;
    final detail = failure?.detail;
    return ErrorCard(
      message: failure?.messageKey.tr ?? StringManager.errorGeneric.tr,
      detail: detail == null
          ? null
          : StringManager.errorIndexCorruptFile.trParams({'file': detail}),
      onRetry: controller.boot,
      actions: [
        OutlinedButton.icon(
          onPressed: controller.openFolder,
          icon: const Icon(Icons.folder_open_rounded),
          label: Text(StringManager.actionOpenFolder.tr),
        ),
        if (!controller.isIndexCorrupt)
          TextButton(
            onPressed: controller.chooseAnotherFolder,
            child: Text(StringManager.actionChangeFolder.tr),
          ),
      ],
    );
  }
}
