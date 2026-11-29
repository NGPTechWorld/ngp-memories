import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'package:laptop_app/core/themes/memories_tokens.dart';
import 'package:laptop_app/core/themes/token_values.dart';
import 'package:laptop_app/core/utils/formatters.dart';
import 'package:laptop_app/core/utils/string_manager.dart';
import 'package:laptop_app/data/entity/lan_address.dart';
import 'package:laptop_app/features/home/home_controller.dart';
import 'package:laptop_app/features/widgets/state_views.dart';
import 'package:laptop_app/features/widgets/status_chip.dart';

/// The pairing QR with its expiry, a refresh button and the network to pair on.
class PairCard extends StatelessWidget {
  const PairCard({super.key, required this.controller});

  final HomeController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    // A QR needs dark modules on a light ground in both themes to scan reliably.
    const qrGround = TokenValues.lightScheme;
    return SectionCard(
      title: StringManager.pairTitle.tr,
      child: Obx(() {
        final code = controller.pairingCode.value;
        final addresses = controller.addresses;
        if (addresses.isEmpty || code == null) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StatusBanner(
                kind: StatusKind.pending,
                message: StringManager.pairNoNetwork.tr,
              ),
              SizedBox(height: tokens.contentGap),
              OutlinedButton.icon(
                onPressed: controller.load,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(StringManager.actionRetry.tr),
              ),
            ],
          );
        }
        final expired = controller.isCodeExpired;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(StringManager.pairBody.tr, style: theme.textTheme.bodyLarge),
            SizedBox(height: tokens.contentGap),
            Center(
              child: Opacity(
                opacity: expired ? 0.15 : 1,
                child: Container(
                  padding: EdgeInsetsDirectional.all(tokens.contentGap),
                  decoration: BoxDecoration(
                    color: qrGround.surfaceContainer,
                    borderRadius: BorderRadius.circular(tokens.radiusButton),
                  ),
                  child: QrImageView(
                    data: code.payload,
                    size: tokens.qrSize,
                    backgroundColor: qrGround.surfaceContainer,
                    eyeStyle: QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: qrGround.onSurface,
                    ),
                    dataModuleStyle: QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: qrGround.onSurface,
                    ),
                    semanticsLabel: StringManager.pairTitle.tr,
                  ),
                ),
              ),
            ),
            SizedBox(height: tokens.contentGap),
            if (expired)
              StatusBanner(
                kind: StatusKind.pending,
                message: StringManager.pairExpired.tr,
              )
            else
              Row(
                children: [
                  Icon(
                    Icons.schedule_rounded,
                    size: tokens.iconStatus,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  SizedBox(width: tokens.iconLabelGap),
                  Expanded(
                    child: Text(
                      StringManager.pairExpiresIn.trParams({
                        'time': Formatters.countdown(controller.codeRemaining),
                        'clock': Formatters.clock(code.expiresAt.toLocal()),
                      }),
                      style: theme.textTheme.bodyLarge,
                    ),
                  ),
                ],
              ),
            SizedBox(height: tokens.iconLabelGap),
            Text(StringManager.pairSingleUse.tr, style: muted),
            SizedBox(height: tokens.contentGap),
            if (addresses.length > 1)
              DropdownButtonFormField<LanAddress>(
                initialValue: controller.selectedAddress.value,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: StringManager.pairNetwork.tr,
                ),
                items: [
                  for (final address in addresses)
                    DropdownMenuItem(
                      value: address,
                      child: Text(
                        '${address.address} · ${address.interfaceName}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (address) {
                  if (address != null) controller.selectAddress(address);
                },
              )
            else
              Text(
                '${StringManager.pairNetwork.tr}: '
                '${code.host} · ${addresses.single.interfaceName}',
                style: muted,
              ),
            SizedBox(height: tokens.contentGap),
            FilledButton.icon(
              onPressed: controller.refreshCode,
              icon: const Icon(Icons.qr_code_2_rounded),
              label: Text(StringManager.actionNewCode.tr),
            ),
          ],
        );
      }),
    );
  }
}
