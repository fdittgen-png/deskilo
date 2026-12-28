// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../domain/workspace_template.dart';
import '../../providers/template_search_providers.dart';
import '../../providers/workspace_providers.dart';
import 'template_apply_sheet.dart';

/// The business the reader applies configurations in, or null where they may not.
String? _applyingIn(WidgetRef ref) =>
    ref.watch(myMemberProvider).value?.actsAsOwner ?? false ? ref.watch(currentWorkspaceProvider).value?.id : null;

/// Says that [template] has a newer version than the one this business used, with the preview as its one action. Nothing
/// where the version is the same, where it was never used, or while that is not known.
class NewerVersionNotice extends ConsumerWidget {
  const NewerVersionNotice({super.key, required this.template});

  final WorkspaceTemplate template;

  /// Opens the preview of [template], which decides what is applied, and says how much was. Nothing is applied before.
  static Future<void> openPreview(BuildContext context, WidgetRef ref, String workspaceId, WorkspaceTemplate template) async {
    final l10n = context.l10n;
    final count = await showTemplateApplySheet(context, ref, workspaceId, template);
    if (count == null || !context.mounted) return;
    ref.invalidate(newerTemplateVersionsProvider(workspaceId));
    AppSnack.success(context, l10n.libraryAppliedChanges(count));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspaceId = _applyingIn(ref);
    if (workspaceId == null) return const SizedBox.shrink();
    final newer = ref
        .watch(newerTemplateVersionsProvider(workspaceId))
        .value
        ?.where((v) => v.templateId == template.id)
        .firstOrNull;
    if (newer == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    return Padding(
      key: ValueKey('newer-version-${template.key}'),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
      child: Wrap(
        spacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(l10n.libraryNewerVersion('${newer.version}', '${newer.used}'), style: Theme.of(context).textTheme.titleSmall),
          TextButton(
            key: ValueKey('newer-version-open-${template.key}'),
            onPressed: () => openPreview(context, ref, workspaceId, template),
            child: Text(l10n.libraryNewerVersionOpen),
          ),
        ],
      ),
    );
  }
}

/// Says once for a page that the newer versions could not be read, with a way to try again; nothing otherwise.
class NewerVersionsUnread extends ConsumerWidget {
  const NewerVersionsUnread({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspaceId = _applyingIn(ref);
    if (workspaceId == null) return const SizedBox.shrink();
    final read = ref.watch(newerTemplateVersionsProvider(workspaceId));
    if (!read.hasError || read.hasValue) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: ReadFailureBanner(
        key: const ValueKey('newer-versions-unread'),
        error: read.error!,
        onRetry: () => ref.invalidate(newerTemplateVersionsProvider(workspaceId)),
      ),
    );
  }
}
