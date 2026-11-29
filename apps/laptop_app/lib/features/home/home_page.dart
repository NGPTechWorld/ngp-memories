import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:laptop_app/core/themes/memories_tokens.dart';
import 'package:laptop_app/core/utils/formatters.dart';
import 'package:laptop_app/core/utils/string_manager.dart';
import 'package:laptop_app/data/enums/loading_state_enum.dart';
import 'package:laptop_app/features/home/home_controller.dart';
import 'package:laptop_app/features/home/widgets/pair_card.dart';
import 'package:laptop_app/features/home/widgets/server_status_card.dart';
import 'package:laptop_app/features/widgets/coverage_card.dart';
import 'package:laptop_app/features/widgets/coverage_card_model.dart';
import 'package:laptop_app/features/widgets/state_views.dart';
import 'package:laptop_app/features/widgets/status_chip.dart';

/// Coverage first (start side), computer status and pairing beside it when the window is wide
/// (brand guide "الشاشة الرئيسية"); one column otherwise.
class HomePage extends GetView<HomeController> {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Obx(() {
      switch (controller.state.value) {
        case LoadingState.idle || LoadingState.loading:
          return const LoadingCard();
        case LoadingState.hasError:
          return Padding(
            padding: EdgeInsetsDirectional.all(tokens.pageDesktop),
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: ErrorCard(
                message: StringManager.errorServerNotRunning.tr,
                onRetry: controller.load,
              ),
            ),
          );
        case LoadingState.doneWithData || LoadingState.doneWithNoData:
          return LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= tokens.twoColumnBreakpoint;
              final coverage = _CoverageColumn(controller: controller);
              final side = Column(
                children: [
                  ServerStatusCard(controller: controller),
                  SizedBox(height: tokens.sectionGap),
                  PairCard(controller: controller),
                ],
              );
              return SingleChildScrollView(
                padding: EdgeInsetsDirectional.all(tokens.pageDesktop),
                child: Column(
                  children: [
                    Obx(
                      () =>
                          controller.status.value?.showCertificateNotice ??
                              false
                          ? Padding(
                              padding: EdgeInsetsDirectional.only(
                                bottom: tokens.sectionGap,
                              ),
                              child: StatusBanner(
                                kind: StatusKind.error,
                                message: StringManager.certRegenerated.tr,
                                action: TextButton(
                                  onPressed:
                                      controller.dismissCertificateNotice,
                                  child: Text(StringManager.actionGotIt.tr),
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 3, child: coverage),
                          SizedBox(width: tokens.sectionGap),
                          Expanded(flex: 2, child: side),
                        ],
                      )
                    else ...[
                      coverage,
                      SizedBox(height: tokens.sectionGap),
                      side,
                    ],
                  ],
                ),
              );
            },
          );
      }
    });
  }
}

class _CoverageColumn extends StatelessWidget {
  const _CoverageColumn({required this.controller});

  final HomeController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Obx(() {
      final devices = controller.devices;
      final now = controller.now.value;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            StringManager.coverageTitle.tr,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          SizedBox(height: tokens.contentGap),
          if (devices.isEmpty)
            EmptyCard(message: StringManager.devicesEmpty.tr)
          else
            for (final device in devices) ...[
              CoverageCard(
                model: CoverageCardModel.from(
                  device: device,
                  progress: controller.progressFor(device.deviceId),
                  nowUtc: now,
                  batchTotal: controller.batchTotal(device),
                ),
                footer: device.lastSeenAt == null
                    ? null
                    : StringManager.lastSeen.trParams({
                        'time': Formatters.moment(device.lastSeenAt!, now),
                      }),
              ),
              SizedBox(height: tokens.contentGap),
            ],
        ],
      );
    });
  }
}
