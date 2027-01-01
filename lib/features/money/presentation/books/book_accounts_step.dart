// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The second step of the books: the accounts and the kinds of entry, and the
// documents that are older than the accounts, with the way to include them.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_tab_bar.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../application/save_book_profile.dart';
import '../../domain/book_chart.dart';
import '../../domain/book_start.dart';
import '../../providers/book_profile_providers.dart';
import 'book_chart_words.dart';
import 'chart_tables.dart';

/// The chart of one site in two tabs.
class BookAccountsStep extends ConsumerStatefulWidget {
  const BookAccountsStep({
    super.key,
    required this.workspaceId,
    required this.siteId,
    required this.accounts,
    required this.mappings,
    required this.suggested,
    required this.missing,
    this.without = const [],
    required this.today,
    required this.start,
    required this.leftOut,
  });

  final String workspaceId;
  final String siteId;
  final List<BookAccount> accounts;
  final List<BookMapping> mappings;
  final List<SuggestedAccount> suggested;
  final List<SuggestedAccount> missing;

  /// The entry kinds of this year that have no account yet, as they are written: no accounting file is made before.
  final List<String> without;

  /// The business's day.
  final DateTime today;

  /// The day the accounts should apply from.
  final DateTime start;

  /// The documents older than the accounts; null when there are none.
  final ({int count, DateTime before})? leftOut;

  @override
  ConsumerState<BookAccountsStep> createState() => _BookAccountsStepState();
}

class _BookAccountsStepState extends ConsumerState<BookAccountsStep> with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 2, vsync: this, initialIndex: _chosenByKind ? 1 : 0);
  var _saving = false;
  String? _refusal;

  /// Whether an entry kind waits for an account that no suggestion names: it is then chosen in the second tab, while a
  /// suggested account is taken over from the first.
  bool get _chosenByKind => widget.without.any(
    (wire) => !widget.missing.any((s) => wire == s.role.wire || wire == '${s.role.wire}:${s.qualifier}'),
  );

  @override
  void didUpdateWidget(BookAccountsStep old) {
    super.didUpdateWidget(old);
    // what the year lacks is read after the page
    if (old.without.isEmpty && _chosenByKind) _tabs.index = 1;
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  /// The accounts in use apply from the start of the year as well.
  Future<void> _apply() async {
    if (_saving) return;
    _saving = true;
    final l10n = context.l10n;
    String? refusal;
    try {
      final BookSaveOutcome outcome = await ref.read(bookProfileCommandsProvider).applyFrom(
        widget.start,
        moved: mappingsToMove(widget.mappings, widget.siteId, widget.start),
        accounts: widget.accounts,
        current: widget.mappings,
      );
      refusal = bookSaveWords(l10n, outcome);
    } on Exception catch (e, st) {
      TraceLogger.instance.warn('money', 'accounts not applied from the start', error: e, stackTrace: st);
      refusal = l10n.bookSaveFailed;
    }
    // what went through stays: the banner counts what is still left out
    ref.invalidate(bookChartProvider);
    _saving = false;
    if (mounted) setState(() => _refusal = refusal);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.leftOut case final left?)
          InlineBanner(
            key: const ValueKey('books-left-out'),
            icon: Icons.event_busy_outlined,
            severity: InlineBannerSeverity.info,
            text: _refusal ?? l10n.booksLeftOut(left.count, format.date(left.before)),
            actionLabel: l10n.booksApplyFrom(format.date(widget.start)),
            actionKey: const ValueKey('books-apply-from'),
            onAction: () => unawaited(_apply()),
          ),
        AppTabBar(
          key: const ValueKey('book-chart-tabs'),
          controller: _tabs,
          tabs: [
            AppTab(l10n.bookChartTabAccounts, key: const ValueKey('book-chart-tab-accounts')),
            AppTab(l10n.bookChartTabEntries, key: const ValueKey('book-chart-tab-entries')),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              ChartAccounts(
                workspaceId: widget.workspaceId,
                siteId: widget.siteId,
                accounts: widget.accounts,
                mappings: widget.mappings,
                today: widget.today,
                start: widget.start,
                suggested: widget.suggested,
                missing: widget.missing,
              ),
              ChartEntries(
                siteId: widget.siteId,
                accounts: widget.accounts,
                mappings: widget.mappings,
                today: widget.today,
                start: widget.start,
                suggested: widget.suggested,
                without: widget.without,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
