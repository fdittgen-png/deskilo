// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/route_classes.dart';
import '../../../../app/shell/main_activity_device.dart' show mainActivityFirstTile;
import '../../../../app/shell/shell_drawer.dart' show navigationDefaultProvider;
import '../../../../core/files/file_drop.dart';
import '../../../../core/files/file_picker.dart';
import '../../../../core/help/guide_site.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/help/help_hint_providers.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/l10n/lexicon.dart';
import '../../../../core/looking_around/look_providers.dart';
import '../../../../core/navigation/navigation_style.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/navigation/start_page_menu.dart';
import '../../../../core/phone/phone_entry.dart';
import '../../../../core/privacy/recording_banner.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/app_tab_bar.dart';
import '../../../../core/ui/country_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/help_row.dart';
import '../../../../core/ui/kit/page_back_button.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../core/ui/row_sign.dart';
import '../../../../core/ui/settings_dialog.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../auth/presentation/widgets/badge_pin_tile.dart';
import '../../../mcp/presentation/widgets/mcp_settings_tiles.dart';
import '../../../reservations/domain/default_booking_period.dart';
import '../../../reservations/providers/default_period_controller.dart';
import '../../../workspace/domain/booking_granularity.dart';
import '../../../workspace/domain/member.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/domain/workspace_permission.dart';
import '../../../workspace/presentation/widgets/instance_owner_tile.dart';
import '../../../workspace/presentation/widgets/my_badge_tile.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/personal_preferences.dart';
import '../../domain/profile.dart';
import '../../domain/profile_photo_limits.dart';
import '../../providers/personal_appearance_providers.dart';
import '../../providers/personal_preferences_providers.dart';
import '../../providers/profile_providers.dart';
import '../widgets/member_avatar.dart';
import '../widgets/preference_scope_controls.dart';
import '../widgets/private_values_tile.dart';
import '../widgets/regional_formats_section.dart';
import '../widgets/settings_about_section.dart';
import '../widgets/settings_advanced_section.dart';
import '../widgets/settings_task_section.dart';
import '../widgets/settings_workspace_sections.dart';
import '../widgets/webmcp_device_switch_tile.dart';
import '../widgets/whatsapp_dialog.dart';

part '../widgets/account_settings_dialogs.dart';
part '../widgets/account_settings_tiles.dart';

