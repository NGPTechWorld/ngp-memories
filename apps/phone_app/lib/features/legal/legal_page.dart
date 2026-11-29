import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:get/get.dart';

import '/core/themes/memories_tokens.dart';
import '/core/utils/string_manager.dart';
import '/data/enums/loading_state_enum.dart';
import '/features/legal/legal_controller.dart';
import '/features/widgets/loading_card.dart';
import '/features/widgets/notice_banner.dart';
import '/features/widgets/status_chip.dart';

/// A legal document rendered from its markdown asset: scrolls, selectable, follows RTL.
class LegalPage extends GetView<LegalController> {
  const LegalPage({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Scaffold(
      appBar: AppBar(title: Text(controller.title)),
      body: SafeArea(
        child: Obx(
          () => switch (controller.state.value) {
            LoadingState.idle || LoadingState.loading => const LoadingCard(),
            LoadingState.hasError || LoadingState.doneWithNoData => ListView(
              padding: EdgeInsetsDirectional.all(tokens.pagePadding),
              children: [
                NoticeBanner(
                  text: StringManager.errorGeneric.tr,
                  tone: CardTone.failed,
                  actionLabel: StringManager.retry.tr,
                  onAction: controller.load,
                ),
              ],
            ),
            LoadingState.doneWithData => Markdown(
              data: controller.markdown.value,
              selectable: true,
              // Same on both sides, so it is direction-neutral.
              padding: EdgeInsets.all(tokens.pagePadding),
              styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)),
            ),
          },
        ),
      ),
    );
  }
}
