// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One person in the owner's list of a business that moved, and the two steps of the owner: a new code for somebody who has not come, and
// the end of the membership of a wrong person.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../workspace/domain/business_move_people.dart';
import '../../providers/business_move_providers.dart';
import '../../providers/business_people_providers.dart';
import 'moved_code.dart';
import 'second_factor_sheet.dart';

/// [person] with [how] they came, and what the owner can do.
class BusinessMovePerson extends ConsumerWidget {
  const BusinessMovePerson({required this.workspaceId, required this.person, required this.how, super.key});

  final String workspaceId;
  final MovedPerson person;
  final String how;

  /// Offers a new code, and reads the list again once the dialog is closed, however that was: a code may have been made.
  Future<void> _newCode(BuildContext context, WidgetRef ref, String name) async {
    final again = ref.read(readMovePeopleAgainProvider);
    await showAppDialog<void>(context: context, builder: (_) => MoveNewCodeDialog(workspaceId, person, name));
    again(workspaceId);
  }

  /// Offers to end the membership, and reads the list again afterwards.
  Future<void> _end(BuildContext context, WidgetRef ref, String name) async {
    final again = ref.read(readMovePeopleAgainProvider);
    await showAppDialog<void>(context: context, builder: (_) => MoveEndDialog(workspaceId, person, name));
    again(workspaceId);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final id = person.memberId;
    final name = person.name.isEmpty ? l10n.movePeopleNameless : person.name;
    return Padding(
      key: ValueKey('move-person-$id'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: Theme.of(context).textTheme.bodyLarge),
          Text(how),
          if (person.codeUntil case final until?)
            Text(l10n.movePeopleCodeUntil(appFormatOf(context).date(until)), key: ValueKey('move-person-code-$id')),
          if (person.somebodyElse)
            InlineBanner(key: ValueKey('move-person-other-$id'), icon: Icons.warning_amber_outlined, text: l10n.movePeopleOther),
          if (person.arrival == MoveArrival.waiting)
            TextButton(
              key: ValueKey('move-person-new-code-$id'),
              onPressed: () => _newCode(context, ref, name),
              child: Text(l10n.movePeopleNewCode),
            ),
          if (person.endUntil != null)
            TextButton(
              key: ValueKey('move-person-end-$id'),
              onPressed: () => _end(context, ref, name),
              child: Text(l10n.movePeopleEnd),
            ),
        ],
      ),
    );
  }
}

/// Says what a new code gives, makes it when the owner agrees, and shows it once.
class MoveNewCodeDialog extends ConsumerStatefulWidget {
  const MoveNewCodeDialog(this.workspaceId, this.person, this.name, {super.key});

  final String workspaceId;
  final MovedPerson person;
  final String name;

  @override
  ConsumerState<MoveNewCodeDialog> createState() => _MoveNewCodeDialogState();
}

class _MoveNewCodeDialogState extends ConsumerState<MoveNewCodeDialog> {
  OwnerCode? _made;
  String? _problem;
  bool _busy = false;

  /// Asks the server for the code, with the second factor. It stands in this dialog and nowhere else.
  Future<void> _make() async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    OwnerCode? made;
    final problem = ref.read(moveAsksSecondFactorProvider) && !await SecondFactorSheet.ask(context, ref)
        ? l10n.refusalMoveSecondFactor
        : await guardSave(
      domain: 'instance',
      message: 'code of the owner not made',
      action: () async => made = await ref.read(makeOwnerCodeProvider)(widget.workspaceId, widget.person.memberId),
      problem: (error) => knownRefusalText(l10n, error) ?? l10n.movePeopleNewCodeFailed,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _made = made;
      _problem = problem;
    });
  }

  /// Puts the code on the clipboard and says so, without saying the code.
  Future<void> _copy(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) AppSnack.success(context, context.l10n.kitCopied);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final made = _made;
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.movePeopleNewCodeTitle(widget.name)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.md,
        children: [
          if (made == null) ...[
            Text(l10n.movePeopleNewCodeMeans),
            if (widget.person.rights)
              InlineBanner(key: const ValueKey('move-code-rights'), icon: Icons.warning_amber_outlined, text: l10n.movePeopleNewCodeRights),
            if (_problem case final problem?)
              InlineBanner(key: const ValueKey('move-code-problem'), icon: Icons.error_outline, text: problem),
          ] else ...[
            SelectableText(codeInGroups(made.code), key: const ValueKey('move-code'), style: Theme.of(context).textTheme.headlineSmall),
            Text(l10n.movePeopleNewCodeShown(appFormatOf(context).date(made.until), l10n.memberBeforeTitle)),
          ],
        ],
      ),
      actions: made == null
          ? [
              TextButton(key: const ValueKey('move-code-cancel'), onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
              FilledButton(key: const ValueKey('move-code-make'), onPressed: _busy ? null : _make, child: Text(l10n.movePeopleNewCodeMake)),
            ]
          : [
              TextButton(key: const ValueKey('move-code-copy'), onPressed: () => _copy(made.code), child: Text(l10n.businessMovedCodeCopy)),
              FilledButton(key: const ValueKey('move-code-done'), onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonClose)),
            ],
    );
  }
}

/// Says what ending the membership does, asks for the reason, and ends it.
class MoveEndDialog extends ConsumerStatefulWidget {
  const MoveEndDialog(this.workspaceId, this.person, this.name, {super.key});

  final String workspaceId;
  final MovedPerson person;
  final String name;

  @override
  ConsumerState<MoveEndDialog> createState() => _MoveEndDialogState();
}

class _MoveEndDialogState extends ConsumerState<MoveEndDialog> {
  final _reason = TextEditingController();
  String? _problem;
  bool _busy = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  /// Ends the membership with the second factor and closes; a refusal stays here in words, with the reason as it was typed.
  Future<void> _end() async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    final problem = ref.read(moveAsksSecondFactorProvider) && !await SecondFactorSheet.ask(context, ref)
        ? l10n.refusalMoveSecondFactor
        : await guardSave(
      domain: 'instance',
      message: 'membership of a wrong person not ended',
      action: () => ref.read(endMovedMembershipProvider)(widget.workspaceId, widget.person.memberId, _reason.text.trim()),
      problem: (error) => knownRefusalText(l10n, error) ?? l10n.movePeopleEndFailed,
    );
    if (!mounted) return;
    if (problem == null) return Navigator.of(context).pop();
    setState(() {
      _busy = false;
      _problem = problem;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.movePeopleEndTitle(widget.name)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.md,
        children: [
          Text(l10n.movePeopleEndMeans),
          Text(l10n.movePeopleEndForGood, key: const ValueKey('move-end-for-good')),
          AppTextField(
            key: const ValueKey('move-end-reason'),
            controller: _reason,
            label: l10n.movePeopleEndReason,
            maxLength: TextLimits.moveEndReason,
            maxLines: 2,
            counter: false,
          ),
          if (_problem case final problem?)
            InlineBanner(key: const ValueKey('move-end-problem'), icon: Icons.error_outline, text: problem),
        ],
      ),
      actions: [
        TextButton(key: const ValueKey('move-end-cancel'), onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
        FilledButton(key: const ValueKey('move-end-submit'), onPressed: _busy ? null : _end, child: Text(l10n.movePeopleEnd)),
      ],
    );
  }
}