/// App settings. Sign-out lives here; more sections arrive with their Epics.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key, this.masterDataOpens, this.membersEntry, this.membershipPlan});

  /// #4737 -- whether the business's master data opens for these features and rights: the router's own rule, so
  /// the business tab lists Master data exactly where the menu does.
  final bool Function(Set<WorkspaceFeature> features, Set<WorkspacePermission> held)? masterDataOpens;

  /// The page about the members the menu opens for this person, with its title; wired by the app.
  final ({String route, String title})? Function(
    AppLocalizations l10n, Set<WorkspaceFeature> features, Set<WorkspacePermission> held)? membersEntry;

  /// #4844 -- the member's plan and this month's allowance, no amounts: the first row of My membership.
  final Widget Function(String memberId)? membershipPlan;
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  int _scope = 0;

  /// Reverts THIS kiosk profile to a regular member (0056): confirm,
  /// call the self RPC, refresh the membership so the router's kiosk
  /// gate never comes back.
  Future<void> _revertKiosk(
    BuildContext context,
    WidgetRef ref,
    String workspaceId,
  ) async {
    final l10n = context.l10n;
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.kioskRevertTitle),
        content: Text(
          l10n.kioskRevertDesc,
        ),
        actions: [
          TextButton(
            key: const ValueKey('kiosk-revert-cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            key: const ValueKey('kiosk-revert-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.memberUnmakeKiosk),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(workspaceRepositoryProvider).unsetMyKiosk(workspaceId);
    } on Object catch (e, st) {
      debugPrint('kiosk revert failed: $e\n$st');
      TraceLogger.instance.error(
        'workspace',
        'kiosk revert failed',
        error: e,
        stackTrace: st,
      );
      if (!context.mounted) return;
      AppSnack.error(context, l10n.workspaceGenericError);
      return;
    }
    ref
      ..invalidate(myMemberProvider)
      ..invalidate(workspaceMembersProvider);
    if (!context.mounted) return;
    AppSnack.success(
      context,
      l10n.kioskRevertDone,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final myProfile = ref.watch(myProfileProvider).value;
    final myMember = ref.watch(myMemberProvider).value;
    final canAdminister = myMember?.canAdminister ?? false;
    // #982/#1307 — the matrix decides what the sections show, never
    // `isOwner || canAdminister`.
    final perms = ref.watch(myPermissionsProvider);
    final devMode = ref.watch(devModeProvider).value ?? false;
    final features = ref.watch(enabledFeaturesSyncProvider);
    final colorScheme = Theme.of(context).colorScheme;
    final labels = l10n;
    final workspaceTiles = workspaceSettingsTiles(context, ref, l10n: l10n,
      perms: perms, features: features,
      facts: (
        canAdminister: canAdminister,
        declaresKind: ref.watch(mayDeclareEnvironmentProvider),
        hasTwin: ref.watch(currentWorkspaceProvider).value?.pairId.isNotEmpty ?? false,
        masterData: widget.masterDataOpens?.call(features, perms) ?? false,
        members: widget.membersEntry?.call(l10n, features, perms),
      ));
    final scope = workspaceTiles.isEmpty ? 0 : _scope;
    // Where a person starts here on a phone, nothing lies below: the menu is their way on, not a back that ends here.
    final menu = PageBackButton.fallback(context) == null ? null : ref.watch(startPageMenuProvider('/settings'));
    return DefaultTabController(key: ValueKey(workspaceTiles.isNotEmpty),
      length: workspaceTiles.isEmpty ? 1 : 2, initialIndex: scope, child: Scaffold(
      drawer: menu,
      // #1598 — the screen answers to the name the entry used: one screen and
      // one route, "Account" for a member who administers nothing.
      // #4795 -- the kit's page bar: the desk's crumbs and window title read its name.
      appBar: pageBar(context,
        leading: menu == null ? null : const DrawerButton(key: ValueKey('settings-menu-button')),
        title: showsMemberAccountMenu(
                features: features, permissions: perms)
            ? (l10n.memberAccountTitle)
            : (l10n.settingsTitle),
        // #3068 — Help from the header, not only from the last row.
        actions: [
          IconButton(
            key: const ValueKey('settings-help-action'),
            icon: const Icon(Icons.help_outline),
            tooltip: l10n.helpTitle,
            onPressed: () => openGuide(ref, context),
          ),
        ],
      ),
      body: Column(children: [
        if (workspaceTiles.isNotEmpty) AppTabBar(barKey: const ValueKey('settings-scope'),
          onTap: (index) => setState(() => _scope = index), tabs: [
          AppTab(labels.uxSettingsPersonal, key: const ValueKey('settings-personal-tab')),
          AppTab(labels.uxSettingsSpace, key: const ValueKey('settings-workspace-tab')),
        ]),
        Expanded(child: IndexedStack(index: scope, children: [SettingsTaskPane(pane: 'personal',
        children: [
          if (!ref.watch(lookingAroundProvider)) ListTile(
            key: const ValueKey('settings-space-back-to-me'),
            leading: const Icon(Icons.switch_account_outlined),
            title: Text(l10n.spaceBackToMe),
            onTap: () => context.go(Routes.me),
          ),
          SettingsTaskSection(id: 'account', title: labels.settingsSectionAccount,
            summary: myProfile?.fullName, children: spaceAccountTiles(context, ref)),
          ..._membershipTiles(context, ref, l10n: l10n, myProfile: myProfile, myMember: myMember, features: features),
          ...advancedSettingsTiles(context, ref, l10n: l10n, devMode: devMode),
          SettingsLooseSection(id: 'about', title: l10n.settingsSectionHelpAbout,
            children: aboutSettingsTiles(context, ref, l10n: l10n, colorScheme: colorScheme)),
        ],
      ), if (workspaceTiles.isNotEmpty) SettingsTaskPane(pane: 'workspace', children: [
          if (ref.watch(currentWorkspaceProvider).value case final workspace?)
            Padding(padding: AppSpacing.mdAll, child: Text(workspace.name,
              style: Theme.of(context).textTheme.titleLarge)),
          ...workspaceTiles,
        ],
      )])),
      ]),
    ));
  }

  /// #763/#3215 — the help symbol beside a badge tile, in the rows' column.
  Widget _badgeHelp(AppLocalizations l10n, String anchor) => Padding(
        padding: const EdgeInsetsDirectional.only(end: HelpRow.tileEndInset),
        child: HelpColumn(topic: l10n.helpHintBadgesTopic, anchor: anchor),
      );

  /// #4844 -- the plan and the month's allowance, no amounts: the first row of My membership.
  Widget? _membershipPlanRow(Member? myMember) => switch ((myMember, widget.membershipPlan)) {
        (final me?, final plan?) when me.status == MemberStatus.active && !me.isKiosk => plan(me.id),
        _ => null,
      };

  /// #1307 — My membership: my standing in THIS workspace.
  List<Widget> _membershipTiles(
    BuildContext context,
    WidgetRef ref, {
    required AppLocalizations l10n,
    required Profile? myProfile,
    required Member? myMember,
    required Set<WorkspaceFeature> features,
  }) =>
      [
          SettingsTaskSection(id: 'membership', title: l10n.settingsSectionMembership, summary: _roleWord(l10n, myMember), children: [
          ?_membershipPlanRow(myMember),
          // #2085 — what my roles give me here, every member included.
          if (features.contains(WorkspaceFeature.roleAssignment) &&
              myMember != null &&
              myMember.status == MemberStatus.active &&
              !myMember.isKiosk)
            ListTile(
              key: const ValueKey('settings-what-you-can-do'),
              leading: const Icon(Icons.verified_user_outlined),
              title: Text(l10n.whatYouCanDoTitle),
              onTap: () => context.push(Routes.settingsWhatYouCanDo),
            ),
          // #662 — the member's own half of badge sign-in: the card and the PIN are two halves of one credential
          // of THIS membership, so they stay with the space (#1823). #763 — the help dot rides
          // beside the tiles under their own visibility rule.
          if (myMember case final me?
              when me.status == MemberStatus.active && !me.isKiosk) ...[
            Row(
              children: [
                const Expanded(child: MyBadgeTile()),
                _badgeHelp(l10n, HelpAnchor.profileBadge),
              ],
            ),
            Row(
              children: [
                const Expanded(child: BadgePinTile()),
                _badgeHelp(l10n, HelpAnchor.profileBadgePin),
              ],
            ),
          ],
          // Self-set status line on my profile (#231): shown next to me
          // in the member directory (#232). Sits with WhatsApp in the
          // ungrouped personal area on top.
          HelpRow(
            key: const ValueKey('settings-profile-status-title'),
            leading: const Icon(Icons.mood_outlined),
            title: l10n.profileStatusTitle,
            topic: l10n.helpTopicSettings,
            anchor: HelpAnchor.profileStatus,
            subtitle: Text(
              (myProfile?.hasStatus ?? false)
                  ? myProfile!.statusText
                  : (l10n.profileStatusNone),
            ),
            onTap: () => showAppDialog<void>(
              context: context,
              builder: (_) => const _StatusDialog(),
            ),
          ),
          // #586 — the member's default reservation period; only shown
          // when the workspace's booking configuration offers a choice.
          if (defaultPeriodChoicesFor(
            ref.watch(bookingGranularityProvider).value ??
                BookingGranularity.flexible,
          ).isNotEmpty)
            HelpRow(
              key: const ValueKey('settings-default-period'),
              leading: const Icon(Icons.schedule_outlined),
              title: l10n.defaultPeriodTitle,
              topic: l10n.helpTopicSettings,
              anchor: HelpAnchor.profileDefaultPeriod,
              subtitle: Text(switch (ref.watch(defaultPeriodProvider).value) {
                DefaultBookingPeriod.morning =>
                  lexiconText(context, key: 'planMorningChip', fallback: l10n.planMorningChip),
                DefaultBookingPeriod.afternoon =>
                  lexiconText(context, key: 'planAfternoonChip', fallback: l10n.planAfternoonChip),
                DefaultBookingPeriod.fullDay =>
                  lexiconText(context, key: 'reserveFullDayChip', fallback: l10n.reserveFullDayChip),
                null => l10n.defaultPeriodNone,
              }),
              onTap: () => showAppDialog<void>(
                context: context,
                builder: (dialogContext) => SimpleDialog(
                  title: Text(
                    l10n.defaultPeriodTitle,
                  ),
                  children: [
                    for (final (period, label) in [
                      (
                        null,
                        l10n.defaultPeriodNone,
                      ),
                      (
                        DefaultBookingPeriod.morning,
                        lexiconText(context, key: 'planMorningChip', fallback: l10n.planMorningChip),
                      ),
                      (
                        DefaultBookingPeriod.afternoon,
                        lexiconText(context, key: 'planAfternoonChip', fallback: l10n.planAfternoonChip),
                      ),
                      (
                        DefaultBookingPeriod.fullDay,
                        lexiconText(context, key: 'reserveFullDayChip', fallback: l10n.reserveFullDayChip),
                      ),
                    ])
                      SimpleDialogOption(
                        key: ValueKey(
                          'default-period-${period?.wire ?? 'none'}',
                        ),
                        onPressed: () {
                          unawaited(ref
                              .read(defaultPeriodProvider.notifier)
                              .select(period));
                          Navigator.of(dialogContext).pop();
                        },
                        child: Text(label),
                      ),
                  ],
                ),
              ),
            ),
          // #881/#902 — the conditions this member's documents print.
          // The workspace sets the default (Workspace → Legal identity);
          // an authorised admin changes a member's own through
          // validation; the member reads them here.
          if (myMember != null &&
              features.contains(WorkspaceFeature.memberPaymentTerms))
            HelpRow(
              key: const ValueKey('settings-payment-terms'),
              leading: const Icon(Icons.request_quote_outlined),
              title: l10n.paymentTermsTitle,
              topic: l10n.helpTopicSettings,
              anchor: HelpAnchor.profilePaymentTerms,
              subtitle: Text(myMember.paymentTerms == null
                  ? (l10n.paymentTermsInherited)
                  : (l10n.paymentTermsOverridden)),
              onTap: () => context.push(Routes.settingsPaymentTerms),
            ),
          // #500 — the document library: everyone sees it (their role
          // filters the content server-side).
          if (features.contains(WorkspaceFeature.documents))
            ListTile(
              key: const ValueKey('settings-documents'),
              leading: const Icon(Icons.folder_open_outlined),
              title: Text(l10n.featureDocuments),
              onTap: () => context.push(Routes.documents),
            ),
          // Kiosk escape hatch (0056, field report: "cannot be undone"):
          // a profile flagged as kiosk reverts ITSELF to a regular
          // member right here — the kiosk gate stops appearing on start.
          if (ref.watch(myMemberProvider).value case final me? when me.isKiosk)
            ListTile(
              key: const ValueKey('settings-kiosk-revert'),
              leading: const Icon(Icons.tablet_mac_outlined),
              title: Text(l10n.kioskRevertTitle),
              subtitle: Text(
                l10n.kioskRevertDesc,
              ),
              onTap: () => _revertKiosk(context, ref, me.workspaceId),
            ),
          ]),
      ];
}

