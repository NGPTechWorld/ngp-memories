import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import 'package:laptop_app/core/themes/memories_tokens.dart';
import 'package:laptop_app/core/utils/string_manager.dart';
import 'package:laptop_app/features/widgets/settings_form.dart';

/// Folder, computer name and port fields bound to a [SettingsForm] controller.
class SettingsFields extends StatelessWidget {
  const SettingsFields({super.key, required this.form});

  final SettingsForm form;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          StringManager.fieldLibraryFolder.tr,
          style: theme.textTheme.labelLarge,
        ),
        SizedBox(height: tokens.spacingXs),
        Obx(
          () => Row(
            children: [
              Expanded(
                child: InputDecorator(
                  decoration: InputDecoration(
                    errorText: form.folderError.value?.tr,
                    prefixIcon: const Icon(Icons.folder_outlined),
                  ),
                  child: SelectableText(
                    form.libraryPath.value,
                    style: theme.textTheme.bodyLarge,
                  ),
                ),
              ),
              SizedBox(width: tokens.iconLabelGap),
              OutlinedButton(
                onPressed: form.pickFolder,
                child: Text(StringManager.actionChooseFolder.tr),
              ),
            ],
          ),
        ),
        SizedBox(height: tokens.contentGap),
        Obx(
          () => TextField(
            controller: form.nameController,
            decoration: InputDecoration(
              labelText: StringManager.fieldLaptopName.tr,
              helperText: StringManager.fieldLaptopNameHint.tr,
              errorText: form.nameError.value?.tr,
              prefixIcon: const Icon(Icons.laptop_outlined),
            ),
          ),
        ),
        SizedBox(height: tokens.contentGap),
        Obx(
          () => TextField(
            controller: form.portController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: StringManager.fieldPort.tr,
              helperText: StringManager.fieldPortHint.tr,
              errorText: form.portError.value?.tr,
              prefixIcon: const Icon(Icons.lan_outlined),
            ),
          ),
        ),
      ],
    );
  }
}
