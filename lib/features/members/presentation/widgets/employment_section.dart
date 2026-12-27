// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The employment in a member's record: the terms today, the next change, the history and the bank account, each as far as
// the reader sees it, and under managePay the ways to change them.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/parties/roles_left_seam.dart';
import '../../../../core/privacy/recording_banner.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/employment.dart';
import '../../domain/employment_overview.dart';
import '../../providers/employment_providers.dart';
import '../employment_words.dart';
import 'employment_sheets.dart';

/// The employment of [memberId]; it takes no room and asks nothing where the reader sees none of it.
class EmploymentSection extends ConsumerWidget {
  const EmploymentSection({super.key, required this.workspaceId, required this.memberId, required this.nameOf});

  final String workspaceId;
  final String memberId;

  /// The name a member is shown under, for whoever wrote a change; null while the names are read.
  final String? Function(String memberId) nameOf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reach = ref.watch(employmentReachProvider(memberId));
    if (reach == EmploymentReach.none) return const SizedBox.shrink();
    final key = (workspaceId: workspaceId, memberId: memberId);
    return AsyncReadBody<Employment?>.part(
      key: const ValueKey('employment-section'),
      value: ref.watch(employmentOfProvider(key)).shownRead(keep: ref.watch(keepsShownPeopleProvider)),
      onRetry: () => ref.invalidate(employmentOfProvider(key)),
      retryKey: const ValueKey('employment-retry'),
      refusal: (error) => employmentReadProblem(context.l10n, error),
      data: (employment) => employment == null
          ? const SizedBox.shrink()
          : _Employment(place: key, employment: employment, changes: ref.watch(changesEmploymentProvider), nameOf: nameOf),
    );
  }
}

/// The parts of an employment that was read.
class _Employment extends ConsumerWidget {
  const _Employment({required this.place, required this.employment, required this.changes, required this.nameOf});

  final EmploymentKey place;
  final Employment employment;

  /// Whether the reader changes it.
  final bool changes;
  final String? Function(String memberId) nameOf;

  /// Asks for the last day, with the other roles of the person beside it, and ends those that were ticked once it is saved.
  Future<bool> _end(BuildContext context, WidgetRef ref) async {
    final left = ref.read(rolesLeftProvider)?.call(
      context,
      holder: (workspaceId: place.workspaceId, personId: place.memberId, name: nameOf(place.memberId) ?? ''),
      ending: PersonRole.employed,
    );
    final saved = await showEmploymentEndSheet(context, place: place, read: employment, left: left);
    if (saved) await left?.endTicked();
    return saved;
  }

  /// Opens a form, unless the app is being filmed: what the page shows then is invented and must not be saved.
  void _open(BuildContext context, WidgetRef ref, Future<bool> Function() form) {
    if (!refusedWhileRecording(context, ref)) unawaited(form());
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final words = EmploymentWords(context, filmed: ref.watch(recordingPrivacyProvider));
    final terms = employment.terms;
    final today = employment.inForce;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (terms != null) ...[
          _Heading(l10n.employmentToday, help: HelpDot(l10n.employmentTitle, anchor: HelpAnchor.employment)),
          if (today == null)
            Text(l10n.employmentNotToday, key: const ValueKey('employment-not-today'))
          else
            _Term(key: const ValueKey('employment-today'), term: today, words: words),
          const FormGap(),
          _Heading(l10n.employmentNext),
          Text(words.next(employment.nextChange), key: const ValueKey('employment-next')),
          if (changes) ...[
            const FormGap.small(),
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                TextButton.icon(
                  key: const ValueKey('employment-add'),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.employmentAdd),
                  onPressed: () => _open(context, ref, () => showEmploymentTermSheet(context, place: place, read: employment)),
                ),
                if (terms.any((t) => t.standing != EmploymentStanding.past))
                  TextButton.icon(
                    key: const ValueKey('employment-end'),
                    icon: const Icon(Icons.event_busy_outlined),
                    label: Text(l10n.employmentEnd),
                    onPressed: () => _open(context, ref, () => _end(context, ref)),
                  ),
              ],
            ),
            for (final term in terms)
              ListTile(
                key: ValueKey('employment-correct-${term.id}'),
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.edit_outlined),
                title: Text(words.line(term)),
                subtitle: Text(l10n.employmentCorrect),
                onTap: () => _open(
                  context,
                  ref,
                  () => showEmploymentTermSheet(context, place: place, read: employment, term: term),
                ),
              ),
          ],
          const FormGap(),
        ],
        _Heading(l10n.bankPreviewAccount),
        _Account(employment: employment),
        // whoever reads the account's revision may state the next one
        if (changes && employment.accountRevision != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('employment-account-edit'),
              icon: const Icon(Icons.account_balance_outlined),
              label: Text(l10n.employmentAccountEdit),
              onPressed: () => _open(context, ref, () => showEmployeeAccountSheet(context, place: place, read: employment)),
            ),
          ),
        if (employment.history case final history? when history.isNotEmpty) _History(history: history, words: words, nameOf: nameOf),
      ],
    );
  }
}

/// The heading of one part, with its [help] where the guide has a section on it.
class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.help});

  final String text;
  final Widget? help;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(text, style: Theme.of(context).textTheme.titleSmall)),
      ?help,
    ],
  );
}

/// One set of terms: since when, the amount, and what else the pay office is told.
class _Term extends StatelessWidget {
  const _Term({super.key, required this.term, required this.words});

  final EmploymentTerm term;
  final EmploymentWords words;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(words.period(term)),
      Text(words.amount(term.pay), style: Theme.of(context).textTheme.titleMedium),
      for (final detail in words.details(term.pay)) Text(detail),
    ],
  );
}

/// The bank account: given or missing, and for whoever reads it the account itself with what the check said.
class _Account extends StatelessWidget {
  const _Account({required this.employment});

  final Employment employment;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final account = employment.account;
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          employment.accountGiven ? l10n.employmentAccountGiven : l10n.employmentAccountMissing,
          key: const ValueKey('employment-account'),
        ),
        if (account != null) ...[
          for (final line in [account.holder, account.iban, account.bic])
            if (line.isNotEmpty) Text(line),
          if (!account.valid)
            Row(
              key: const ValueKey('employment-account-unchecked'),
              children: [
                Icon(Icons.warning_amber_outlined, color: colors.error),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text(l10n.employmentAccountUnchecked, style: TextStyle(color: colors.error))),
              ],
            ),
        ],
      ],
    );
  }
}

/// Every revision of the terms, the last first, folded until somebody opens it.
class _History extends StatelessWidget {
  const _History({required this.history, required this.words, required this.nameOf});

  final List<EmploymentRevision> history;
  final EmploymentWords words;
  final String? Function(String memberId) nameOf;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ExpansionTile(
      key: const ValueKey('employment-history'),
      tilePadding: EdgeInsets.zero,
      title: Text(l10n.employmentHistory),
      children: [
        for (final entry in history)
          ListTile(
            key: ValueKey('employment-history-${entry.term.revision}'),
            contentPadding: EdgeInsets.zero,
            title: Text(entry.withdrawn ? l10n.employmentTakenBack(words.line(entry.term)) : words.line(entry.term)),
            subtitle: Text(switch (entry.changedBy) {
              null => l10n.employmentHistoryCarried(words.when(entry.changedAt)),
              final writer => l10n.employmentHistoryBy(
                words.when(entry.changedAt),
                nameOf(writer) ?? '',
              ),
            }),
          ),
      ],
    );
  }
}
