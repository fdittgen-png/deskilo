// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The part of a cash reason's sheet that says where the books take its money: one choice for each issuer with a chart,
// and the day a change holds from. Shown to who sets the accounts of the books.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/save_book_profile.dart';
import '../../domain/book_chart.dart';
import '../../domain/cash_reason_accounts.dart';
import '../books/book_chart_words.dart';

/// The accounts a person picks for one reason while its sheet is open, and their saving.
class CashReasonAccountsDraft {
  CashReasonAccountsDraft({
    required this.code,
    required this.choices,
    required this.mappings,
    required this.commands,
    required DateTime today,
  }) : from = today,
       _picked = {for (final c in choices) c.issuerSiteId: c.current?.id};

  /// The reason's code; null for one not saved yet.
  final String? code;
  final List<CashReasonAccountChoice> choices;

  /// The versions that stand, for the revision a save replaces.
  final List<BookMapping> mappings;
  final BookProfiles commands;

  /// The day a change holds from; null while the field holds no day.
  DateTime? from;

  /// The picked account of each issuer; null for the money's usual way.
  final Map<String, String?> _picked;

  /// The issuers whose change went through: a second press after a refusal sends only the rest.
  final Set<String> _done = {};

  /// Picks [accountId] for [choice].
  void pick(CashReasonAccountChoice choice, String? accountId) => _picked[choice.issuerSiteId] = accountId;

  /// What stands picked for [choice].
  String? pickedFor(CashReasonAccountChoice choice) => _picked[choice.issuerSiteId];

  Iterable<CashReasonAccountChoice> get _changed => choices.where(
    (c) => !_done.contains(c.issuerSiteId) && _picked[c.issuerSiteId] != c.current?.id,
  );

  /// Whether each field names its issuer.
  bool get asksSeveralIssuers => choices.length > 1;

  /// Whether anything differs from what holds today.
  bool get changed => _changed.isNotEmpty;

  /// Saves what changed for the reason [savedCode]; null when all went through, else the words to show.
  Future<String?> save(AppLocalizations l10n, String savedCode) async {
    for (final c in _changed.toList()) {
      final id = _picked[c.issuerSiteId];
      final account = id == null ? c.fallback : c.accounts.where((a) => a.id == id).firstOrNull;
      if (account == null) return l10n.bookChartRefused;
      final words = bookSaveWords(
        l10n,
        await commands.saveMapping(
          role: BookRole.cashReason,
          qualifier: savedCode,
          account: account,
          effectiveFrom: from!,
          current: mappings,
        ),
      );
      if (words != null) return words;
      _done.add(c.issuerSiteId);
    }
    return null;
  }
}

/// The fields of [draft]: the account by issuer, and once one is changed the day it holds from.
class CashReasonAccountFields extends StatelessWidget {
  const CashReasonAccountFields({super.key, required this.draft, required this.onChanged});

  final CashReasonAccountsDraft draft;

  /// Called after a pick, so the sheet shows or hides the day.
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cost = cashReasonFallbackRole(draft.code) == BookRole.expenses;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final c in draft.choices) ...[
          AppDropdownField<String>(
            key: ValueKey('cash-reason-account-${c.issuerSiteId}'),
            label: draft.asksSeveralIssuers ? l10n.cashReasonsAccountOf(c.issuerName) : l10n.cashReasonsAccount,
            value: draft.pickedFor(c) ?? '',
            helper: cost ? l10n.cashReasonsAccountHelpExpense : l10n.cashReasonsAccountHelp,
            items: [
              if (c.offersFallback) ('', cost ? l10n.bookRoleExpenses : l10n.cashReasonsAccountDefault),
              for (final a in c.accounts) (a.id, '${a.code} · ${a.name}'),
            ],
            onChanged: (id) {
              draft.pick(c, id == null || id.isEmpty ? null : id);
              onChanged();
            },
          ),
          const FormGap(),
        ],
        if (draft.changed) ...[
          AppDateField(
            key: const ValueKey('cash-reason-account-from'),
            fieldKey: 'from',
            label: l10n.bookMappingFrom,
            value: draft.from,
            isRequired: true,
            onChanged: (read) => draft.from = read.date,
          ),
          const FormGap(),
        ],
      ],
    );
  }
}
