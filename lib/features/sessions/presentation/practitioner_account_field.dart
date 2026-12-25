// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The account of a practitioner in their sheet: the member they are linked to, chosen from the active members who are no
// other practitioner, or the link taken back after a question. It is written at once, apart from the sheet's Save, by whoever
// manages both the services and the members; anybody else reads the name.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart' show FormGap;
import '../../../core/ui/open_modal.dart';
import '../../workspace/domain/member.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/presentation/widgets/ref_picker_sheet.dart';
import '../../workspace/providers/member_display_providers.dart' show memberNamesProvider;
import '../../workspace/providers/workspace_providers.dart' show myPermissionsProvider, workspaceMembersProvider;
import '../domain/session_resources.dart';
import '../providers/session_providers.dart';
import 'session_refused_text.dart';

/// The line **Account** of [practitioner], with **Change**; [onSaved] takes the account written and the new revision, so
/// that the sheet around it saves over that one.
class PractitionerAccountField extends ConsumerStatefulWidget {
  const PractitionerAccountField({super.key, required this.workspaceId, required this.practitioner, required this.onSaved});

  /// The line in the sheet of [held], below what stands before it; nothing for a practitioner who is not saved yet.
  static List<Widget> inSheet(String workspaceId, SessionPractitioner? held, {required ValueChanged<PractitionerAccount> onSaved}) =>
      held == null
          ? const []
          : [const FormGap(), PractitionerAccountField(workspaceId: workspaceId, practitioner: held, onSaved: onSaved)];

  final String workspaceId;

  /// The practitioner as the sheet read them.
  final SessionPractitioner practitioner;
  final ValueChanged<PractitionerAccount> onSaved;

  @override
  ConsumerState<PractitionerAccountField> createState() => _PractitionerAccountFieldState();
}

/// Holds the account as it was last read or written, while the sheet is open.
class _PractitionerAccountFieldState extends ConsumerState<PractitionerAccountField> {
  late PractitionerAccount _account =
      (memberId: widget.practitioner.memberId, revision: widget.practitioner.revision);
  bool _busy = false;

  /// Why the last choice was not made, in words, below the choice; null while there is nothing to say.
  String? _problem;

  /// Writes the account [memberId], null for none, and says what was refused.
  Future<void> _write(String? memberId) async {
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _problem = null;
    });
    final (:saved, :refused) = await ref.read(sessionResourceCommandsProvider).setPractitionerAccount(
          widget.workspaceId,
          widget.practitioner.id,
          memberId: memberId,
          expectedRevision: _account.revision,
        );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (saved != null) _account = saved;
      if (refused != null) {
        _problem = sessionResourceRefusalText(l10n, refused, nameTaken: l10n.sessionPractitionerNameTaken);
      }
    });
    ref.invalidate(sessionPractitionersProvider(widget.workspaceId));
    if (saved != null) widget.onSaved(saved);
  }

  /// Offers the active members who are no practitioner, by name, with a search.
  Future<void> _choose(List<Member> members, Map<String, String> names, List<SessionPractitioner> practitioners) async {
    final l10n = context.l10n;
    final taken = {for (final p in practitioners) ?p.memberId};
    final free = [
      for (final m in members)
        if (m.status == MemberStatus.active && !taken.contains(m.id) && (names[m.id] ?? '').isNotEmpty) m,
    ];
    if (free.isEmpty) return setState(() => _problem = l10n.sessionTeacherAccountNobody);
    final chosen = await showRefPicker(
      context,
      title: l10n.sessionTeacherAccountChoose,
      keyPrefix: 'practitioner-account',
      candidates: [for (final m in free) refCandidate(id: m.id, label: names[m.id]!, icon: Icons.person_outline)],
    );
    if (chosen != null && mounted) await _write(chosen);
  }

  /// Asks before the link is taken back, saying what the person named [name] loses and keeps.
  Future<void> _takeBack(String name) async {
    final agreed = await showAppDialog<bool>(
      context: context,
      builder: (_) => TakeAccountBackDialog(name: name),
    );
    if ((agreed ?? false) && mounted) await _write(null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final keep = ref.watch(keepsShownPeopleProvider);
    final rights = ref.watch(myPermissionsProvider);
    // while the app is filmed the names are invented: nobody is linked by one
    final changes = rights.contains(WorkspacePermission.manageServices) &&
        rights.contains(WorkspacePermission.manageMembers) &&
        !ref.watch(recordingPrivacyProvider);
    return AsyncReadBody<Map<String, String>>.part(
      value: ref.watch(memberNamesProvider).shownRead(keep: keep),
      onRetry: () => ref.invalidate(memberNamesProvider),
      retryKey: const ValueKey('practitioner-account-retry'),
      data: (names) {
        final held = _account.memberId;
        final name = held == null ? l10n.sessionTeacherAccountNone : names[held] ?? widget.practitioner.displayName;
        final members = ref.watch(workspaceMembersProvider).settled;
        final practitioners = ref.watch(sessionPractitionersProvider(widget.workspaceId)).settled;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.sessionTeacherAccount, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: AppSpacing.xs),
            Text(name, key: const ValueKey('practitioner-account-name')),
            Text(l10n.sessionTeacherAccountHint, style: Theme.of(context).textTheme.bodySmall),
            if (changes)
              Wrap(
                spacing: AppSpacing.sm,
                children: [
                  TextButton(
                    key: const ValueKey('practitioner-account-change'),
                    onPressed: _busy || members == null || practitioners == null
                        ? null
                        : () => _choose(members, names, practitioners),
                    child: Text(l10n.sessionTeacherAccountChange),
                  ),
                  if (held != null)
                    TextButton(
                      key: const ValueKey('practitioner-account-take-back'),
                      onPressed: _busy ? null : () => _takeBack(name),
                      child: Text(l10n.sessionTeacherAccountTakeBack),
                    ),
                ],
              ),
            if (_problem case final problem?)
              Text(
                problem,
                key: const ValueKey('practitioner-account-problem'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        );
      },
    );
  }
}

/// The question before the link of the person named [name] is taken back.
@visibleForTesting
class TakeAccountBackDialog extends StatelessWidget {
  const TakeAccountBackDialog({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.sessionTeacherAccountTakeBack),
      content: Text(l10n.sessionTeacherAccountTakeBackAsk(name)),
      actions: [
        TextButton(
          key: const ValueKey('practitioner-account-keep'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('practitioner-account-take-back-confirm'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.sessionTeacherAccountTakeBack),
        ),
      ],
    );
  }
}
