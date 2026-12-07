// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1915 — the rights requests a person files with a space: what they
// asked, when it was received, by when the space answers (a calendar
// month, or the extended date and its reason) and whether it was
// answered or refused. Filing works after leaving the space too.
//
// #2558 — each request names the space it is addressed to, and an answered
// one says what the space kept, what is still open elsewhere and what it
// could not do, as the controller recorded it: "answered" alone would read
// as "all gone".
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/l10n/rights_labels.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/rights_requests.dart';
import '../../domain/rights_request.dart';
import '../../providers/profile_providers.dart';
import 'erasure_preview_view.dart';

/// The lines under a request: whom it went to, where it stands, and for an
/// answered one what was kept (with its period), still open elsewhere, or
/// not done.
String _rightsRequestLines(
  AppLocalizations l10n,
  RightsRequest request,
  DateFormat date,
  Map<String, String> spaceNames,
) {
  String stores(List<ErasureStore> list, {bool period = false}) => [
    for (final s in list)
      if (period && (s.period?.trim().isNotEmpty ?? false))
        '${erasureStoreLabel(l10n, s.store)} (${s.period!.trim()})'
      else
        erasureStoreLabel(l10n, s.store),
  ].join('; ');
  final kept = request.outcomeStores(ErasureOutcome.retained);
  final pending = request.outcomeStores(ErasureOutcome.pendingExternal);
  final failed = request.outcomeStores(ErasureOutcome.failed);
  final space = spaceNames[request.workspaceId];
  return [
    if (space != null)
      l10n.rightsRequestTarget(space)
    else
      l10n.rightsRequestTargetUnknown,
    rightsStatusLabel(
      l10n,
      status: request.status,
      dueOn: request.dueOn,
      answerBy: request.answerBy,
      date: date,
      extensionReason: request.extensionReason,
      refusalReason: request.refusalReason,
    ),
    if (kept.isNotEmpty) l10n.rightsOutcomeKept(stores(kept, period: true)),
    if (pending.isNotEmpty) l10n.rightsOutcomePending(stores(pending)),
    if (failed.isNotEmpty) l10n.rightsOutcomeFailed(stores(failed)),
  ].join('\n');
}

/// The Privacy & data row; [workspaceId] is the space the request goes to.
class RightsRequestsTile extends ConsumerWidget {
  const RightsRequestsTile({
    super.key,
    required this.workspaceId,
    this.spaceNames = const {},
  });

  final String? workspaceId;

  /// The name of each space the person can see, by id: a request names the
  /// space it went to, and a new one is filed only to a named space.
  final Map<String, String> spaceNames;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return ListTile(
      key: const ValueKey('privacy-rights-requests'),
      leading: const Icon(Icons.gavel_outlined),
      title: Text(l10n.rightsRequestsTitle),
      subtitle: Text(
        l10n.rightsRequestsHint,
      ),
      trailing: const Icon(Icons.chevron_right),
      // #4660 -- a task: a side panel at the desk, a sheet on a phone
      onTap: () => showTask<void>(
        context,
        size: TaskSize.standard,
        builder: (_) => _RightsRequestsSheet(
          workspaceId: workspaceId,
          spaceNames: spaceNames,
        ),
      ),
    );
  }
}

class _RightsRequestsSheet extends ConsumerWidget {
  const _RightsRequestsSheet({
    required this.workspaceId,
    required this.spaceNames,
  });

  final String? workspaceId;
  final Map<String, String> spaceNames;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final date = appFormatOf(context).dates(DateShape.date);
    // #4649 -- loading, a failed read with Try again, and none are three pictures
    final read = ref.watch(myRightsRequestsProvider);
    final target = spaceNames[workspaceId];
    return SafeArea(
      child: SingleChildScrollView(
        padding: AppSpacing.lgAll,
        child: Column(
          key: const ValueKey('rights-requests-sheet'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.rightsRequestsTitle,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            AsyncReadBody.part(
              value: read,
              onRetry: () => ref.invalidate(myRightsRequestsProvider),
              isEmpty: (requests) => requests.isEmpty,
              data: (requests) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
            if (requests.isEmpty)
              Text(l10n.rightsRequestsEmpty),
            for (final r in requests)
              ListTile(
                key: ValueKey('rights-request-${r.id}'),
                contentPadding: EdgeInsets.zero,
                title: Text(rightsKindLabel(l10n, r.kind)),
                subtitle: Text(
                  _rightsRequestLines(l10n, r, date, spaceNames),
                ),
              ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (workspaceId != null && target != null)
              FilledButton.icon(
                key: const ValueKey('rights-request-new'),
                icon: const Icon(Icons.add),
                label: Text(l10n.rightsRequestNew),
                onPressed: () => _new(context, ref, workspaceId!, target, date),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _new(
    BuildContext context,
    WidgetRef ref,
    String workspaceId,
    String space,
    DateFormat date,
  ) async {
    final l10n = context.l10n;
    // One id per submission: a retry after a lost answer is the same
    // request, never a second one.
    final clientRequestId = newClientRequestId();
    final fields = FormControllers({_details: ''});
    var kind = rightsRequestKinds.first;
    RightsRequest? sent;
    // #4660 -- a task with the kit's fields: a failed send keeps the form open, with what was typed
    await showAppFormSheet(
      context,
      AppFormSheet(
        title: l10n.rightsRequestAskSpace(space),
        submitLabel: l10n.rightsRequestSend,
        submitKey: const ValueKey('rights-request-send'),
        onDispose: fields.dispose,
        onSubmit: () async {
          try {
            sent = await submitRightsRequest(
              ref,
              workspaceId: workspaceId,
              kind: kind,
              details: fields.text(_details).trim(),
              clientRequestId: clientRequestId,
            );
            return null;
          } on Object catch (e, st) {
            TraceLogger.instance.error('privacy', 'rights request failed', error: e, stackTrace: st);
            return l10n.rightsRequestFailed;
          }
        },
        builder: (context, refresh) => [
          RadioGroup<String>(
            key: const ValueKey('rights-requests-tile-radio-group'),
            groupValue: kind,
            onChanged: (value) {
              kind = value ?? kind;
              refresh();
            },
            child: Column(
              children: [
                for (final k in rightsRequestKinds)
                  RadioListTile<String>(
                    key: ValueKey('rights-kind-$k'),
                    contentPadding: EdgeInsets.zero,
                    value: k,
                    title: Text(rightsKindLabel(l10n, k)),
                  ),
              ],
            ),
          ),
          const FormGap(),
          AppTextField(
            key: const ValueKey('rights-request-details'),
            controller: fields[_details],
            fieldKey: _details,
            label: l10n.rightsRequestDetails,
            maxLength: TextLimits.rightsRequestDetails,
            maxLines: 3,
          ),
        ],
      ),
    );
    if (!context.mounted || sent == null) return;
    AppSnack.success(
      context,
      l10n.rightsRequestSentTo(space, date.format(sent!.answerBy)),
    );
  }

  static const _details = 'details';
}
