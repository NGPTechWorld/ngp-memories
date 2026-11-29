import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:laptop_app/core/themes/memories_tokens.dart';
import 'package:laptop_app/core/utils/string_manager.dart';

/// Loading, empty and error views for `LoadingState`.
class LoadingCard extends StatelessWidget {
  const LoadingCard({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CircularProgressIndicator(),
        SizedBox(height: context.tokens.contentGap),
        Text(StringManager.loading.tr),
      ],
    ),
  );
}

class EmptyCard extends StatelessWidget {
  const EmptyCard({super.key, required this.message, this.icon});

  final String message;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: EdgeInsetsDirectional.all(tokens.cardPadding),
        child: Row(
          children: [
            Icon(
              icon ?? Icons.phone_iphone_rounded,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            SizedBox(width: tokens.iconLabelGap),
            Expanded(child: Text(message, style: theme.textTheme.bodyLarge)),
          ],
        ),
      ),
    );
  }
}

class ErrorCard extends StatelessWidget {
  const ErrorCard({
    super.key,
    required this.message,
    this.detail,
    this.onRetry,
    this.actions = const [],
  });

  final String message;
  final String? detail;
  final VoidCallback? onRetry;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final colors = tokens.status.error;
    return Card(
      child: Padding(
        padding: EdgeInsetsDirectional.all(tokens.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  color: colors.onSurface,
                  size: tokens.iconRegular,
                ),
                SizedBox(width: tokens.iconLabelGap),
                Expanded(
                  child: Text(message, style: theme.textTheme.bodyLarge),
                ),
              ],
            ),
            if (detail != null) ...[
              SizedBox(height: tokens.iconLabelGap),
              SelectableText(
                detail!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            SizedBox(height: tokens.contentGap),
            Wrap(
              spacing: tokens.iconLabelGap,
              runSpacing: tokens.iconLabelGap,
              children: [
                if (onRetry != null)
                  FilledButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(StringManager.actionRetry.tr),
                  ),
                ...actions,
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A card with a section title.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Card(
      child: Padding(
        padding: EdgeInsetsDirectional.all(tokens.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            SizedBox(height: tokens.contentGap),
            child,
          ],
        ),
      ),
    );
  }
}

/// Shows [message] once as a snack bar whenever it is set, then clears it.
class MessageListener extends StatefulWidget {
  const MessageListener({
    super.key,
    required this.message,
    required this.child,
  });

  final RxnString message;
  final Widget child;

  @override
  State<MessageListener> createState() => _MessageListenerState();
}

class _MessageListenerState extends State<MessageListener> {
  Worker? _worker;

  @override
  void initState() {
    super.initState();
    _worker = ever<String?>(widget.message, (text) {
      if (text == null || !mounted) return;
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text(text)));
      widget.message.value = null;
    });
  }

  @override
  void dispose() {
    _worker?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
