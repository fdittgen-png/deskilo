// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4645 -- which account an entry kind books to is a dated accounting decision, taken in a small task: the accounts
// that fit it, the day it holds from (the business's today unless changed), and the versions before it on request.
// Saved, the page says from when it holds; refused, it says why and keeps the choice.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/radio_row.dart';
import '../../domain/book_chart.dart';
import '../../providers/book_profile_providers.dart';
import 'book_cash_reasons.dart';
import 'book_chart_words.dart';

/// The entry kind of one row of the page: a role, and the rate group it is for.
typedef BookKind = ({BookRole role, String? qualifier});

/// The version of [kind]'s mapping for [issuerSiteId] in force on [day], or null.
BookMapping? bookMappingInForce(List<BookMapping> mappings, String issuerSiteId, BookKind kind, DateTime day) =>
    bookMappingHistory(mappings, issuerSiteId, kind.role, qualifier: kind.qualifier)
        .where((m) => !m.effectiveFrom.isAfter(day))
        .firstOrNull;

/// The change of [kind]'s account for [issuerSiteId] as a task; it answers true when a version was saved.
class BookMappingTask extends ConsumerStatefulWidget {
  const BookMappingTask({
    super.key,
    required this.issuerSiteId,
    required this.kind,
    required this.accounts,
    required this.mappings,
    required this.today,
    required this.start,
  });

  /// The business's day: what a change holds from unless the person picks another.
  final DateTime today;

  /// The first day of the books: what the first account of an entry kind holds from, because what it is asked for is as a
  /// rule older than today.
  final DateTime start;
  final String issuerSiteId;
  final BookKind kind;
  final List<BookAccount> accounts;
  final List<BookMapping> mappings;

  /// Opens the task beside the page at the desk, as a sheet on a phone.
  Future<bool> open(BuildContext context) async =>
      await showTask<bool>(context, size: TaskSize.standard, builder: (_) => this) ?? false;

  @override
  ConsumerState<BookMappingTask> createState() => _BookMappingTaskState();
}

class _BookMappingTaskState extends ConsumerState<BookMappingTask> {
  late final DateTime _today = widget.today;
  late final List<BookAccount> _fitting = [
    for (final a in widget.accounts)
      if (mappingProblem(widget.kind.role, a, widget.issuerSiteId) == null) a,
  ];
  late BookAccount? _account = _fitting
      .where((a) => a.id == bookMappingInForce(widget.mappings, widget.issuerSiteId, widget.kind, _today)?.accountId)
      .firstOrNull;
  late DateTime? _from = _isFirst ? widget.start : _today;

  /// Whether nothing of this kind could go to an account so far: no version of it, nor of its role as a whole.
  bool get _isFirst => !widget.mappings.any(
    (m) =>
        m.issuerSiteId == widget.issuerSiteId &&
        m.role == widget.kind.role &&
        (m.qualifier == null || m.qualifier == widget.kind.qualifier),
  );

  String _accountText(String accountId) =>
      widget.accounts.where((a) => a.id == accountId).map((a) => '${a.code} · ${a.name}').firstOrNull ?? '';

  Future<String?> _save(String label) async {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final account = _account!;
    final from = _from!;
    final outcome = await ref.read(bookProfileCommandsProvider).saveMapping(
      role: widget.kind.role,
      qualifier: widget.kind.qualifier,
      account: account,
      effectiveFrom: from,
      current: widget.mappings,
    );
    final words = bookSaveWords(l10n, outcome);
    if (words != null) return words;
    ref.invalidate(bookChartProvider);
    if (mounted) {
      AppSnack.success(context, l10n.bookMappingSaved(label, '${account.code} · ${account.name}', format.shortDate(from)));
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final label = bookKindLabel(
      l10n,
      widget.kind.role,
      widget.kind.qualifier,
      reasons: bookCashReasons(ref, widget.mappings),
    );
    final history = bookMappingHistory(
      widget.mappings,
      widget.issuerSiteId,
      widget.kind.role,
      qualifier: widget.kind.qualifier,
    );
    return AppFormSheet(
      title: l10n.bookMappingChangeTitle(label),
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('book-mapping-save'),
      validate: () => {
        if (_account == null) 'account': l10n.bookMappingNoFitting,
        if (_from == null) 'from': l10n.bookMappingFrom,
      },
      onSubmit: () => _save(label),
      builder: (context, refresh) => [
        if (_fitting.isEmpty)
          Text(l10n.bookMappingNoFitting, key: const ValueKey('book-mapping-none'))
        else
          RadioGroup<String>(
            key: const ValueKey('book-mapping-accounts'),
            groupValue: _account?.id,
            onChanged: (id) {
              _account = _fitting.firstWhere((a) => a.id == id);
              refresh();
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final a in _fitting)
                  RadioRow<String>(
                    key: ValueKey('book-mapping-account-${a.code}'),
                    value: a.id,
                    title: Text('${a.code} · ${a.name}'),
                  ),
              ],
            ),
          ),
        const FormGap(),
        AppDateField(
          key: const ValueKey('book-mapping-from'),
          fieldKey: 'from',
          label: l10n.bookMappingFrom,
          value: _from,
          isRequired: true,
          onChanged: (read) => _from = read.date,
        ),
        if (history.isNotEmpty)
          ExpansionTile(
            key: const ValueKey('book-mapping-history'),
            tilePadding: EdgeInsets.zero,
            title: Text(l10n.bookMappingHistory),
            children: [
              for (final m in history)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.bookMappingHistoryLine(format.shortDate(m.effectiveFrom), _accountText(m.accountId))),
                ),
            ],
          ),
      ],
    );
  }
}
