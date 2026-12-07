// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4645 -- which account an entry kind books to is a dated accounting decision, taken in a small task: the accounts
// that fit it, the day it holds from (today unless changed), and the versions before it on request. Saved, the page
// says from when it holds; refused, it says why and keeps the choice.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/radio_row.dart';
import '../../domain/book_chart.dart';
import '../../providers/book_profile_providers.dart';
import 'book_chart_words.dart';

/// The entry kind of one row of the page: a role, and the rate group it is for.
typedef BookKind = ({BookRole role, String? qualifier});

/// The version of [kind]'s mapping for [issuerSiteId] in force on [day], or null.
BookMapping? bookMappingInForce(List<BookMapping> mappings, String issuerSiteId, BookKind kind, DateTime day) =>
    bookMappingHistory(mappings, issuerSiteId, kind.role, qualifier: kind.qualifier)
        .where((m) => !m.effectiveFrom.isAfter(day))
        .firstOrNull;

/// Opens the change of [kind]'s account for [issuerSiteId]; true when a version was saved.
Future<bool> openBookMappingTask(
  BuildContext context,
  WidgetRef ref, {
  required String issuerSiteId,
  required BookKind kind,
  required List<BookAccount> accounts,
  required List<BookMapping> mappings,
}) async {
  final l10n = context.l10n;
  final format = appFormatOf(context);
  final now = ref.read(clockProvider).now();
  final current = bookMappingInForce(mappings, issuerSiteId, kind, now);
  final fitting = [
    for (final a in accounts)
      if (mappingProblem(kind.role, a, issuerSiteId) == null) a,
  ];
  final choice = _Choice(
    account: fitting.where((a) => a.id == current?.accountId).firstOrNull,
    from: DateTime(now.year, now.month, now.day),
  );
  final label = bookKindLabel(l10n, kind.role, kind.qualifier);
  final history = bookMappingHistory(mappings, issuerSiteId, kind.role, qualifier: kind.qualifier);
  String codeOf(String accountId) =>
      accounts.where((a) => a.id == accountId).map((a) => '${a.code} · ${a.name}').firstOrNull ?? '';
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.bookMappingChangeTitle(label),
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('book-mapping-save'),
      validate: () => {
        if (choice.account == null) 'account': l10n.bookMappingNoFitting,
        if (choice.from == null) 'from': l10n.bookMappingFrom,
      },
      onSubmit: () async {
        final account = choice.account!;
        final from = choice.from!;
        final outcome = await ref.read(bookProfileCommandsProvider).saveMapping(
          role: kind.role,
          qualifier: kind.qualifier,
          account: account,
          effectiveFrom: from,
          current: mappings,
        );
        final words = bookSaveWords(l10n, outcome);
        if (words != null) return words;
        ref.invalidate(bookChartProvider);
        if (context.mounted) {
          AppSnack.success(
            context,
            l10n.bookMappingSaved(label, '${account.code} · ${account.name}', format.shortDate(from)),
          );
        }
        return null;
      },
      builder: (context, refresh) => [
        if (fitting.isEmpty)
          Text(l10n.bookMappingNoFitting, key: const ValueKey('book-mapping-none'))
        else
          RadioGroup<String>(
            groupValue: choice.account?.id,
            onChanged: (id) {
              choice.account = fitting.firstWhere((a) => a.id == id);
              refresh();
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final a in fitting)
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
          value: choice.from,
          isRequired: true,
          onChanged: (read) => choice.from = read.date,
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
                  title: Text(l10n.bookMappingHistoryLine(format.shortDate(m.effectiveFrom), codeOf(m.accountId))),
                ),
            ],
          ),
      ],
    ),
  );
}

/// The account and the day chosen in the task.
class _Choice {
  _Choice({required this.account, required this.from});

  BookAccount? account;
  DateTime? from;
}
