// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1307 — My account: who I am and how the app looks and speaks to me,
// on every workspace. Never carried by a template.
//
// #1823 — it moved out of the workspace's Settings into Me, the account
// layer, where it can be reached with no workspace at all. A space's
// Settings keep only what is the space's: the badge and PIN of that
// membership, and the per-space override of language, theme and formats,
// shown as the exception it is.
part of '../screens/settings_screen.dart';


/// Chooser for the profile photo (0038): pick a new one, or remove the
/// current one when set.
Future<void> _photoSheet(
  BuildContext context,
  WidgetRef ref,
  Profile profile,
) async {
  final l10n = context.l10n;
  final choice = await showAppSheet<_PhotoChoice>(
    context: context,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            key: const ValueKey('account-settings-tiles-profile-photo-choose'),
            leading: const Icon(Icons.add_a_photo_outlined),
            title: Text(l10n.profilePhotoChoose),
            onTap: () => Navigator.of(sheetContext).pop(_PhotoChoice.choose),
          ),
          if (profile.hasAvatar)
            ListTile(
              key: const ValueKey('account-settings-tiles-profile-photo-remove'),
              leading: const Icon(Icons.delete_outline),
              title: Text(l10n.profilePhotoRemove),
              onTap: () => Navigator.of(sheetContext).pop(_PhotoChoice.remove),
            ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  if (choice == _PhotoChoice.choose) {
    await _pickPhoto(context, ref, profile.id);
  } else {
    await _removePhoto(context, ref, profile.id);
  }
}

/// The profile photo's row (0038): tap to choose or remove, or drop an image
/// onto it (#3818).
Widget _photoTile(BuildContext context, WidgetRef ref, Profile profile) {
  final l10n = context.l10n;
  return FileDropZone(
    typeGroup: _photoTypes(l10n),
    onFile: (file) => _uploadPhoto(context, file, ref, profile.id),
    child: ListTile(
      key: const ValueKey('settings-photo'),
      leading: MemberAvatar(
        userId: profile.id,
        name: profile.displayName,
        hasAvatar: profile.hasAvatar,
      ),
      title: Text(l10n.profilePhotoTitle),
      subtitle: Text(
        profile.hasAvatar ? l10n.profilePhotoSet : l10n.profilePhotoNone,
      ),
      onTap: () => _photoSheet(context, ref, profile),
    ),
  );
}

/// What the profile photo takes: the same group for the picker and the drop.
XTypeGroup _photoTypes(AppLocalizations l10n) => XTypeGroup(
  label: l10n.editorToolImage,
  extensions: const ['jpg', 'jpeg', 'png', 'webp'],
  mimeTypes: const ['image/jpeg', 'image/png', 'image/webp'],
);

Future<void> _pickPhoto(
  BuildContext context,
  WidgetRef ref,
  String userId,
) async {
  final XFile? file;
  try {
    file = await ref.read(filePickerProvider)(_photoTypes(context.l10n));
  } on Object catch (e, st) {
    TraceLogger.instance.warn('profile', 'photo picker failed', stackTrace: st);
    return;
  }
  if (file == null || !context.mounted) return; // cancelled
  await _uploadPhoto(context, file, ref, userId);
}

/// #3818 — what a picked or a dropped photo comes to: stored, or refused
/// in words.
Future<void> _uploadPhoto(
  BuildContext context,
  XFile file,
  WidgetRef ref,
  String userId,
) async {
  final l10n = context.l10n;
  try {
    final bytes = await file.readAsBytes();
    await ref.read(myProfileEditsProvider).setPhoto(bytes, contentType: file.mimeType);
    _invalidateAvatar(ref, userId);
    if (!context.mounted) return;
    AppSnack.success(context, l10n.profilePhotoSaved);
  } on ProfilePhotoRefused catch (caught, caughtStack) {
    TraceLogger.instance.log(TraceLevel.info, 'profile', 'account_settings_tiles: ProfilePhotoRefused handled', error: caught, stackTrace: caughtStack);
    if (!context.mounted) return;
    AppSnack.error(
      context,
      l10n.profilePhotoRefused(profilePhotoMaxMegabytes),
    );
  } on Object catch (e, st) {
    debugPrint('profile photo upload failed: $e\n$st');
    TraceLogger.instance.error(
      'profile',
      'profile photo upload failed',
      error: e,
      stackTrace: st,
    );
    if (!context.mounted) return;
    AppSnack.error(
      context,
      l10n.profilePhotoSaveFailed,
    );
  }
}

Future<void> _removePhoto(
  BuildContext context,
  WidgetRef ref,
  String userId,
) async {
  final l10n = context.l10n;
  try {
    await ref.read(myProfileEditsProvider).removePhoto();
    _invalidateAvatar(ref, userId);
    if (!context.mounted) return;
    AppSnack.success(context, l10n.profilePhotoRemoved);
  } on Object catch (e, st) {
    debugPrint('profile photo removal failed: $e\n$st');
    TraceLogger.instance.error(
      'profile',
      'profile photo removal failed',
      error: e,
      stackTrace: st,
    );
    if (!context.mounted) return;
    AppSnack.error(
      context,
      l10n.profilePhotoSaveFailed,
    );
  }
}

/// Refresh every surface that shows the avatar: my profile, the
/// directory's profile map, and the cached bytes for this user.
void _invalidateAvatar(WidgetRef ref, String userId) {
  ref
    ..invalidate(myProfileProvider)
    ..invalidate(memberProfilesProvider)
    ..invalidate(memberAvatarProvider(userId));
}

/// The language row; [defaultsOnly] writes the account's defaults.
Widget _languageTile(BuildContext context, WidgetRef ref,
    {required bool defaultsOnly}) {
  final l10n = context.l10n;
  final localeOverride = ref.watch(personalLocaleProvider);
  return HelpRow(
    key: const ValueKey('account-settings-tiles-language-title'),
    leading: const Icon(Icons.language),
    title: l10n.languageTitle,
 topic: l10n.helpTopicSettings,
 anchor: HelpAnchor.profileLanguage,
    subtitle: Text(
      localeOverride == null
          ? (l10n.languageSystemDefault)
          : _endonyms[localeOverride.languageCode] ??
                localeOverride.languageCode,
    ),
    onTap: () => showAppDialog<void>(
      context: context,
      builder: (_) => _LanguageDialog(defaultsOnly: defaultsOnly),
    ),
  );
}

/// The theme row; [defaultsOnly] writes the account's defaults.
Widget _themeTile(BuildContext context, WidgetRef ref,
    {required bool defaultsOnly}) {
  final l10n = context.l10n;
  return HelpRow(
    key: const ValueKey('account-settings-tiles-theme-title'),
    leading: const Icon(Icons.brightness_6_outlined),
    title: l10n.themeTitle,
 topic: l10n.helpTopicSettings,
 anchor: HelpAnchor.profileTheme,
    subtitle: Text(switch (ref.watch(personalThemeProvider)) {
      ThemeMode.light => l10n.themeLight,
      ThemeMode.dark => l10n.themeDark,
      _ => l10n.themeSystem,
    }),
    onTap: () => showAppDialog<void>(
      context: context,
      builder: (_) => _ThemeDialog(defaultsOnly: defaultsOnly),
    ),
  );
}

/// Me › Me: the account's own rows. Rows that need a space (personal
/// information with its space's questions, formats) appear once there is
/// one; a space's feature that is off keeps its row off, as in Settings.
/// #1846 — the groups of Me: who others see (profile), what is private to
/// the account, and the installations it is connected to. (My workspaces
/// is its own door.)
enum AccountTileGroup { profile, account, installations }

List<Widget> accountSettingsTiles(
  BuildContext context,
  WidgetRef ref, {
  AccountTileGroup? only,
}) {
  final l10n = context.l10n;
  bool show(AccountTileGroup g) => only == null || only == g;
  final profile = show(AccountTileGroup.profile);
  final account = show(AccountTileGroup.account);
  final installations = show(AccountTileGroup.installations);
  final myProfile = ref.watch(myProfileProvider).value;
  final features = ref.watch(enabledFeaturesSyncProvider);
  final inSpace = ref.watch(currentWorkspaceProvider).value != null;
  return [
    // Profile photo (0038): shown on my directory row and detail sheet.
    if (profile && myProfile != null)
      _photoTile(context, ref, myProfile),
    // In-app language (#147), theme (#160) defaults; private values (#2552).
    if (account) _languageTile(context, ref, defaultsOnly: true),
    if (account) ...[_themeTile(context, ref, defaultsOnly: true), const PrivateValuesTile()],
    // #2504 — an assistant built into this browser may use the page's
    // tools only when the person turns this on, here, on this device.
    if (account && kIsWeb && features.contains(WorkspaceFeature.webMcp))
      const WebMcpDeviceSwitchTile(),
    // #3697 — the person's own Region & formats, whatever a business's
    // features say; a business's own screen stays behind its feature below.
    if (account) const RegionalFormatsSection(route: '/me/formats'),
    // #886 — the structured identity: name, postal block, contacts. The
    // legacy free-text address dialog stays while the flag is off.
    if (account && inSpace && features.contains(WorkspaceFeature.personalInfo))
      HelpRow(
        key: const ValueKey('settings-personal-info'),
        leading: const Icon(Icons.contact_mail_outlined),
        title: l10n.personalInfoTitle,
 topic: l10n.helpTopicSettings,
 anchor: HelpAnchor.profilePersonalInfo,
        subtitle: Text(
          _identitySummary(myProfile) ??
              (l10n.personalInfoNone),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () => context.push(Routes.settingsPersonalInfo),
      )
    else if (account)
      // Postal address (0060): printed on the member's invoices.
      HelpRow(
        key: const ValueKey('settings-address'),
        leading: const Icon(Icons.home_outlined),
        title: l10n.addressTitle,
 topic: l10n.helpTopicSettings,
 anchor: HelpAnchor.profileAddress,
        subtitle: Text(
          (myProfile?.address.isNotEmpty ?? false)
              ? myProfile!.address
              : (l10n.addressNone),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () => showAppDialog<void>(
          context: context,
          builder: (_) => const _AddressDialog(),
        ),
      ),
    // Opt-in WhatsApp number on my profile (#223), shared with members of
    // my workspaces. Rides the whatsappIntegration feature.
    if (profile && features.contains(WorkspaceFeature.whatsappIntegration))
      HelpRow(
        key: ValueKey('account-settings-tiles-whatsapp-title-${only?.name}'),
        leading: const Icon(Icons.chat_outlined),
        title: l10n.whatsappTitle,
 topic: l10n.helpTopicSettings,
 anchor: HelpAnchor.profileWhatsapp,
        subtitle: Text(
          (myProfile?.sharesWhatsapp ?? false)
              ? phoneDisplay(myProfile!.whatsappEntry)
              : (l10n.whatsappNotShared),
        ),
        onTap: () => showAppDialog<void>(
          context: context,
          builder: (_) => const WhatsappDialog(),
        ),
      ),
    // Linked accounts (0051): Google/Microsoft/Apple/Facebook sign-in.
    if (account) ListTile(
      key: const ValueKey('settings-linked-accounts'),
      leading: const Icon(Icons.link),
      title: Text(l10n.linkedAccountsTitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push(Routes.linkedAccounts),
    ),
    if (installations) const McpSettingsTiles(),
    // #1829 — who answers for this installation, for everyone.
    if (installations) const InstanceOwnerTile(),
    // #969 — how the app navigates: the classic bar or the menu. Never on
    // the web, which has the menu and only the menu.
    if (account) ?_navigationTile(context, ref),
    // #606 — bring every dismissed contextual hint back. Rides the same
    // flag as the hints themselves: no hints, no row.
    if (account && features.contains(WorkspaceFeature.formHelpHints))
      HelpRow(
        key: const ValueKey('settings-restore-hints'),
        leading: const Icon(Icons.lightbulb_outline),
        title: l10n.helpHintRestoreTitle,
 topic: l10n.helpTopicSettings,
 anchor: HelpAnchor.profileRestoreHints,
        onTap: () async {
          await ref.read(dismissedHelpHintsProvider.notifier).restoreAll();
          if (!context.mounted) return;
          AppSnack.success(
            context,
            l10n.helpHintRestored,
          );
        },
      ),
  ];
}

/// #969/#2414 — the Navigation row: the stored choice, or the default and
/// what it resolves to on this device. In Me and in a space's Settings;
/// never on the web.
Widget? _navigationTile(BuildContext context, WidgetRef ref) {
  if (ref.watch(platformIsWebProvider) ||
      !ref
          .watch(enabledFeaturesSyncProvider)
          .contains(WorkspaceFeature.navigationStyle)) {
    return null;
  }
  final l10n = context.l10n;
  final classic =
      l10n.navigationClassic;
  final menu = l10n.navigationMenu;
  final byDefault = switch (ref.watch(navigationDefaultProvider)) {
    NavigationStyle.classic => classic,
    NavigationStyle.menu => menu,
  };
  return HelpRow(
    key: const ValueKey('settings-navigation'),
    leading: const Icon(Icons.menu_open_outlined),
    title: l10n.navigationTitle,
 topic: l10n.helpTopicSettings,
 anchor: HelpAnchor.profileNavigation,
    subtitle: Text(switch (ref.watch(navigationStyleControllerProvider).value) {
      NavigationStyle.classic => classic,
      NavigationStyle.menu => menu,
      _ => '${l10n.navigationDefault} · $byDefault',
    }),
    onTap: () => showAppDialog<void>(
      context: context,
      builder: (_) => const _NavigationDialog(),
    ),
  );
}

/// #1823 — what a space's Settings keep of My account: the way to Me,
/// the per-space override named as the exception it is, and — while the
/// scope switch is on — the rows that edit it.
List<Widget> spaceAccountTiles(BuildContext context, WidgetRef ref) {
  final l10n = context.l10n;
  final features = ref.watch(enabledFeaturesSyncProvider);
  final scoped = ref.watch(workspacePreferenceEditingProvider);
  final overrides =
      ref.watch(personalSettingsProvider).value?.overrides ?? const {};
  final named = <String>[
    if (overrides[PersonalPreference.uiLocale] case final code?)
      l10n.labelWithValue(l10n.languageTitle, _endonyms[code] ?? code),
    if (overrides[PersonalPreference.theme] case final mode?)
      l10n.labelWithValue(
        l10n.themeTitle,
        switch (ThemeMode.values.asNameMap()[mode]) {
          ThemeMode.light => l10n.themeLight,
          ThemeMode.dark => l10n.themeDark,
          _ => l10n.themeSystem,
        },
      ),
    if (overrides.keys.any(const {
      PersonalPreference.formatLocale,
      PersonalPreference.clock,
      PersonalPreference.timeZoneMode,
    }.contains))
      l10n.regionalFormatsTitle,
  ];
  final exception = named.join(' · ');
  return [
    ListTile(
      key: const ValueKey('settings-open-me'),
      leading: const Icon(Icons.person_outline),
      title: Text(l10n.meAccountInMe),
      subtitle: Text(l10n.meAccountInMeBody),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.go('$kMeHome?tab=me'),
    ),
    if (named.isNotEmpty)
      ListTile(
        key: const ValueKey('settings-space-exception'),
        leading: const Icon(Icons.rule_outlined),
        title: Text(l10n.meSpaceException),
        subtitle: Text(exception),
      ),
    // #2414 — the navigation is changed where the person stands, in the
    // space too, not only in Me.
    ?_navigationTile(context, ref),
    // #4620 — what opens the menu on this device, while the business lets the order be chosen.
    ?mainActivityFirstTile(context, ref),
    const PreferenceScopeControls(),
    if (scoped) ...[
      _languageTile(context, ref, defaultsOnly: false),
      _themeTile(context, ref, defaultsOnly: false),
      if (features.contains(WorkspaceFeature.regionalFormats))
        const RegionalFormatsSection(),
    ],
  ];
}

/// #4418 -- what the profile photo's sheet answers.
enum _PhotoChoice { choose, remove }
