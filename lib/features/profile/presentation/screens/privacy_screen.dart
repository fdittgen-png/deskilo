// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_hint.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/links/external_hosts.dart';
import '../../../../core/links/link_launcher.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/share/file_sharer.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/help_row.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/sectioned_page.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../core/ui/row_sign.dart';
import '../../../auth/providers/sign_out.dart';
import '../../../calendar/presentation/widgets/access_sheet.dart';
import '../../../calendar/providers/calendar_providers.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/rights_requests.dart';
import '../../domain/rights_request.dart' show ErasurePreview;
import '../widgets/erasure_preview_view.dart';
import '../widgets/privacy_choice_tiles.dart';
import '../widgets/rights_requests_tile.dart';

/// The policy the store listings, the README and the help all point at.
const _kPrivacyPolicyUrl = '${ExternalHosts.projectSite}privacy.html';

/// Settings → Privacy & data (#719): the four GDPR rights a member
/// exercises themselves, on one screen, with the policy beside them.
///
/// WHY A SCREEN AND NOT A PARAGRAPH. A right you have to e-mail someone
/// to exercise is a right on paper. Who can see my data, who did, take
/// it with me, leave and be forgotten — each is a button that does the
/// thing, against a server that enforces the rule the button describes.
class PrivacyScreen extends ConsumerWidget {
  const PrivacyScreen({super.key, this.myDataPath});

  /// #2557 C4 — where the personal shell exports my data, one source at a
  /// time (My data › Personal information); null while the shell is off.
  /// The route hands it in, so this screen owes the personal shell nothing.
  /// When set, the legacy single-workspace share gives way to a link there.
  final String? myDataPath;

