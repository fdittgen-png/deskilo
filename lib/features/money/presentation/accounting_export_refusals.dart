// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why a posted file cannot be made, in plain words, and the step of the
// books page that puts it right: said beside the format, before it is chosen.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../l10n/app_localizations.dart';
import '../application/generic_journal_export.dart';
import '../domain/accounting_export_formats.dart';
import '../domain/accounting_format.dart';
import '../domain/archive_bundle.dart';
import '../domain/book_chart.dart';
import 'books/book_chart_words.dart';

/// The steps of the books page, in their order.
enum BookStep { keeper, accounts, export }

/// The address of the books page opened at [step].
String booksStepPath(BookStep step) => '${Routes.bookChart}?step=${step.name}';

/// Why a format cannot be made, and the step that fixes it when one does.
typedef FormatRefusal = ({String why, BookStep? step});

/// The kind of entry [wire] in words; one this build has no words for as sent.
String _kind(AppLocalizations l10n, String wire) => switch (BookRole.values.where((r) => r.wire == wire).firstOrNull) {
  final role? => bookRoleLabel(l10n, role),
  null => wire,
};

/// The refusal of [journal] where the books themselves stop every posted
/// file; null for a journal that can be written.
FormatRefusal? journalRefusalOf(BuildContext context, GenericJournal? journal) {
  final l10n = context.l10n;
  final day = MaterialLocalizations.of(context).formatMediumDate;
  return switch (journal) {
    JournalNeedsLocalBook() => (why: l10n.journalNeedsLocalBook, step: BookStep.keeper),
    JournalBlocked(:final roles, :final documents) => (
      why: [
        if (roles.isNotEmpty) l10n.journalBlocked(roles.map((r) => _kind(l10n, r)).join(', ')),
        if (documents.isNotEmpty) l10n.journalBlockedDocuments(documents.join(', ')),
      ].join(' '),
      step: roles.isEmpty ? null : BookStep.accounts,
    ),
    JournalWithoutIssuer(:final count, :final first) => (why: l10n.journalWithoutIssuer(count, first), step: null),
    JournalNothingPosted(:final count) => (why: l10n.journalNothingPosted(count), step: BookStep.accounts),
    JournalUnreadable(:final count) => (why: l10n.journalUnreadableEntries(count), step: null),
    JournalNeedsRates(:final documents) => (why: l10n.journalNeedsRates(documents.join(', ')), step: null),
    JournalOpeningRefused(:final period, :final subjects) => (
      why: l10n.journalOpeningRefused(
        day(period.from), day(period.to), subjects.map((s) => _kind(l10n, s)).join(', ')),
      step: BookStep.accounts,
    ),
    _ => null,
  };
}

/// [refusal] for each of [formats] written from the postings in [country];
/// the formats rebuilt from documents need no book and stay open.
Map<String, FormatRefusal> formatRefusals(
  List<AccountingFormat> formats,
  FormatRefusal? refusal, {
  required String country,
  required bool hasLocalBook,
}) => {
  if (refusal != null)
    for (final f in formats)
      if (sourcesOf(f.id) case final need
          when need.posting == ExportPosting.only ||
              (need.posting == ExportPosting.whenLocalBook &&
                  hasLocalBook &&
                  (!need.archive || archiveCarriesFec(country))))
        f.id: refusal,
};