/// #4795 -- the membership card's line at the desk: the reader's role here.
String? _roleWord(AppLocalizations l10n, Member? me) => switch (me) {
  null => null,
  Member(isOwner: true) => l10n.memberRoleOwner,
  Member(canAdminister: true) => l10n.memberRoleAdmin,
  _ => l10n.memberRoleMember,
};

/// Editor for the self-set status line on my profile (#231). The raw
/// input is trimmed + hard-capped by [normalizeStatusText] on save (the
/// field's maxLength already blocks typing past the cap); an emptied
/// field clears the status. Follows the settings dialog pattern
/// (_WhatsappDialog) with an explicit Save.
class _StatusDialog extends ConsumerStatefulWidget {
  const _StatusDialog();

  @override
  ConsumerState<_StatusDialog> createState() => _StatusDialogState();
}

class _StatusDialogState extends ConsumerState<_StatusDialog> {
  late final TextEditingController _controller;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: ref.read(myProfileProvider).value?.statusText ?? '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    setState(() => _saving = true);
    try {
      await ref
          .read(profileRepositoryProvider)
          .updateStatusText(normalizeStatusText(_controller.text));
      ref.invalidate(myProfileProvider);
      if (!mounted) return;
      Navigator.of(context).pop();
      AppSnack.success(context, l10n.profileStatusSaved);
    } on Object catch (e, st) {
      debugPrint('status save failed: $e\n$st');
      TraceLogger.instance.error(
        'profile',
        'status save failed',
        error: e,
        stackTrace: st,
      );
      if (!mounted) return;
      setState(() => _saving = false);
      AppSnack.error(
        context,
        l10n.profileStatusSaveFailed,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.profileStatusTitle),
      content: AppTextField(
        controller: _controller,
        autofocus: true,
        maxLength: StatusTextRules.maxLength,
        label: l10n.profileStatusFieldLabel,
        hint: l10n.profileStatusHint,
        helper: l10n.profileStatusHelper,
      ),
      actions: [
        TextButton(
          key: const ValueKey('settings-cancel'),
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('settings-save'),
          onPressed: _saving ? null : _save,
          child: Text(l10n.commonSave),
        ),
      ],
    );
  }
}
