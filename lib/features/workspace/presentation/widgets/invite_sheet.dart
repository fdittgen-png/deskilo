// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/backend/backend_settings.dart';
import '../../../../core/l10n/app_language.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/links/link_launcher.dart';
import '../../../../core/links/web_app_address.dart';
import '../../../../core/phone/phone_entry.dart';
import '../../../../core/share/text_sharer.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../../core/ui/phone_field.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../profile/domain/personal_info.dart';
import '../../application/assign_role.dart';
import '../../domain/invite_uri.dart';
import '../../domain/workspace.dart';
import '../../domain/workspace_feature.dart';
import '../../providers/workspace_providers.dart';
import 'invitation_text.dart';
import 'invite_made.dart';
import 'invite_roles_picker.dart';

/// Opens the invite sheet for the current invite tab (member or admin).
/// Every person gets their own personal, single-use invitation code (#319)
/// — the workspace ID is never what an invitation carries. What was made
/// stays in the window until the person closes it. [asTask]
/// (#3618): the same form as a short task, a dialog at the desk.
Future<void> showInviteSheet(
  BuildContext context, {
  required Workspace workspace,
  required InviteRole role,
  String? memberId,
  PersonalInfo? identity,
  bool asTask = false,
}) => asTask
    ? showTask<void>(
        context,
        size: TaskSize.short,
        builder: (_) => _InviteSheet(workspace: workspace, role: role),
      )
    : showTask<void>(
      context,
      size: TaskSize.standard,
      builder: (_) => _InviteSheet(
        workspace: workspace,
        role: role,
        memberId: memberId,
        identity: identity,
      ),
    );

class _InviteSheet extends ConsumerStatefulWidget {
  const _InviteSheet({
    required this.workspace,
    required this.role,
    this.memberId,
    this.identity,
  });

  final Workspace workspace;
  final InviteRole role;

  /// #887 — the managed member this invitation hands over; the code it
  /// mints claims that profile instead of creating a new member.
  final String? memberId;

  /// The managed identity, pre-filling the name and phone fields.
  final PersonalInfo? identity;

