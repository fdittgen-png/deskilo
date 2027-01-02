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
import '../../../../core/state/settled_value.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/help_row.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/sectioned_page.dart';
import '../../../../core/ui/me_kit/me_narrow.dart';
import '../../../../core/ui/row_sign.dart';
import '../../../calendar/presentation/widgets/access_sheet.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/rights_requests.dart';
import '../../providers/profile_providers.dart';
import '../widgets/left_business_data.dart';
import '../widgets/privacy_choice_tiles.dart';
import '../widgets/privacy_erase_tile.dart';
import '../widgets/rights_requests_tile.dart';

/// The policy the store listings, the README and the help all point at.
const _kPrivacyPolicyUrl = '${ExternalHosts.projectSite}privacy.html';

/// Where the privacy page stands, which decides whose matters it holds.
enum PrivacyPlace {
  /// Among the person's own pages: what is about them and this device, then one business they choose.
  me,

  /// In a business: that business alone, with the desk of whoever decides the requests of others.
  business,

  /// By itself, for whoever has not accepted the notice yet or is not signed in.
  apart,
}

/// Privacy & data (#719): the four GDPR rights a member exercises themselves, on one screen, with the policy beside them.
///
/// WHY A SCREEN AND NOT A PARAGRAPH. A right you have to e-mail someone
/// to exercise is a right on paper. Who can see my data, who did, take
/// it with me, leave and be forgotten — each is a button that does the
/// thing, against a server that enforces the rule the button describes.
class PrivacyScreen extends ConsumerStatefulWidget {
  const PrivacyScreen({super.key, this.myDataPath, this.place = PrivacyPlace.apart});

  /// #2557 C4 — where the personal shell exports my data, one source at a
  /// time (My data › Personal information); null while the shell is off.
  /// The route hands it in, so this screen owes the personal shell nothing.
  /// When set, the legacy single-workspace share gives way to a link there.
  final String? myDataPath;

  /// Which of its places the page is opened at; the route knows it.
  final PrivacyPlace place;

  @override
  ConsumerState<PrivacyScreen> createState() => _PrivacyScreenState();
}

/// The page's state: the business its second part is about in Me.
class _PrivacyScreenState extends ConsumerState<PrivacyScreen> {
  /// The business chosen on this page; null as long as it is the open one.
  String? _chosen;

  /// Whoever the server lets decide this workspace's rights requests: an
  /// owner, or a holder of `viewPersonalData` or `managePrivacy`.
  bool _decidesRightsRequests() {
    // By name, so the profile feature takes no further import from the
    // workspace feature (the declared direction only falls); the route
    // (`/members/privacy`) and the server ask the same permissions again.
    final held = {for (final p in ref.watch(myPermissionsProvider)) p.name};
    return (ref.watch(myMemberProvider).value?.isOwner ?? false) ||
        held.contains('managePrivacy') ||
        held.contains('viewPersonalData');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final now = ref.watch(currentWorkspaceProvider).value;
    final businesses = <String, AccessBusiness>{
      for (final w in [...?ref.watch(myWorkspacesProvider).value, ?now])
        w.id: (id: w.id, name: w.name, test: w.env.isDevelopment),
    };
    final open = businesses[now?.id];
    return Scaffold(
      appBar: pageBar(context, title: l10n.privacyTitle),
      body: SectionedPage(
        id: 'privacy',
        header: const [HelpHint(HelpHintId.privacy)],
        sections: widget.place == PrivacyPlace.me ? _inMe(open, businesses) : _ofTheOpen(open, businesses),
      ),
    );
  }

  /// What is about the person and this device, and after it the business chosen.
  List<PageSection> _inMe(AccessBusiness? open, Map<String, AccessBusiness> businesses) {
    final l10n = context.l10n;
    final list = ref.watch(myWorkspacesProvider);
    final names = {for (final w in businesses.values) w.id: w.name};
    // one the person has left meanwhile is no longer there to be chosen
    final chosen = businesses[_chosen] ?? open ?? businesses.values.firstOrNull;
    return [
      PageSection(
        id: 'me',
        title: l10n.privacySectionMe,
        description: l10n.privacyIntro,
        children: [?_takeWithMe(), const PushOptOutTile(), const ErrorReportsTile(), _consent(), _policy()],
      ),
      if (chosen != null)
        PageSection(
          id: 'business',
          over: businesses.length < 2
              ? null
              : MeBusinessLine(
                  keys: 'privacy-business',
                  businesses: names,
                  tests: {for (final w in businesses.values) if (w.test) w.id},
                  chosen: chosen.id,
                  onChosen: (id) => setState(() => _chosen = id),
                  all: false,
                ),
          title: chosen.test ? '${chosen.name} · ${l10n.profilesPairDev}' : chosen.name,
          children: [
            _whoCanSee(chosen),
            RightsRequestsTile(workspaceId: chosen.id, spaceNames: names),
            SpaceNoticeTile(workspaceId: chosen.id),
            PrivacyEraseTile(id: chosen.id, name: chosen.name),
          ],
        )
      else if (!list.hasValue)
        PageSection(
          id: 'business',
          title: l10n.privacySectionRequests,
          children: [
            // a list that could not be read is not "no business": the rights stay in reach with Try again
            AsyncReadBody.part(
              value: list,
              onRetry: () => ref.invalidate(myWorkspacesProvider),
              data: (_) => const SizedBox.shrink(),
            ),
          ],
        ),
      ?_left(),
    ];
  }

