// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is in the way of taking a file back: the records something else in the business needs, each with a way to it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/list_detail_route.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/take_on_batch.dart';
import '../domain/take_on_in_use.dart';
import '../domain/take_on_kind.dart';
import '../providers/take_on_record_providers.dart';

/// The records of a file that are in use, as a part of its page's own scroll: a sentence with their number, the first
/// ones by their row in the person's table, and what to do.
class TakeOnInUseList extends ConsumerWidget {
  /// What is in the way of a file of [kind] in the business [workspaceId].
  const TakeOnInUseList({
    required this.inUse,
    required this.kind,
    required this.workspaceId,
    required this.halfway,
    super.key,
  });

  /// The records.
  final TakeOnInUse inUse;

  /// What the lines of the file are.
  final TakeOnKind kind;

  /// The id of the business.
  final String workspaceId;

  /// Whether some of the file is back already: otherwise nothing has changed, and the sentence says so.
  final bool halfway;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final number = appFormatOf(context).number;
    final TakeOnInUse(:count, :records) = inUse;
    final pageOf = ref.watch(takeOnRecordPageProvider(kind));
    final names = ref.watch(takeOnRecordsProvider((workspaceId: workspaceId, kind: kind, numbered: false))).value;
    final said = halfway ? l10n.takeOnInUseStopped : l10n.takeOnInUseNothing;
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Semantics(
            key: const ValueKey('take-on-in-use'),
            header: true,
            liveRegion: true,
            child: Text(said(kind.wire, count, number(count)), style: Theme.of(context).textTheme.titleMedium),
          ),
        ),
        SliverList.separated(
          itemCount: records.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, i) => _Used(
            records[i],
            title: [
              ...takeOnKeyValues(kind, records[i].key).values,
              if (names?[records[i].recordId]?.name case final name? when name.isNotEmpty) name,
            ].reduce(l10n.dotPair),
            onOpen: pageOf == null ? null : () => openRecordOver(context, pageOf(records[i].recordId)),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.sm,
              children: [
                if (count > records.length) Text(l10n.takeOnInUseFirst(number(records.length), number(count))),
                Text(l10n.takeOnInUseAdvice),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// One record in use: what it is, its row in the person's table and what uses it. It opens the record.
class _Used extends StatelessWidget {
  _Used(this.record, {required this.title, required this.onOpen})
    : super(key: ValueKey('take-on-in-use-${record.line}'));

  final TakeOnUsedRecord record;
  final String title;

  /// Opens the record, or null when the person may not see it.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListTile(
      key: ValueKey('take-on-in-use-open-${record.line}'),
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: Text(l10n.dotPair(l10n.takeOnLineRow('${record.line}'), _usesOf(l10n))),
      trailing: onOpen == null ? null : const Icon(Icons.chevron_right),
      onTap: onOpen,
    );
  }

  /// What uses it, in the order of the enum; two uses with the same sentence are said once.
  String _usesOf(AppLocalizations l10n) => {
    for (final use in TakeOnUse.values)
      if (record.usedBy.contains(use)) l10n.takeOnUsedBy(use.name),
  }.reduce(l10n.commaPair);
}
