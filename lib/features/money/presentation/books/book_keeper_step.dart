// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The first step of the books: one question, who keeps them. "I do, here"
// also takes the suggested accounts, so the journal of the year is there.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../application/save_book_profile.dart';
import '../../domain/book_chart.dart';
import '../../domain/book_start.dart';
import '../../providers/book_profile_providers.dart';
import '../widgets/book_profile_sheet.dart';
import 'book_chart_words.dart';

/// The question, the facts it is saved with, and the earlier answers.
class BookKeeperStep extends ConsumerStatefulWidget {
  const BookKeeperStep({
    super.key,
    required this.draft,
    required this.issuerName,
    required this.current,
    required this.accounts,
    required this.mappings,
    required this.missing,
    required this.onAnswered,
  });

  /// A new book with its issuer, currency and start of the year filled in.
  final BookProfile draft;

  /// The name of the business whose books these are.
  final String issuerName;

  /// The answer in force; null before the first one.
  final BookProfile? current;
  final List<BookAccount> accounts;
  final List<BookMapping> mappings;

  /// The suggested accounts the chart does not hold yet.
  final List<SuggestedAccount> missing;

  /// Called after a saved answer: the page moves to the next open step.
  final VoidCallback onAnswered;

  @override
  ConsumerState<BookKeeperStep> createState() => _BookKeeperStepState();
}

class _BookKeeperStepState extends ConsumerState<BookKeeperStep> {
  var _saving = false;
  String? _refusal;

  /// Saves [authority]; a book kept here first gets its accounts from the
  /// start of the year, because the server refuses it without them.
  Future<BookSaveOutcome> _save(BookAuthority authority) async {
    final commands = ref.read(bookProfileCommandsProvider);
    final filled = widget.draft;
    final draft = BookProfile(
      id: '',
      workspaceId: filled.workspaceId,
      issuerSiteId: filled.issuerSiteId,
      authority: authority,
      externalSystem: filled.externalSystem,
      functionalCurrency: filled.functionalCurrency,
      fiscalYearStartMonth: filled.fiscalYearStartMonth,
      fiscalYearStartDay: filled.fiscalYearStartDay,
      basis: filled.basis,
      effectiveFrom: filled.effectiveFrom,
      revision: 0,
    );
    var mappings = widget.mappings;
    if (authority == BookAuthority.localBook) {
      final start = draft.effectiveFrom;
      var outcome = await commands.applyFrom(
        start,
        moved: mappingsToMove(mappings, draft.issuerSiteId, start),
        accounts: widget.accounts,
        current: mappings,
      );
      if (outcome == BookSaveOutcome.saved) {
        outcome = await commands.adoptSuggested(
          widget.missing,
          effectiveFrom: start,
          current: mappings,
          existing: widget.accounts,
        );
      }
      ref.invalidate(bookChartProvider);
      if (outcome != BookSaveOutcome.saved) return outcome;
      mappings = (await ref.read(bookChartProvider.future)).mappings;
    }
    return commands.save(draft, mappings: mappings);
  }

  Future<void> _answer(BookAuthority authority) async {
    if (_saving) return;
    final l10n = context.l10n;
    setState(() {
      _saving = true;
      _refusal = null;
    });
    String? refusal;
    try {
      final outcome = await _save(authority);
      refusal = outcome == BookSaveOutcome.unmapped ? l10n.booksNeedAccounts : bookSaveWords(l10n, outcome);
      ref.invalidate(bookProfilesProvider);
    } on Exception catch (e, st) {
      TraceLogger.instance.warn('money', 'who keeps the books not saved', error: e, stackTrace: st);
      refusal = l10n.bookSaveFailed;
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _refusal = refusal;
    });
    if (refusal == null) widget.onAnswered();
  }

  /// The answer that needs a different fact is given on the whole form.
  Future<void> _change() async {
    final saved = await showBookProfileSheet(context, editing: widget.current, initial: widget.draft);
    if (saved && mounted) widget.onAnswered();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final book = widget.current ?? widget.draft;
    final yearStart = appFormatOf(context)
        .dates(DateShape.monthDay)
        .format(DateTime(2026, book.fiscalYearStartMonth, book.fiscalYearStartDay));
    return ListView(
      children: [
        Text(l10n.booksQuestion, style: Theme.of(context).textTheme.titleMedium),
        const FormGap(),
        AppChoiceChips<BookAuthority>(
          key: const ValueKey('books-keeper'),
          choices: [
            AppChoice(value: BookAuthority.localBook, label: l10n.booksKeeperMe, key: const ValueKey('books-keeper-me')),
            AppChoice(
              value: BookAuthority.preAccounting,
              label: l10n.booksKeeperAccountant,
              key: const ValueKey('books-keeper-accountant'),
            ),
          ],
          // a named outside software is the accountant's too
          selected: switch (widget.current?.authority) {
            null => null,
            BookAuthority.localBook => BookAuthority.localBook,
            _ => BookAuthority.preAccounting,
          },
          // a given answer is changed on the form, with the day it changes
          onSelected: (a) => widget.current == null ? _answer(a) : _change(),
        ),
        if (_saving) const LinearProgressIndicator(),
        if (_refusal case final why?)
          Text(why, key: const ValueKey('books-keeper-refused'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
        const FormGap(),
        Text(
          l10n.booksFacts(widget.issuerName, book.functionalCurrency, yearStart),
          key: const ValueKey('books-facts'),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(key: const ValueKey('books-change'), onPressed: _change, child: Text(l10n.bookMappingChange)),
        ),
        const Divider(),
        // also before an answer: it counts books this version cannot read
        BookProfileSection(initial: widget.draft),
      ],
    );
  }
}