  /// The businesses the person has left, each with what it keeps and the erasure; null without one. A list that could not be
  /// read says so, as somebody's right to an erasure stands behind it.
  PageSection? _left() {
    final l10n = context.l10n;
    final left = ref.watch(myLeftBusinessesProvider);
    if (!left.hasError && (left.settled ?? const []).isEmpty) return null; // empty-ok: nothing is said before the list is read
    return PageSection(
      id: 'left',
      title: l10n.privacyLeftTitle,
      description: l10n.privacyLeftIntro,
      children: [
        AsyncReadBody.part(
          value: left,
          onRetry: () => ref.invalidate(myLeftBusinessesProvider),
          data: (list) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final business in list) LeftBusinessData(business: business)],
          ),
        ),
      ],
    );
  }

  /// The page about the one business that is open.
  List<PageSection> _ofTheOpen(AccessBusiness? open, Map<String, AccessBusiness> businesses) {
    final l10n = context.l10n;
    final exportOn = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.memberDataExport);
    return [
      PageSection(
        id: 'data',
        title: l10n.privacySectionData,
        description: l10n.privacyIntro,
        children: [
          // the page by itself says nothing of a business, so its panel keeps the plain title
          _whoCanSee(widget.place == PrivacyPlace.business ? open : null),
          ?_takeWithMe(),
          // #4661 — erasure whatever the export feature says: the server asks only the self-service setting.
          if (open != null) PrivacyEraseTile(id: open.id, name: open.name),
        ],
      ),
      PageSection(
        id: 'requests',
        title: l10n.privacySectionRequests,
        children: [
          // #3278 — the personal data admin's screen: for whoever may decide the
          // workspace's rights requests (the server asks again for every write).
          if (widget.place == PrivacyPlace.business && exportOn && _decidesRightsRequests())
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
            workspaceId: open?.id,
            spaceNames: {for (final w in businesses.values) w.id: w.name},
          ),
          // #1914 — this space's own notice, and acknowledging it.
          if (open != null) SpaceNoticeTile(workspaceId: open.id),
        ],
      ),
      if (widget.place == PrivacyPlace.apart) ?_left(),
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
      PageSection(id: 'policy', title: l10n.privacySectionPolicy, children: [_consent(), _policy()]),
    ];
  }

  /// Who can see my data in [business], and who did; without one the panel answers for the open business.
  Widget _whoCanSee(AccessBusiness? business) {
    final l10n = context.l10n;
    return HelpRow(
      key: const ValueKey('privacy-who-can-see'),
      leading: const RowSign(Icons.shield_outlined),
      title: l10n.privacyWhoCanSee,
      topic: l10n.helpHintPrivacyTopic,
      anchor: HelpAnchor.privacyVisibility,
      subtitle: Text(l10n.privacyWhoCanSeeHint),
      onTap: () => showAccessSheet(context, ref, business: business),
    );
  }

  /// Taking my data with me: the way to My data, or the file of the open business; null where neither is on.
  Widget? _takeWithMe() {
    final l10n = context.l10n;
    if (widget.myDataPath case final path?) {
      return HelpRow(
        key: const ValueKey('privacy-export-my-data'),
        leading: const RowSign(Icons.download_outlined),
        title: l10n.privacyExport,
        topic: l10n.helpHintPrivacyTopic,
        anchor: HelpAnchor.privacyExport,
        subtitle: Text(l10n.privacyExportInMyData),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.go(path),
      );
    }
    if (!ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.memberDataExport)) return null;
    return HelpRow(
      key: const ValueKey('privacy-export'),
      leading: const RowSign(Icons.download_outlined),
      title: l10n.privacyExport,
      topic: l10n.helpHintPrivacyTopic,
      anchor: HelpAnchor.privacyExport,
      subtitle: Text(l10n.privacyExportHint),
      onTap: _export,
    );
  }

  /// What the person agreed to, to read again.
  Widget _consent() {
    final l10n = context.l10n;
    return HelpRow(
      key: const ValueKey('privacy-consent'),
      leading: const RowSign(Icons.fact_check_outlined),
      title: l10n.consentTitle,
      topic: l10n.helpHintPrivacyTopic,
      anchor: HelpAnchor.privacyConsent,
      subtitle: Text(l10n.consentReviewHint),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push(Routes.consentReview),
    );
  }

  /// The policy the project publishes.
  Widget _policy() => ListTile(
    key: const ValueKey('privacy-policy'),
    leading: const RowSign(Icons.policy_outlined),
    title: Text(context.l10n.privacyPolicy),
    subtitle: const Text(_kPrivacyPolicyUrl),
    trailing: const Icon(Icons.open_in_new, size: 18),
    onTap: () => ref.read(linkLauncherProvider)(Uri.parse(_kPrivacyPolicyUrl)),
  );

  /// Shares what the open business holds of the person as one file.
  Future<void> _export() async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    Map<String, Object?>? data;
    final ok = await runGuarded(
      context,
      domain: 'privacy',
      message: 'export my data failed',
      errorText: l10n.workspaceGenericError,
      action: () async {
        data = await exportMyDataOf(ref, workspace.id);
      },
    );
    // #4661 — the page may have closed during the read: nothing is shared from a page no longer shown
    if (!ok || data == null || !context.mounted) return;
    final now = ref.read(realClockProvider).now();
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
