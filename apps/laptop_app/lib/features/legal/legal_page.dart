import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:laptop_app/core/utils/string_manager.dart';
import 'package:laptop_app/data/enums/legal_document.dart';
import 'package:laptop_app/data/enums/loading_state_enum.dart';
import 'package:laptop_app/features/legal/legal_controller.dart';
import 'package:laptop_app/features/widgets/markdown_view.dart';
import 'package:laptop_app/features/widgets/state_views.dart';

/// «سياسة الخصوصية» / «شروط الاستخدام» from the markdown assets.
class LegalPage extends GetView<LegalController> {
  const LegalPage({super.key});

  static String titleKey(LegalDocument document) => switch (document) {
    LegalDocument.privacy => StringManager.legalPrivacy,
    LegalDocument.terms => StringManager.legalTerms,
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(titleKey(controller.document).tr)),
    body: Obx(
      () => switch (controller.state.value) {
        LoadingState.idle || LoadingState.loading => const LoadingCard(),
        LoadingState.hasError || LoadingState.doneWithNoData => Center(
          child: ErrorCard(
            message: StringManager.legalUnavailable.tr,
            onRetry: controller.load,
          ),
        ),
        LoadingState.doneWithData => MarkdownView(
          source: controller.text.value,
        ),
      },
    ),
  );
}
