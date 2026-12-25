// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/kit/kit_card.dart';
import '../domain/take_on_batch.dart';
import '../providers/take_on_providers.dart';
import 'take_on_batch_text.dart';
import 'take_on_texts.dart';

/// The files a business brought so far, the newest first, each with what became of it.
class TakeOnFilesList extends ConsumerWidget {
  /// The files of the business [workspaceId].
  const TakeOnFilesList({required this.workspaceId, super.key});

  /// The id of the business.
  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final files = takeOnBatchesProvider(workspaceId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.takeOnFilesTitle, style: Theme.of(context).textTheme.titleMedium),
        ),
        const SizedBox(height: AppSpacing.sm),
        AsyncReadBody<List<TakeOnBatch>>.part(
          value: ref.watch(files),
          onRetry: () => ref.invalidate(files),
          retryKey: const ValueKey('take-on-files-retry'),
          data: (batches) => batches.isEmpty
              ? Text(l10n.takeOnFilesNone)
              : KitCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, batch) in batches.indexed) ...[
                        if (i > 0) const Divider(height: AppSpacing.xl),
                        _File(batch: batch),
                      ],
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

/// One file: its name, what it brought and when, and the result; beside each other where there is room. It opens the
/// page of the file.
class _File extends StatelessWidget {
  const _File({required this.batch});

  final TakeOnBatch batch;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final format = appFormatOf(context);
    final kind = switch (batch.kind) {
      final known? => takeOnKindText(l10n, known),
      null => l10n.takeOnKindUnknown,
    };
    final file = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(batch.fileName, style: theme.textTheme.titleSmall),
        Text(
          l10n.commaPair(kind, format.dateTime(batch.broughtAt)),
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
    final result = Text(takeOnBatchText(l10n, batch, format.number), style: theme.textTheme.bodyMedium);
    final words = WindowClass.of(context).atLeast(WindowClass.expanded)
        ? Row(
            children: [
              Expanded(child: file),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: result),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [file, const SizedBox(height: AppSpacing.xs), result],
          );
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          key: ValueKey('take-on-file-${batch.id}'),
          onTap: () => unawaited(context.push(Routes.takeOnFile(batch.id))),
          child: Row(
            children: [
              Expanded(child: words),
              const SizedBox(width: AppSpacing.sm),
              Icon(Icons.chevron_right, color: theme.colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
