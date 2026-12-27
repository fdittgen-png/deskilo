// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines of a file on its page: a choice above them, a hundred at a time, each with what became of it and a way to
// its record.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/list_detail_route.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/edge_fade_scroll.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/take_on_batch.dart';
import '../domain/take_on_failure.dart';
import '../domain/take_on_kind.dart';
import '../domain/take_on_repository.dart';
import '../providers/take_on_lines_provider.dart';
import '../providers/take_on_record_providers.dart';
import 'take_on_problem_text.dart';
import 'take_on_texts.dart';

/// The lines of [batch] as a part of its page's own scroll: the rows are built as they come into view.
class TakeOnLinesList extends ConsumerWidget {
  /// The lines of [batch] in the business [workspaceId].
  const TakeOnLinesList({
    required this.batch,
    required this.workspaceId,
    required this.counts,
    required this.added,
    super.key,
  });

  /// The file.
  final TakeOnBatch batch;

  /// The id of its business.
  final String workspaceId;

  /// Its lines by verdict, as the server said last.
  final TakeOnCounts counts;

  /// Whether everything that could be added is added.
  final bool added;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final file = takeOnLinesProvider((workspaceId: workspaceId, batchId: batch.id));
    final read = ref.watch(file);
    final line = _wordsOf(context, ref);
    void more() => ref.read(file.notifier).more();
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Choice(read: read, counts: counts, added: added, onChosen: ref.read(file.notifier).show),
              if (batch.emptiedAt != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(context.l10n.takeOnValuesGoneNote, key: const ValueKey('take-on-lines-gone')),
              ],
              const SizedBox(height: AppSpacing.sm),
            ],
          ),
        ),
        SliverList.separated(
          itemCount: read.rows.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (_, i) => _Line(read.rows[i], line),
        ),
        SliverToBoxAdapter(
          child: _End(read: read, onMore: more),
        ),
      ],
    );
  }

  /// What the lines are said with.
  _LineWords _wordsOf(BuildContext context, WidgetRef ref) {
    final kind = batch.kind;
    final pageOf = kind == null ? null : ref.watch(takeOnRecordPageProvider(kind));
    // the lines hold the true names of people: while the app is being filmed they stand by their numbers
    final people = kind == TakeOnKind.customers || kind == TakeOnKind.suppliers;
    return _LineWords(
      context.l10n,
      kind: kind,
      named: !people || !ref.watch(recordingPrivacyProvider),
      pageOf: pageOf,
      // a kind this build does not know has no way to anything
      personPageOf: kind == null ? (_) => null : ref.watch(takeOnRemarkPageProvider),
    );
  }
}

/// What a line is said with: the words and the ways to its own record and to whom it resembles.
class _LineWords {
  const _LineWords(
    this.l10n, {
    required this.kind,
    required this.named,
    required this.pageOf,
    required this.personPageOf,
  });

  final AppLocalizations l10n;
  final TakeOnKind? kind;
  final bool named;
  final TakeOnRecordPage? pageOf;
  final TakeOnRemarkPage personPageOf;

  /// What a person knows [row] by: its number in the old system and its name, or the item and the place of stock. Null
  /// for a line without either.
  String? titleOf(TakeOnRow row) {
    final kind = this.kind;
    final parts = [
      if (kind == null) row.key else ...row.keyValues(kind).values,
      if (kind != null && named) row.nameIn(kind),
    ].where((part) => part.isNotEmpty);
    return parts.isEmpty ? null : parts.reduce(l10n.dotPair);
  }

  /// The row of [row] in the person's table and what became of it; a refusal is said below, in a line of its own.
  String stateOf(TakeOnRow row) {
    final place = l10n.takeOnLineRow('${row.line}');
    final result = switch (row.verdict) {
      TakeOnVerdict.accepted => row.recordId == null ? l10n.takeOnLineAddable : l10n.takeOnLineAdded,
      TakeOnVerdict.known => l10n.takeOnLineKnown,
      null => l10n.takeOnLineUnchecked,
      TakeOnVerdict.refused || TakeOnVerdict.unknown => null,
    };
    return result == null ? place : l10n.dotPair(place, result);
  }

  /// Why [row] was refused, or null.
  String? refusalOf(TakeOnRow row) => switch (row) {
    TakeOnRow(:final refusal?) => takeOnReasonText(l10n, refusal),
    TakeOnRow(verdict: TakeOnVerdict.refused) => l10n.takeOnReasonOtherLine,
    _ => null,
  };
}

/// The choice of the lines: one chip each with its number, on one line that scrolls sideways.
class _Choice extends StatefulWidget {
  const _Choice({required this.read, required this.counts, required this.added, required this.onChosen});

  final TakeOnLinesRead read;
  final TakeOnCounts counts;
  final bool added;
  final ValueChanged<TakeOnFilter> onChosen;

  @override
  State<_Choice> createState() => _ChoiceState();
}

class _ChoiceState extends State<_Choice> {
  /// Where each chip is. A key of its own for every one: one key for the chosen chip would take the focus from it.
  final _chips = {for (final filter in TakeOnFilter.values) filter: GlobalKey()};

  @override
  void initState() {
    super.initState();
    _bringIntoView();
  }

  @override
  void didUpdateWidget(_Choice old) {
    super.didUpdateWidget(old);
    if (old.read.filter != widget.read.filter) _bringIntoView();
  }

