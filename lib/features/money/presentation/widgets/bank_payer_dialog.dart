// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Asks which customer a movement in came from, when it pays no invoice yet:
// members and billing customers by name, with a search.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/radio_row.dart';
import '../../domain/billing_customer.dart';
import '../../providers/billing_customer_names.dart' show billingCustomersReadableProvider;
import '../../providers/billing_customer_providers.dart';
import '../../providers/money_workspace_seam.dart';
import '../customer_name_text.dart';
import '../was_member_text.dart';

/// The customer whose payment money in is, of the workspace [workspaceId]; null when cancelled.
Future<String?> showBankPayerDialog(BuildContext context, {String workspaceId = ''}) =>
    showTask<String>(context, size: TaskSize.beside, builder: (_) => _BankPayerDialog(workspaceId: workspaceId));

class _BankPayerDialog extends ConsumerStatefulWidget {
  const _BankPayerDialog({required this.workspaceId});

  final String workspaceId;

  @override
  ConsumerState<_BankPayerDialog> createState() => _BankPayerDialogState();
}

class _BankPayerDialogState extends ConsumerState<_BankPayerDialog> {
  final _query = TextEditingController();
  String? _member;
  String? _error;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _submit() {
    final member = _member;
    if (member == null) {
      setState(() => _error = context.l10n.bankPayerRequired);
      return;
    }
    Navigator.of(context).pop(member);
  }

  /// The billing customers this person may read; none for whoever may not.
  AsyncValue<List<BillingParty>> _parties() => widget.workspaceId.isNotEmpty && ref.watch(billingCustomersReadableProvider)
      ? partiesForForm(ref.watch(billingCustomersProvider(widget.workspaceId)), filming: ref.watch(recordingPrivacyProvider))
      : const AsyncData([]);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final names =
        ref.watch(memberNamesProvider).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value ??
        const <String, String>{}; // empty-ok: names are labels; an unread one is left blank, never a figure
    final membersRead = ref.watch(workspaceMembersProvider);
    final partiesRead = _parties();
    // The choices are offered only from lists that were read.
    final standIn = ReadsAnswer.of([membersRead, partiesRead]).standIn(
      onRetry: () => ref
        ..invalidate(workspaceMembersProvider)
        ..invalidate(billingCustomersProvider(widget.workspaceId)),
    );
    if (standIn != null) return TaskChoice(title: l10n.bankPayerTitle, content: standIn, actions: const []);
    final wanted = foldForSearch(_query.text.trim());
    final all = {
      for (final p in partiesRead.requireValue)
        if (!p.archived) p.subjectId: p.displayName,
      // Someone still in the space: the server refuses a member who left and is no customer.
      for (final m in membersRead.requireValue)
        if (m.status != MemberStatus.exited && !m.isKiosk) m.id: customerNameText(l10n, names[m.id]),
    };
    final were = {
      for (final p in partiesRead.requireValue)
        if (p.formerMember && !p.archived) p.subjectId: wasMemberText(context, p.wasMember),
    };
    final gone = {
      for (final m in membersRead.requireValue)
        if (m.isKiosk || (m.status == MemberStatus.exited && !were.containsKey(m.id))) m.id,
    };
    final shown = [
      for (final MapEntry(:key, :value) in all.entries)
        if (!gone.contains(key) && foldForSearch(value).contains(wanted)) (id: key, name: value),
    ]..sort((a, b) => compareNames(a.name, b.name));
    return TaskChoice(
      title: l10n.bankPayerTitle,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.bankPayerBody),
          const FormGap.small(),
          AppTextField(
            key: const ValueKey('bank-payer-search'),
            controller: _query,
            label: l10n.bankPayerSearch,
            error: _error,
            onChanged: (_) => setState(() {}),
          ),
          RadioGroup<String>(
            key: const ValueKey('bank-payer-member'),
            groupValue: _member,
            onChanged: (id) => setState(() {
              _member = id;
              _error = null;
            }),
            child: Column(
              children: [
                for (final c in shown)
                  RadioRow<String>(
                    key: ValueKey('bank-payer-${c.id}'),
                    value: c.id,
                    title: Text(c.name),
                    subtitle: switch (were[c.id]) {
                      final was? => Text(was),
                      null => null,
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('bank-payer-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(key: const ValueKey('bank-payer-confirm'), onPressed: _submit, child: Text(l10n.bankPayerConfirm)),
      ],
    );
  }
}
