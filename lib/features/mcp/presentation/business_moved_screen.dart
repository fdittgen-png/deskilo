// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The first page of a business this server has let go: where it is now, what that means for the person, and the ways on. It shows
// whatever functions the business has switched on, because the server let it go and nobody here can switch anything any more.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/inline_banner.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../../core/ui/loading_view.dart';
import '../../workspace/domain/business_move.dart';
import '../../workspace/domain/move_server_unknown.dart';
import '../../workspace/domain/workspace.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/ended_access_provider.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../providers/business_moved_providers.dart';
import 'widgets/moved_code.dart';
import 'widgets/moved_go_there.dart';

/// Where the selected business is now, for each of its members.
class BusinessMovedScreen extends ConsumerWidget {
  const BusinessMovedScreen({this.actions = const [], this.elsewhere, super.key});

  /// The server and the number of the business, when it is not the selected one: a message or a notice about a business whose old records
  /// are gone opens the page although nobody belongs to it any more. Only that server is asked. Null: the selected business.
  final ({String server, String business})? elsewhere;

  /// What stands in the bar beside the title: the way to the other businesses and to the own account.
  final List<Widget> actions;

  /// Goes on into what is left of the business here.
  void _lookInto(BuildContext context, WidgetRef ref, ServerRead<BusinessMoved?> of) {
    ref.read(lookedIntoProvider.notifier).add(of);
    context.go(kHomeAddress);
  }

  /// The name of the selected business, an invented one while the app is filmed.
  String _shownName(WidgetRef ref, Workspace? workspace) => switch (workspace) {
    null => '',
    Workspace(:final id, :final name) => ref.watch(recordingPrivacyProvider) ? recordingName(id, name) : name,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).settled;
    final id = elsewhere?.business ?? workspace?.id;
    final here = elsewhere == null;
    final last = switch ((elsewhere, id)) {
      (final asked?, _) => ref.watch(movedOnServerProvider(asked)),
      (_, final id?) => ref.watch(businessMovedProvider(id)),
      _ => null,
    };
    // the one server of the page; none while it is not reached, and then an answer of before is none
    final server = elsewhere == null
        ? ref.watch(selectedMoveServerProvider)
        : switch (ref.watch(moveServerProvider(elsewhere!.server))) {
            AsyncData(:final value, isLoading: false) => value,
            _ => null,
          };
    final read = last == null || id == null ? null : onlyOf(last, server, id);
    return Scaffold(
      appBar: pageBar(context, title: l10n.businessMovedTitle, actions: actions),
      body: id == null || read == null
          ? const LoadingView()
          : SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(here ? _shownName(ref, workspace) : read.value?.value?.business ?? '', style: Theme.of(context).textTheme.titleLarge),
                      ),
                      HelpDot(l10n.businessMovedTitle, anchor: HelpAnchor.workspaceMoved),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AsyncReadBody<ServerRead<BusinessMoved?>>.part(
                    value: read,
                    onRetry: () => elsewhere == null ? ref.read(readMovedAgainProvider)(id) : ref.read(askNamedServerAgainProvider)(elsewhere!),
                    retryKey: const ValueKey('business-moved-retry'),
                    refusal: (error) => error is MoveServerUnknown ? l10n.movedServerUnknown : knownRefusalText(l10n, error),
                    data: (of) => switch (of.value) {
                      null => Text(l10n.businessMovedNot),
                      final moved => _WhereNow(of, moved, here: here),
                    },
                  ),
                  // only with the answer it goes on from
                  if (read.value case final of? when here && !(of.value?.gone ?? false)) ...[
                    const SizedBox(height: AppSpacing.lg),
                    TextButton(
                      key: const ValueKey('business-moved-look'),
                      onPressed: () => _lookInto(context, ref, of),
                      child: Text(l10n.businessMovedLook),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}

/// The new server of the business and what the person can do.
class _WhereNow extends ConsumerWidget {
  const _WhereNow(this.of, this.moved, {required this.here});

  /// The answer with its server and its business.
  final ServerRead<BusinessMoved?> of;
  final BusinessMoved moved;

  /// Whether it is the selected business: only then the own part in it is known.
  final bool here;

  /// Puts the address on the clipboard and says so.
  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: moved.address));
    if (context.mounted) AppSnack.success(context, context.l10n.kitCopied);
  }

  /// What happens to the old records here, as far as somebody has to come before; null while nothing is near.
  String? _ofRecords(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    if (moved.gone) return l10n.movedRecordsGone;
    if (moved.recordsGoAt case final goes?) return l10n.movedRecordsGo(format.date(goes));
    if (moved.recordsAskedAt case final asked?) return l10n.movedRecordsAsked(format.date(asked));
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // the page of the move closes with its function, so the way to it is shown only while it opens
    final ownerPage =
        here &&
        (ref.watch(myMemberProvider).settled?.isOwner ?? false) &&
        ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.businessesOnOtherServers);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.businessMovedTo(moved.name, moved.address, appFormatOf(context).date(moved.movedAt)),
          key: const ValueKey('business-moved-to'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (_ofRecords(context) case final said?) ...[
          InlineBanner(
            key: const ValueKey('business-moved-records'),
            icon: Icons.info_outline,
            severity: InlineBannerSeverity.info,
            text: said,
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (!moved.gone) ...[Text(l10n.businessMovedMeans), const SizedBox(height: AppSpacing.sm)],
        Text(l10n.businessMovedSignIn),
        const SizedBox(height: AppSpacing.md),
        // another server starts without the code of the one before
        if (!moved.gone) ...[MovedCode(of, key: of.keyOf('code')), const SizedBox(height: AppSpacing.md)],
        if (moved.canOpen) ...[MovedGoThere(moved, key: of.keyOf('go')), const SizedBox(height: AppSpacing.sm)],
        OutlinedButton.icon(
          key: const ValueKey('business-moved-copy'),
          onPressed: () => _copy(context),
          icon: const Icon(Icons.copy_outlined),
          label: Text(l10n.businessMovedCopy),
        ),
        // the own data are those of the server the app is on, not of a named one
        if (here) ...[
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton(
            key: const ValueKey('business-moved-data'),
            onPressed: () => unawaited(context.push(Routes.meDataProfile)),
            child: Text(l10n.businessMovedData),
          ),
        ],
        if (ownerPage) ...[
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton(
            key: const ValueKey('business-moved-owner'),
            onPressed: () => unawaited(context.push(Routes.businessMove)),
            child: Text(l10n.businessMoveTitle),
          ),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton(
            key: const ValueKey('business-moved-old-records'),
            onPressed: () => unawaited(context.push(Routes.oldRecords)),
            child: Text(l10n.oldRecordsTitle),
          ),
        ],
      ],
    );
  }
}