  /// Whoever the server lets decide this workspace's rights requests: an
  /// owner, or a holder of `viewPersonalData` or `managePrivacy`.
  bool _decidesRightsRequests(WidgetRef ref) {
    // By name, so the profile feature takes no further import from the
    // workspace feature (the declared direction only falls); the route
    // (`/members/privacy`) and the server ask the same permissions again.
    final held = {for (final p in ref.watch(myPermissionsProvider)) p.name};
    return (ref.watch(myMemberProvider).value?.isOwner ?? false) ||
        held.contains('managePrivacy') ||
        held.contains('viewPersonalData');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final features = ref.watch(enabledFeaturesSyncProvider);
    final exportOn = features.contains(WorkspaceFeature.memberDataExport);

    return Scaffold(
      appBar: pageBar(context, title: l10n.privacyTitle),
      body: SectionedPage(
        id: 'privacy',
        header: const [HelpHint(HelpHintId.privacy)],
        sections: [
          PageSection(
            id: 'data',
            title: l10n.privacySectionData,
            description: l10n.privacyIntro,
            children: [
        HelpRow(
          key: const ValueKey('privacy-who-can-see'),
          leading: const RowSign(Icons.shield_outlined),
          title: l10n.privacyWhoCanSee,
          topic: l10n.helpHintPrivacyTopic,
          anchor: HelpAnchor.privacyVisibility,
          subtitle: Text(l10n.privacyWhoCanSeeHint),
          onTap: () => showAccessSheet(context, ref),
        ),
        if (myDataPath case final path?)
          HelpRow(
            key: const ValueKey('privacy-export-my-data'),
            leading: const RowSign(Icons.download_outlined),
            title: l10n.privacyExport,
            topic: l10n.helpHintPrivacyTopic,
            anchor: HelpAnchor.privacyExport,
            subtitle: Text(l10n.privacyExportInMyData),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go(path),
          )
        else if (exportOn)
          HelpRow(
            key: const ValueKey('privacy-export'),
            leading: const RowSign(Icons.download_outlined),
            title: l10n.privacyExport,
            topic: l10n.helpHintPrivacyTopic,
            anchor: HelpAnchor.privacyExport,
            subtitle: Text(l10n.privacyExportHint),
            onTap: () => _export(context, ref),
          ),
        // #4661 — erasure whatever the export feature says: the server asks only the self-service setting.
        const PrivacyEraseTile(),
            ],
          ),
          PageSection(
            id: 'requests',
            title: l10n.privacySectionRequests,
            children: [
        // #3278 — the personal data admin's screen: for whoever may decide the
        // workspace's rights requests (the server asks again for every write).
        if (exportOn && _decidesRightsRequests(ref))
          ListTile(
            key: const ValueKey('privacy-admin-open'),
            leading: const RowSign(Icons.admin_panel_settings_outlined),
            title: Text(l10n.privacyAdminOpenTile),
            subtitle: Text(l10n.privacyAdminIntro),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.membersPrivacy),
          ),
        // #1915 — rights requests: filed, dated, answered or refused.
        RightsRequestsTile(
          workspaceId: ref.watch(currentWorkspaceProvider).value?.id,
          spaceNames: {
            for (final w in [...?ref.watch(myWorkspacesProvider).value])
              w.id: w.name,
            if (ref.watch(currentWorkspaceProvider).value case final w?)
              w.id: w.name,
          },
        ),
        // #1914 — this space's own notice, and acknowledging it.
        const SpaceNoticeTile(),
            ],
          ),
          PageSection(
            id: 'device',
            title: l10n.privacySectionDevice,
            children: const [
        // #1914 — optional push delivery, off or on for this device.
        PushOptOutTile(),
        // #4416 — errors the app records, to this installation or not.
        ErrorReportsTile(),
            ],
          ),
          PageSection(
            id: 'policy',
            title: l10n.privacySectionPolicy,
            children: [
        HelpRow(
          key: const ValueKey('privacy-consent'),
          leading: const RowSign(Icons.fact_check_outlined),
          title: l10n.consentTitle,
          topic: l10n.helpHintPrivacyTopic,
          anchor: HelpAnchor.privacyConsent,
          subtitle: Text(l10n.consentReviewHint),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(Routes.consentReview),
        ),
        ListTile(
          key: const ValueKey('privacy-policy'),
          leading: const RowSign(Icons.policy_outlined),
          title: Text(l10n.privacyPolicy),
          subtitle: const Text(_kPrivacyPolicyUrl),
          trailing: const Icon(Icons.open_in_new, size: 18),
          onTap: () => ref.read(linkLauncherProvider)(Uri.parse(_kPrivacyPolicyUrl)),
        ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    Map<String, dynamic>? data;
    final ok = await runGuarded(
      context,
      domain: 'privacy',
      message: 'export my data failed',
      errorText: l10n.workspaceGenericError,
      action: () async {
        data = await ref.read(calendarRepositoryProvider).exportMyData(workspace.id);
      },
    );
    // #4661 — the page may have closed during the read: nothing is shared from a page no longer shown
    if (!ok || data == null || !context.mounted) return;
    final now = ref.read(clockProvider).now();
    final bytes = Uint8List.fromList(
      utf8.encode(const JsonEncoder.withIndent('  ').convert(data)),
    );
    await ref.read(fileSharerProvider)(
      bytes: bytes,
      fileName: 'deskilo-my-data-${now.toIso8601String().substring(0, 10)}.json',
      mimeType: 'application/json',
      text: l10n.privacyExportShareText,
    );
  }
}

/// The erase row of the privacy page: disabled for the owner, who hands the space over first.
class PrivacyEraseTile extends ConsumerStatefulWidget {
  const PrivacyEraseTile({super.key});

  @override
  ConsumerState<PrivacyEraseTile> createState() => _PrivacyEraseTileState();
}

class _PrivacyEraseTileState extends ConsumerState<PrivacyEraseTile> {
  /// A question is being prepared or asked: a second tap opens nothing.
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final error = Theme.of(context).colorScheme.error;
    final isOwner = ref.watch(myMemberProvider).value?.isOwner ?? false;
    return ListTile(
      key: const ValueKey('privacy-erase'),
      leading: RowSign(Icons.person_remove_outlined, color: error),
      // #1185 — the destructive row keeps its error colour AND the help symbol where the other rows have theirs
      title: Text(l10n.privacyErase, style: TextStyle(color: error)),
      trailing: HelpColumn(topic: l10n.helpHintPrivacyTopic, anchor: HelpAnchor.privacyErase),
      subtitle: Text(isOwner ? l10n.privacyEraseOwner : l10n.privacyEraseHint),
      enabled: !isOwner,
      onTap: isOwner || _busy ? null : _erase,
    );
  }

  Future<void> _erase() async {
    // Two taps in one frame both arrive before the row is rebuilt without its action.
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _ask();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _ask() async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    // #1915 — say what goes and what stays before anything is asked.
    final preview = await previewErasureOrNull(ref, workspace.id);
    if (!mounted) return;
    final confirmed = await showAppDialog<bool>(
      context: context,
      // An irreversible question is closed by Cancel, never by a stray tap beside it.
      barrierDismissible: false,
      builder: (_) =>
          _EraseQuestion(spaceName: workspace.name, preview: preview),
    );
    if (confirmed != true || !mounted) return;
    final server = ref.read(calendarRepositoryProvider), eraseHere = prepareDeviceErasure(ref, workspace.id);
    final ok = await runGuarded(
      context,
      domain: 'privacy',
      message: 'erase my membership failed',
      errorText: l10n.workspaceGenericError,
      // the device follows the server at once, whether or not the page is still open by then
      action: () async {
        await server.eraseMyMembership(workspace.id);
        await eraseHere();
      },
    );
    if (!ok || !mounted) return;
    AppSnack.success(context, l10n.privacyErasedIn(workspace.name));
    await signOutAndForget(ref);
    if (mounted) context.go(Routes.auth);
  }
}

/// The irreversible question, typed like the workspace reset: its confirm is offered only once the phrase matches.
class _EraseQuestion extends StatefulWidget {
  const _EraseQuestion({required this.spaceName, required this.preview});

  final String spaceName;
  final ErasurePreview? preview;

  @override
  State<_EraseQuestion> createState() => _EraseQuestionState();
}

class _EraseQuestionState extends State<_EraseQuestion> {
  final _phrase = TextEditingController();

  @override
  void dispose() {
    _phrase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final phrase = l10n.privacyEraseConfirmPhrase;
    return AlertDialog(
      title: Text(l10n.privacyErase),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // #2558 — the one space this erases, by name: not the account, not the person's other spaces.
            Text(
              l10n.privacyEraseTarget(widget.spaceName),
              key: const ValueKey('privacy-erase-target'),
            ),
            const SizedBox(height: AppSpacing.md),
            if (widget.preview case final preview?) ...[
              ErasurePreviewView(preview: preview),
              const SizedBox(height: AppSpacing.md),
            ],
            Text(l10n.privacyEraseConfirmHint(phrase)),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              key: const ValueKey('privacy-erase-phrase'),
              controller: _phrase,
              autofocus: true,
              label: l10n.privacyErasePhraseLabel,
              hint: phrase,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('privacy-erase-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        ValueListenableBuilder(
          valueListenable: _phrase,
          builder: (context, value, _) => FilledButton(
            key: const ValueKey('privacy-erase-confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: value.text.trim() == phrase
                ? () => Navigator.of(context).pop(true)
                : null,
            child: Text(l10n.privacyEraseConfirmButton),
          ),
        ),
      ],
    );
  }
}
