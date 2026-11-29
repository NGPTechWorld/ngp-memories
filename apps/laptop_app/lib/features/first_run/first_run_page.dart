import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:laptop_app/core/themes/memories_tokens.dart';
import 'package:laptop_app/core/utils/string_manager.dart';
import 'package:laptop_app/features/first_run/first_run_controller.dart';
import 'package:laptop_app/features/widgets/brand_logo.dart';
import 'package:laptop_app/features/widgets/settings_fields.dart';
import 'package:laptop_app/features/widgets/status_chip.dart';

class FirstRunPage extends GetView<FirstRunController> {
  const FirstRunPage({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: EdgeInsetsDirectional.all(tokens.pageDesktop),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: tokens.contentMaxWidth * 0.6),
            child: Card(
              child: Padding(
                padding: EdgeInsetsDirectional.all(tokens.cardPadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const BrandLogo(height: 56),
                    SizedBox(height: tokens.sectionGap),
                    Text(
                      StringManager.firstRunTitle.tr,
                      style: text.headlineSmall,
                    ),
                    SizedBox(height: tokens.iconLabelGap),
                    Text(StringManager.firstRunBody.tr, style: text.bodyLarge),
                    SizedBox(height: tokens.sectionGap),
                    SettingsFields(form: controller),
                    Obx(() {
                      final failure = controller.failure.value;
                      if (failure == null) return const SizedBox.shrink();
                      return Padding(
                        padding: EdgeInsetsDirectional.only(
                          top: tokens.contentGap,
                        ),
                        child: StatusBanner(
                          kind: StatusKind.error,
                          message: [
                            failure.messageKey.tr,
                            if (failure.detail != null) failure.detail!,
                          ].join('\n'),
                        ),
                      );
                    }),
                    SizedBox(height: tokens.sectionGap),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: Obx(
                        () => FilledButton.icon(
                          onPressed: controller.isSubmitting.value
                              ? null
                              : controller.submit,
                          icon: controller.isSubmitting.value
                              ? SizedBox.square(
                                  dimension: tokens.iconStatus,
                                  child: const CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.play_arrow_rounded),
                          label: Text(StringManager.actionStart.tr),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
