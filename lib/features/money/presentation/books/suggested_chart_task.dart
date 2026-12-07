// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4645 -- the suggested chart, read before it is taken: each account with its code, name, type and the entry kind it
// is proposed for, then "Add these N accounts". A run that stopped half-way is finished the same way: only the
// accounts and entry kinds still missing are listed and saved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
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

/// Opens the suggested chart of [missing] for reading, then adding; true when it was added.
Future<bool> openSuggestedChartTask(
  BuildContext context,
  WidgetRef ref, {
  required List<SuggestedAccount> missing,
  required List<BookAccount> accounts,
  required List<BookMapping> mappings,
}) {
  final l10n = context.l10n;
  final count = {for (final s in missing) s.account.code}.length;
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.bookChartSuggest,
      submitLabel: l10n.bookChartSuggestedAdd(count),
      submitKey: const ValueKey('book-chart-suggest-add'),
      onSubmit: () async {
        final now = ref.read(clockProvider).now();
        final outcome = await ref.read(bookProfileCommandsProvider).adoptSuggested(
          missing,
          effectiveFrom: DateTime(now.year, now.month, now.day),
          current: mappings,
          existing: accounts,
        );
        // what went through stays: the page offers to finish the rest
        ref.invalidate(bookChartProvider);
        final words = bookSaveWords(l10n, outcome);
        if (words != null) return words;
        if (context.mounted) AppSnack.success(context, l10n.bookChartSuggestedDone);
        return null;
      },
      builder: (context, refresh) => [
        Text(l10n.bookChartSuggestedIntro),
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
    ),
  );
}