  /// Scrolls the line of chips until the chosen one is seen whole: the page may open with one that stands past the edge
  /// of a phone. Only that line moves, never the page.
  void _bringIntoView() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    final chip = _chips[widget.read.filter]?.currentContext;
    final box = chip?.findRenderObject();
    if (chip == null || box == null) return;
    unawaited(Scrollable.maybeOf(chip, axis: Axis.horizontal)?.position.ensureVisible(box, alignment: 0.5));
  });

  @override
  Widget build(BuildContext context) {
    final _Choice(:read, :counts, :added, :onChosen) = widget;
    final l10n = context.l10n;
    final number = appFormatOf(context).number;
    String words(TakeOnFilter filter) => switch (filter) {
      TakeOnFilter.all => l10n.sessionRosterAll,
      TakeOnFilter.accepted => added ? l10n.takeOnLinesAdded : l10n.takeOnLinesAddable,
      TakeOnFilter.refused => l10n.mcpUsageRefusals,
      TakeOnFilter.known => l10n.takeOnLinesKnown,
      TakeOnFilter.remarked => l10n.takeOnLinesRemarked,
    };
    return EdgeFadeScroll(
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          for (final filter in TakeOnFilter.values)
            if (read.countOf(filter, counts) ?? 0 case final count when count > 0 || filter == read.filter)
              KeyedSubtree(
                key: _chips[filter],
                child: ChoiceChip(
                  key: ValueKey('take-on-lines-${filter.name}'),
                  label: Text(l10n.valueInParens(words(filter), number(count))),
                  selected: filter == read.filter,
                  showCheckmark: false,
                  onSelected: (_) => onChosen(filter),
                ),
              ),
        ],
      ),
    );
  }
}

/// One line: what it is, where it stands in the person's table, what became of it, and the records it resembles.
class _Line extends StatelessWidget {
  _Line(this.row, this.words) : super(key: ValueKey('take-on-line-${row.line}'));

  final TakeOnRow row;
  final _LineWords words;

  @override
  Widget build(BuildContext context) {
    final open = _wayTo(context, row.recordId);
    final state = words.stateOf(row);
    final title = words.titleOf(row);
    final refusal = words.refusalOf(row);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          key: ValueKey('take-on-open-${row.line}'),
          contentPadding: EdgeInsets.zero,
          title: Text(title ?? state),
          subtitle: title == null && refusal == null
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (title != null) Text(state),
                    if (refusal != null) Text(refusal, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ],
                ),
          trailing: open == null ? null : const Icon(Icons.chevron_right),
          onTap: open,
        ),
        for (final (i, remark) in row.remarks.indexed)
          _Remark(
            place: '${row.line}-$i',
            said: takeOnRemarkText(words.l10n, remark, named: words.named),
            onOpen: switch (words.personPageOf(remark)) {
              final page? => () => openRecordOver(context, page),
              null => null,
            },
          ),
      ],
    );
  }

  /// Opens the record [id] over the page, which stands as it was when the person comes back; null when there is no way.
  VoidCallback? _wayTo(BuildContext context, String? id) {
    final pageOf = words.pageOf;
    return id == null || pageOf == null ? null : () => openRecordOver(context, pageOf(id));
  }
}

/// A note at a line in the words of the forms: how sure it is, and below it who it is. A name alone is a quiet line. It opens
/// the record it names where the person may.
class _Remark extends StatelessWidget {
  const _Remark({required this.place, required this.said, required this.onOpen});

  /// The line and which of its notes it is.
  final String place;
  final ({String? sure, String text}) said;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final (:sure, :text) = said;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (sure != null) Text(sure, style: theme.titleSmall),
        Text(text, style: sure == null ? theme.bodySmall : theme.bodyMedium),
      ],
    );
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: onOpen == null
          ? Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: words,
            )
          : TextButton(
              key: ValueKey('take-on-remark-$place'),
              style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: AlignmentDirectional.centerStart),
              onPressed: onOpen,
              child: words,
            ),
    );
  }
}

/// What stands below the last line: the part on its way, the one that could not be read, or the button for more.
class _End extends StatelessWidget {
  const _End({required this.read, required this.onMore});

  final TakeOnLinesRead read;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return switch (read) {
      TakeOnLinesRead(:final failure?) => ReadFailureBanner(
        error: _causeOf(failure),
        refusal: switch (failure) {
          TakeOnNotAllowed() || TakeOnRefused() => takeOnFailureText(l10n, failure, appFormatOf(context).number),
          _ => null,
        },
        retryKey: const ValueKey('take-on-lines-retry'),
        onRetry: onMore,
      ),
      TakeOnLinesRead(reading: true) => const LinearProgressIndicator(),
      TakeOnLinesRead(more: true) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          key: const ValueKey('take-on-lines-more'),
          onPressed: onMore,
          child: Text(l10n.sessionRowsMore),
        ),
      ),
      _ => const SizedBox.shrink(),
    };
  }

  /// What [failure] came from, by which the banner chooses its words: a lost connection is told from a defect.
  static Object _causeOf(TakeOnFailure failure) => switch (failure) {
    // without a status or a code only what was caught tells what it was
    TakeOnNotReached(:final cause) => (cause.status == null && cause.code == null ? cause.cause : null) ?? cause,
    TakeOnFailed(:final failure) => failure,
    _ => failure,
  };
}
