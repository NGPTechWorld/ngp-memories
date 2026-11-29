import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '/core/themes/memories_tokens.dart';
import '/core/utils/string_manager.dart';
import '/data/enums/loading_state_enum.dart';
import '/features/laptop_files/laptop_files_controller.dart';
import '/features/laptop_files/widgets/laptop_file_tile.dart';
import '/features/widgets/loading_card.dart';
import '/features/widgets/notice_banner.dart';
import '/features/widgets/status_chip.dart';

/// "What's on the laptop": this phone's files, by month, with their backup status.
class LaptopFilesPage extends GetView<LaptopFilesController> {
  const LaptopFilesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(StringManager.laptopFilesTitle.tr)),
      body: SafeArea(
        child: Obx(
          () => switch (controller.state.value) {
            LoadingState.idle || LoadingState.loading => LoadingCard(
              message: StringManager.statusConnecting.tr,
            ),
            LoadingState.hasError => _Message(
              text: controller.errorMessage.value ?? '',
              tone: CardTone.failed,
              actionLabel: controller.needsPairing.value
                  ? StringManager.pairAgain.tr
                  : StringManager.retry.tr,
              onAction: controller.needsPairing.value
                  ? controller.pairAgain
                  : controller.load,
            ),
            LoadingState.doneWithNoData => _Message(
              text: StringManager.filesEmpty.tr,
              tone: CardTone.pending,
              actionLabel: StringManager.retry.tr,
              onAction: controller.load,
            ),
            LoadingState.doneWithData => _FileList(controller: controller),
          },
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.text,
    required this.tone,
    required this.actionLabel,
    required this.onAction,
  });

  final String text;
  final CardTone tone;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsetsDirectional.all(context.tokens.pagePadding),
      children: [
        NoticeBanner(
          text: text,
          tone: tone,
          actionLabel: actionLabel,
          onAction: onAction,
        ),
      ],
    );
  }
}

class _FileList extends StatelessWidget {
  const _FileList({required this.controller});

  final LaptopFilesController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    // Its own Obx: the filter, the search and the list are read here, not in the page's Obx.
    return Obx(() => _build(context, tokens, text));
  }

  Widget _build(BuildContext context, MemoriesTokens tokens, TextTheme text) {
    final groups = controller.groups;
    return RefreshIndicator(
      onRefresh: controller.load,
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: EdgeInsetsDirectional.all(tokens.pagePadding),
            sliver: SliverList.list(
              children: [
                TextField(
                  key: const ValueKey('files-search'),
                  onChanged: controller.setQuery,
                  decoration: InputDecoration(
                    hintText: StringManager.filesSearchHint.tr,
                    prefixIcon: const Icon(Icons.search_rounded),
                  ),
                ),
                SizedBox(height: tokens.contentGap),
                Wrap(
                  spacing: tokens.iconLabelGap,
                  runSpacing: tokens.iconLabelGap,
                  children: [
                    for (final value in controller.filters)
                      ChoiceChip(
                        key: ValueKey('filter-${value.name}'),
                        label: Text(controller.filterLabel(value)),
                        selected: controller.filter.value == value,
                        onSelected: (_) => controller.setFilter(value),
                      ),
                  ],
                ),
                if (controller.showsLimitedNote) ...[
                  SizedBox(height: tokens.contentGap),
                  NoticeBanner(
                    text: StringManager.filesLimitedNote.tr,
                    tone: CardTone.pending,
                  ),
                ],
                if (controller.hasNoMatch) ...[
                  SizedBox(height: tokens.sectionGap),
                  Text(
                    StringManager.filesNoMatch.tr,
                    textAlign: TextAlign.center,
                    style: text.bodyLarge,
                  ),
                ],
              ],
            ),
          ),
          for (final group in groups) ...[
            SliverPadding(
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: tokens.pagePadding,
              ),
              sliver: SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsetsDirectional.only(
                    bottom: tokens.iconLabelGap,
                  ),
                  child: Text(group.label, style: text.titleMedium),
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsetsDirectional.only(
                start: tokens.pagePadding,
                end: tokens.pagePadding,
                bottom: tokens.sectionGap,
              ),
              sliver: SliverList.builder(
                itemCount: group.files.length,
                itemBuilder: (context, index) => LaptopFileTile(
                  file: group.files[index],
                  controller: controller,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