  @override
  ConsumerState<_InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends ConsumerState<_InviteSheet> {
  final _firstName = TextEditingController();
  final _lastName = TextEditingController();
  final _phone = TextEditingController();

  /// #3650 — the country a national number is read in.
  final _phoneCountry = TextEditingController();
  String? _phoneError;

  /// #1119 — whether this person should also reach production.
  ///
  /// The choice is two-way and not three: 0185's invariant is
  /// `prod ⊆ dev`, because the dev twin is where an admin rehearses and
  /// somebody who exists only in prod cannot be rehearsed against. The
  /// real question is "does this person touch production", and that has
  /// two answers.
  bool _alsoProd = false;

  /// #2085 — the workspace's own roles the person holds on arrival.
  Set<String> _roleKeys = const {};

  /// The invitation this window made; every way to send it sends this one.
  MadeInvitation? _made;

  /// Whether a code is being made: a second press makes no second code.
  bool _making = false;

  /// Whether the device could not share the message the last time.
  bool _notShared = false;

  /// #486 — the WORKSPACE's configured language is the default; the
  /// sender still overrides per send. Null = not yet touched → resolved
  /// at build (workspace language, else the app's).
  String? _language;

  /// #486 — the workspace's configured language when set (and known),
  /// else the sender's app language.
  String _defaultLanguage(BuildContext context) {
    final configured = widget.workspace.defaultLocale;
    if (inviteLanguages.containsKey(configured)) return configured;
    return readerLocaleOf(context)?.languageCode ?? 'en';
  }

  @override
  void initState() {
    super.initState();
    final identity = widget.identity;
    if (identity != null) {
      _firstName.text = identity.firstName;
      _lastName.text = identity.lastName;
      _phone.text = identity.phone;
      _phoneCountry.text = identity.countryCode;
    }
  }

  @override
  void dispose() {
    _firstName.dispose();
    _lastName.dispose();
    _phone.dispose();
    _phoneCountry.dispose();
    super.dispose();
  }

  /// The invitation of this window, made at the first press and shown from
  /// then on. Null when none could be made (already traced + said).
  Future<MadeInvitation?> _invitation() async {
    if (_made case final made?) return made;
    if (_making) return null;
    _making = true;
    final made = await _mint();
    _making = false;
    if (!mounted) return null;
    setState(() => _made = made);
    // The code is made: closing the window loses nothing that was typed.
    if (made != null) TaskSession.maybeOf(context)?.completed();
    return made;
  }

  /// Mints a fresh personal, single-use invitation (#319) and composes
  /// the message around its code: one person's, for one join, in the role
  /// of this sheet. Null when minting failed (already traced + snackbarred).
  Future<MadeInvitation?> _mint() async {
    final l10n = context.l10n;
    final language = _language ?? _defaultLanguage(context);
    // As they stand at the tap: the fields stay open while the language is fetched and the code is made.
    final (firstName, lastName, alsoProd) = (_firstName.text.trim(), _lastName.text.trim(), _alsoProd);
    final roleKeys = _offersRoles ? _roleKeys : const <String>{};
    final phone = _phone.text.trim();
    String? code;
    BackendEndpoint? target;
    if (!await runGuarded(
      context,
      domain: 'workspace',
      message: 'create invitation failed',
      errorText: l10n.inviteCreateFailed,
      action: () async {
        // Before the code is made: one without its message would be lost.
        await loadAppLocalizations(Locale(language));
        if (!mounted) return;
        // Also before: without the server of the business the code leads nowhere.
        target = await serverToInviteTo(ref, widget.workspace.id);
        if (!mounted) return;
        code = await ref.read(workspaceRepositoryProvider).createInvitation(
              widget.workspace.id,
              isAdmin: widget.role == InviteRole.admin,
              firstName: firstName,
              lastName: lastName,
              memberId: widget.memberId,
              alsoProd: alsoProd,
            );
        await setInvitationRoles(ref,
            workspaceId: widget.workspace.id,
            code: code!,
            roleKeys: roleKeys);
      },
    )) {
      return null;
    }
    if (!mounted || code == null) return null;
    final link = InviteUriCodec.webLink(
      webApp: ref.read(webAppAddressProvider),
      code: code!,
      role: widget.role,
      target: target,
    );
    String message({required bool monospace}) => buildInvitationMessage(
      workspace: widget.workspace,
      code: code!,
      languageCode: language,
      invitee: Invitee(role: widget.role, firstName: firstName, lastName: lastName, phone: phone),
      monospaceCode: monospace,
      link: link,
    );
    return MadeInvitation(
      code: code!,
      message: message(monospace: false),
      whatsappMessage: message(monospace: true),
    );
  }

  /// Empties the form for the next person, who gets a code of their own and
  /// nothing that was chosen for the one before: no role, no production.
  void _another() {
    setState(() {
      _made = null;
      _notShared = false;
      _alsoProd = false;
      _roleKeys = const {};
      _phoneError = null;
      _language = null;
      for (final field in [_firstName, _lastName, _phone, _phoneCountry]) {
        field.clear();
      }
    });
    TaskSession.maybeOf(context)?.completed();
  }

  /// #2085 — a new member's invitation can carry roles; an Administrator
  /// invitation is the Administrator, and a handover carries the profile.
  bool get _offersRoles {
    final features = ref.read(enabledFeaturesSyncProvider);
    return widget.role != InviteRole.admin &&
        widget.memberId == null &&
        features.contains(WorkspaceFeature.roleAssignment) &&
        features.contains(WorkspaceFeature.customRoles);
  }

  /// #3650 — the typed number, read in its country; a message goes to it
  /// only once validated, and without a number to a contact the person
  /// picks in the app. Null after saying in words why it cannot be sent
  /// to (and before a code is minted).
  PhoneEntry? _recipient() {
    final entry = phoneEntryOf(_phone, _phoneCountry);
    final problem = entry.extension.isNotEmpty && entry.isValidated
        ? context.l10n.phoneExtensionNoMessage
        : phoneProblemText(context.l10n, entry);
    _sayAboutPhone(problem);
    return problem == null ? entry : null;
  }

  /// Shows [problem] at the phone number; null takes away what stood there.
  void _sayAboutPhone(String? problem) => setState(() => _phoneError = problem);

  /// Keeps what was chosen in the form; what is null stays as it is.
  void _choose({bool? alsoProd, Set<String>? roleKeys, String? language}) => setState(() {
    _alsoProd = alsoProd ?? _alsoProd;
    _roleKeys = roleKeys ?? _roleKeys;
    _language = language ?? _language;
  });

  /// Opens another app with the message of the invitation; the window stays.
  Future<void> _send(
    Uri Function(String message) uriOf, {
    required bool monospace,
  }) async {
    final l10n = context.l10n;
    final made = await _invitation();
    if (made == null || !mounted) return;
    final message = monospace ? made.whatsappMessage : made.message;
    final opened = await ref.read(linkLauncherProvider)(uriOf(message));
    if (!mounted) return;
    if (!opened) {
      // No handler (e.g. WhatsApp not installed) — the message is not
      // lost: it lands on the clipboard for any app.
      await Clipboard.setData(ClipboardData(text: message));
      if (!mounted) return;
      AppSnack.info(
        context,
        l10n.inviteSendFailed,
      );
    }
  }

  Future<void> _whatsapp() async {
    final to = _recipient();
    if (to == null) return;
    await _send(
      // WhatsApp renders ```…``` as monospace, so the personal code
      // reads as a code (#318).
      (message) => to.isEmpty
          ? whatsappShare(message)
          : whatsappLink(to, text: message)!,
      monospace: true,
    );
  }

  Future<void> _sms() async {
    final to = _recipient();
    if (to == null) return;
    await _send(
      (message) => to.isEmpty ? smsShare(message) : smsLink(to, body: message)!,
      monospace: false,
    );
  }

  /// Shares the message, and keeps whether the device could.
  Future<void> _share() async {
    final made = await _invitation();
    if (made == null || !mounted) return;
    final outcome = await ref.read(textSharingProvider)(made.message);
    if (mounted) setState(() => _notShared = outcome == TextShareOutcome.notPossible);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // Held while the sheet is open, so the buttons find the server of the business already read.
    ref.watch(businessServerProvider(widget.workspace.id));
    final made = _made;
    return SheetShell(
      title: l10n.inviteSectionTitle,
      children: [
        const SizedBox(height: AppSpacing.md),
        if (made == null) ..._form(context) else InviteMadePart(made: made, notShared: _notShared),
        const SizedBox(height: AppSpacing.md),
        _ways(l10n),
        const SizedBox(height: AppSpacing.sm),
        if (made == null)
          TextButton(
            key: const ValueKey('invite-make'),
            onPressed: _invitation,
            child: Text(l10n.inviteMakeOnly),
          )
        // a member's own record is handed over to one person only
        else if (widget.memberId == null)
          TextButton(
            key: const ValueKey('invite-another'),
            onPressed: _another,
            child: Text(l10n.inviteAnother),
          ),
      ],
    );
  }

  /// Who is invited, and in which language: what an invitation is made of.
  List<Widget> _form(BuildContext context) {
    final l10n = context.l10n;
    final selected =
        _language ?? _defaultLanguage(context);
    // Only a DEV workspace that HAS a twin can offer the choice: joining
    // a prod workspace already reaches production, and the 0185 mirror
    // adds the dev side by itself. Asking a question with one possible
    // answer is worse than not asking it.
    final canChooseEnvironments = ref
            .watch(enabledFeaturesSyncProvider)
            .contains(WorkspaceFeature.memberEnvironments) &&
        widget.workspace.pairId.isNotEmpty &&
        widget.workspace.env.isDevelopment;
    return [
        Row(children: [
          Expanded(
            child: AppTextField(
              key: const ValueKey('invite-first-name'),
              controller: _firstName,
              textCapitalization: TextCapitalization.words,
              autofillHints: const [AutofillHints.givenName],
              label: l10n.inviteFirstNameLabel,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: AppTextField(
              key: const ValueKey('invite-last-name'),
              controller: _lastName,
              textCapitalization: TextCapitalization.words,
              autofillHints: const [AutofillHints.familyName],
              label: l10n.inviteLastNameLabel,
            ),
          ),
        ]),
        const SizedBox(height: AppSpacing.sm),
        PhoneField(
          number: _phone,
          country: _phoneCountry,
          label: l10n.invitePhoneLabel,
          fieldKey: 'invite-phone',
          error: _phoneError,
          onChanged: () {
            if (_phoneError != null) _sayAboutPhone(null);
          },
        ),
        if (canChooseEnvironments) ...[
          const SizedBox(height: AppSpacing.md),
          AppSwitchRow(
            key: const ValueKey('invite-also-prod'),
            value: _alsoProd,
            onChanged: (value) => _choose(alsoProd: value),
            title: l10n.inviteAlsoProdTitle,
            subtitle: l10n.inviteAlsoProdSubtitle,
          ),
        ],
        if (_offersRoles)
          InviteRolesPicker(
            key: const ValueKey('invite-roles-picker'),
            selected: _roleKeys,
            onChanged: (keys) => _choose(roleKeys: keys),
          ),
        const SizedBox(height: AppSpacing.md),
        Text(
          l10n.inviteLanguageLabel,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.xs),
        AppChoiceChips<String>(
          key: const ValueKey('invite-language'),
          choices: [
            for (final entry in inviteLanguages.entries)
              AppChoice(
                value: entry.key,
                key: ValueKey('invite-lang-${entry.key}'),
                label: entry.value,
              ),
          ],
          selected: selected,
          onSelected: (language) => _choose(language: language),
        ),
    ];
  }

  /// The ways an invitation goes out: WhatsApp, a text message, the device's share window.
  Widget _ways(AppLocalizations l10n) => Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              key: const ValueKey('invite-whatsapp'),
              onPressed: _whatsapp,
              icon: const Icon(Icons.chat_outlined),
              label: Text(l10n.whatsappTitle),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: OutlinedButton.icon(
              key: const ValueKey('invite-sms'),
              onPressed: _sms,
              icon: const Icon(Icons.sms_outlined),
              label: Text(l10n.inviteViaSms),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: FilledButton.icon(
              key: const ValueKey('invite-share'),
              onPressed: _share,
              icon: const Icon(Icons.share_outlined),
              label: Text(l10n.libraryShare),
            ),
          ),
        ]);
}
