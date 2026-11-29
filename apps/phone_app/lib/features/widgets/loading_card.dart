import 'package:flutter/material.dart';

import '/core/themes/memories_tokens.dart';

/// Full-area loading state with an explanation of what is happening.
class LoadingCard extends StatelessWidget {
  const LoadingCard({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Center(
      child: Padding(
        padding: EdgeInsetsDirectional.all(tokens.pagePadding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            if (message != null) ...[
              SizedBox(height: tokens.contentGap),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
