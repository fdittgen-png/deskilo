// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4645 -- the suggested chart, read before it is taken: each account with its code, name, type and the entry kind it
// is proposed for, then "Add these N accounts". A run that stopped half-way is finished the same way: only the
// accounts and entry kinds still missing are listed and saved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/book_chart.dart';
import '../../providers/book_profile_providers.dart';
import 'book_chart_words.dart';

/// The suggested accounts of [suggested] that [accounts] (by code) and [mappings] (by entry kind) do not hold yet.
List<SuggestedAccount> missingSuggested(
  List<SuggestedAccount> suggested,
  List<BookAccount> accounts,
  List<BookMapping> mappings,
) => [
  for (final s in suggested)
    if (!accounts.any((a) => a.issuerSiteId == s.account.issuerSiteId && a.code == s.account.code) ||
        !mappings.any(
          (m) => m.issuerSiteId == s.account.issuerSiteId && m.role == s.role && m.qualifier == s.qualifier,
        ))
      s,
];

/// The suggested chart of [missing], for reading and then adding; it answers true when it was added.
class SuggestedChartTask extends ConsumerWidget {
  const SuggestedChartTask({
    super.key,
    required this.missing,
    required this.accounts,
    required this.mappings,
    required this.start,
  });

  /// The day the suggested kinds of entry book from.
  final DateTime start;

  final List<SuggestedAccount> missing;
  final List<BookAccount> accounts;
  final List<BookMapping> mappings;

  /// Opens the task beside the page at the desk, as a sheet on a phone.
  Future<bool> open(BuildContext context) async =>
      await showTask<bool>(context, size: TaskSize.standard, builder: (_) => this) ?? false;

  Future<String?> _add(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final outcome = await ref.read(bookProfileCommandsProvider).adoptSuggested(
      missing,
      effectiveFrom: start,
      current: mappings,
      existing: accounts,
    );
    // what went through stays: the page offers to finish the rest
    ref.invalidate(bookChartProvider);
    final words = bookSaveWords(l10n, outcome);
    if (words != null) return words;
    if (context.mounted) AppSnack.success(context, l10n.bookChartSuggestedDone);
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final count = {for (final s in missing) s.account.code}.length;
    return AppFormSheet(
      title: l10n.bookChartSuggest,
      submitLabel: l10n.bookChartSuggestedAdd(count),
      submitKey: const ValueKey('book-chart-suggest-add'),
      onSubmit: () => _add(context, ref),
      builder: (context, refresh) => [
        Text(l10n.bookChartSuggestedIntro(appFormatOf(context).date(start))),
        const FormGap(),
        for (final s in missing)
          ListTile(
            key: ValueKey('book-suggested-${s.account.code}-${s.role.wire}'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text('${s.account.code} · ${s.account.name}'),
            subtitle: Text(
              '${bookAccountTypeLabel(l10n, s.account.type)} · ${bookKindLabel(l10n, s.role, s.qualifier)}',
            ),
          ),
      ],
    );
  }
}
