// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The disposal page of one business: the day, the records due with their ticks, the records to review, and in their
// place what became of a disposal; under them the holds in place. The rows are built as they are scrolled to: a list holds up to two hundred of each.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/date_field.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/kit/bottom_action_bar.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../application/client_record_commands.dart';
import '../../application/client_record_disposal_commands.dart';
import '../../domain/client_record_disposal.dart';
import '../../domain/client_record_holds.dart';
import '../../providers/client_record_disposal_providers.dart';
import '../../providers/client_record_hold_providers.dart';
import 'client_record_disposal_outcome.dart';
import 'client_record_disposal_question.dart';
import 'client_record_disposal_rows.dart';
import 'client_record_hold_facts.dart';
import 'client_record_hold_sheets.dart';
import 'client_record_hold_words.dart';

/// The bar of the disposal page, with its help.
PreferredSizeWidget disposalPageBar(BuildContext context) {
  final title = context.l10n.recordDisposalTitle;
  return pageBar(context, title: title, actions: [HelpDot(title, anchor: HelpAnchor.clientRecordDisposal)]);
}

/// The disposal of the client records of [workspaceId].
class ClientRecordDisposalBody extends ConsumerStatefulWidget {
  const ClientRecordDisposalBody({super.key, required this.workspaceId, required this.timezone, this.onPolicies});

  final String workspaceId;

  /// The business's time zone: every day on the page is one of its clock.
  final String? timezone;

  /// Opens the page where retention policies are set; null for whoever may not set them.
  final VoidCallback? onPolicies;

  @override
  ConsumerState<ClientRecordDisposalBody> createState() => _ClientRecordDisposalBodyState();
}

class _ClientRecordDisposalBodyState extends ConsumerState<ClientRecordDisposalBody> {
  final _scroll = ScrollController();

  /// The later day looked at; null for today, which the server names.
  DateTime? _day;

  /// Today as the last list named it: the first day the field takes.
  DateTime? _today;

  /// What is chosen, each as it stood ([DueRecord.choice]): a record that changed since is no longer among them.
  final _chosen = <String>{};

  /// Why the last sheet closed without doing what it was for: said above the lists, which were read anew.
  HoldRefusal? _notice;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Where the disposal of this business stands.
  ClientRecordDisposalProvider get _disposal => clientRecordDisposalProvider(widget.workspaceId);

  /// Shows the list of [day]; today's when it is null or today itself.
  void _look(DateTime? day) => setState(() => _day = day == _today ? null : day);

  /// Ticks or unticks [records].
  void _choose(Iterable<DueRecord> records, {required bool on}) => setState(() {
    final choices = records.map((r) => r.choice);
    on ? _chosen.addAll(choices) : _chosen.removeAll(choices);
  });

  /// Asks, and disposes of [records] after a yes.
  Future<void> _dispose(List<DueRecord> records) async {
    if (!await confirmRecordDisposal(context, records) || !mounted) return;
    await ref.read(_disposal.notifier).disposeOf(records, saved: _saved);
  }

  /// What a disposal writes, named while the page is there.
  SavedTables get _saved => SavedTables(ref, const ['client_records']);

  /// Leaves the outcome for what is due now.
  void _leave() => ref.read(_disposal.notifier).leave();

  /// Asks once more for the answer that did not come.
  void _askAgain() => unawaited(ref.read(_disposal.notifier).askAgain(saved: _saved));

  /// Opens a sheet about a hold or a policy, and says what closed it when it did nothing.
  Future<void> _inSheet(Future<HoldRefusal?> Function() sheet) async {
    setState(() => _notice = null);
    final refusal = await sheet();
    if (refusal == null || !mounted) return;
    setState(() => _notice = refusal);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// Asks the reason and places a hold on [record], or on the whole business without one.
  void _place(DisposalRecord? record) => unawaited(_inSheet(() => showHoldPlace(
    context,
    widget.workspaceId,
    record: record == null ? null : HeldRecord.of(record),
    timezone: widget.timezone,
  )));

  /// Asks the reason and releases [hold].
  void _release(ClientRecordHold hold) =>
      unawaited(_inSheet(() => showHoldRelease(context, widget.workspaceId, hold, timezone: widget.timezone)));

  /// Shows what keeps [record], and goes on to the release of a hold chosen there.
  Future<void> _why(DisposalRecord record) async {
    final hold = await showWhyHeld(context, widget.workspaceId, record.recordId, timezone: widget.timezone);
    if (hold != null && mounted) _release(hold);
  }

  /// Names the policy of [record].
  void _namePolicy(DisposalRecord record) => unawaited(_inSheet(() => showPolicyNaming(
    context,
    widget.workspaceId,
    record,
    timezone: widget.timezone,
    onPolicies: widget.onPolicies,
  )));

  /// What can be done about keeping [record], given the [holds] read; nothing until they were read.
  List<Widget> _keeping(DisposalRecord record, ClientRecordHoldsShown? holds, {bool review = false}) {
    if (holds == null) return const [];
    final l10n = context.l10n;
    final id = record.recordId;
    return [
      if (review)
        TextButton(
          key: ValueKey('record-policy-name-$id'),
          onPressed: () => _namePolicy(record),
          child: Text(l10n.recordPolicyName),
        ),
      if (record.held)
        TextButton(
          key: ValueKey('record-hold-why-$id'),
          onPressed: () => unawaited(_why(record)),
          child: Text(l10n.recordHoldWhy),
        ),
      // a record the hold on the business keeps can have one of its own, which stays when the other is released
      if (!record.held || (holds.ofBusiness != null && holds.of(id) == null))
        TextButton(
          key: ValueKey('record-hold-place-$id'),
          onPressed: () => _place(record),
          child: Text(l10n.recordHoldPlace),
        ),
    ];
  }

  /// A new stage is read from its start; what was disposed of is no longer chosen.
  void _staged(DisposalStage? before, DisposalStage now) {
    if (now is DisposalSettled) setState(_chosen.clear);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final stage = ref.watch(_disposal);
    ref.listen(_disposal, _staged);
    final AsyncValue<DisposalPreview>? read = switch (stage) {
      DisposalRunning() || DisposalUnanswered() => null,
      DisposalChoosing() || DisposalSettled() =>
        ref.watch(clientRecordDisposalPreviewProvider(widget.workspaceId, _day))
            .shownRead(keep: ref.watch(keepsShownPeopleProvider)),
    };
    final preview = read?.value;
    _today = preview?.today ?? _today;
    final holds = read == null
        ? null
        : ref.watch(clientRecordHoldsProvider(widget.workspaceId))
              .shownRead(keep: ref.watch(keepsShownPeopleProvider));
    final canGo = preview == null || preview.looksAhead ? const <DueRecord>[] : [...preview.due.where((d) => d.choosable)];
    final chosen = [...canGo.where((d) => _chosen.contains(d.choice))];
    final current = read?.isCurrent ?? false;
    final items = [
      ...disposalStageItems(context, stage, timezone: widget.timezone, onAskAgain: _askAgain, onLeave: _leave),
      if (_notice case final refusal?)
        (BuildContext context) => Semantics(
          liveRegion: true,
          child: InlineBanner(
            key: const ValueKey('record-hold-notice'),
            icon: Icons.info_outline,
            severity: InlineBannerSeverity.info,
            text: holdRefusalText(context.l10n, refusal),
          ),
        ),
      if (read != null && holds != null) ..._listItems(read, holds, canGo: canGo, chosen: chosen),
    ];
    return Scaffold(
      appBar: disposalPageBar(context),
      body: ListView.builder(
        key: const ValueKey('record-disposal'),
        controller: _scroll,
        padding: AppSpacing.gutterAll,
        itemCount: items.length,
        itemBuilder: (context, i) => items[i](context),
      ),
      bottomNavigationBar: canGo.isEmpty
          ? null
          : BottomActionBar(
              actions: [
                FilledButton(
                  key: const ValueKey('record-disposal-run'),
                  onPressed: chosen.isEmpty || !current ? null : () => unawaited(_dispose(chosen)),
                  child: Text(context.l10n.recordDisposalRun(chosen.length), textAlign: TextAlign.center),
                ),
              ],
            ),
    );
  }

  /// The day, what failed, the two lists of [read] and the [holds] in place, each part built when it is scrolled to.
  List<WidgetBuilder> _listItems(
    AsyncValue<DisposalPreview> read,
    AsyncValue<ClientRecordHoldsShown> holds, {
    required List<DueRecord> canGo,
    required List<DueRecord> chosen,
  }) {
    final preview = read.value;
    final error = read.error;
    if (error != null && ClientRecordCommands.isClosed(error)) {
      return [(context) => Text(context.l10n.clientRecordsClosed, key: const ValueKey('record-disposal-closed'))];
    }
    return [
      (context) => Text(context.l10n.recordDisposalIntro),
      (context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: AppDateField(
          key: const ValueKey('record-disposal-day'),
          label: context.l10n.recordDisposalDay,
          helper: context.l10n.recordDisposalDayHelper,
          value: _day ?? _today,
          first: _today,
          onChanged: (typed) {
            if (typed.date case final day?) _look(day);
          },
        ),
      ),
      if (error != null)
        (_) => _Failed(
          error: error,
          onRetry: () => ref.invalidate(clientRecordDisposalPreviewProvider(widget.workspaceId, _day)),
          onToday: () => _look(null),
        ),
      if (preview != null) ..._previewItems(preview, holds.value, canGo: canGo, chosen: chosen),
      if (preview == null && error == null) (_) => const LoadingView(),
      ...holdsItems(
        holds,
        heading: Builder(builder: (context) => _Heading(context.l10n.recordHoldsTitle)),
        timezone: widget.timezone,
        onRetry: () => ref.invalidate(clientRecordHoldsProvider(widget.workspaceId)),
        acts: (
          onMore: () => unawaited(ref.read(clientRecordHoldsProvider(widget.workspaceId).notifier).more()),
          onPlace: () => _place(null),
          onRelease: _release,
        ),
      ),
    ];
  }

  /// What is due and what is to review in [preview].
  List<WidgetBuilder> _previewItems(
    DisposalPreview preview,
    ClientRecordHoldsShown? holds, {
    required List<DueRecord> canGo,
    required List<DueRecord> chosen,
  }) {
    final picked = {for (final d in chosen) d.choice};
    return [
      if (preview.looksAhead)
        (context) => InlineBanner(
          key: const ValueKey('record-disposal-ahead'),
          icon: Icons.event_outlined,
          severity: InlineBannerSeverity.info,
          text: context.l10n.recordDisposalAhead(appFormatOf(context).dates(DateShape.date).format(preview.day)),
          actionLabel: context.l10n.recordDisposalToday,
          onAction: () => _look(null),
        ),
      (context) => _Heading(context.l10n.recordDisposalDue(preview.dueTotal)),
      if (preview.due.isEmpty) (context) => Text(context.l10n.recordDisposalDueNone),
      if (preview.dueTotal > preview.due.length)
        (context) => Text(context.l10n.recordDisposalShown(preview.due.length, preview.dueTotal)),
      if (canGo.isNotEmpty)
        (context) => CheckboxListTile(
          key: const ValueKey('record-disposal-all'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(context.l10n.recordDisposalChooseAll(canGo.length)),
          value: chosen.length == canGo.length,
          onChanged: (on) => _choose(canGo, on: on ?? false),
        ),
      for (final due in preview.due)
        (_) => DueRecordRow(
          key: ValueKey('record-disposal-due-${due.record.recordId}'),
          due: due,
          today: preview.today,
          timezone: widget.timezone,
          chosen: preview.looksAhead ? null : picked.contains(due.choice),
          onChosen: preview.looksAhead ? null : (on) => _choose([due], on: on),
          actions: _keeping(due.record, holds),
        ),
      (context) => _Heading(context.l10n.recordDisposalReview(preview.toReviewTotal)),
      (context) => Text(
        preview.toReview.isEmpty ? context.l10n.recordDisposalReviewNone : context.l10n.recordDisposalReviewIntro,
      ),
      if (preview.toReviewTotal > preview.toReview.length)
        (context) => Text(context.l10n.recordDisposalShown(preview.toReview.length, preview.toReviewTotal)),
      for (final review in preview.toReview)
        (_) => ReviewRecordRow(
          key: ValueKey('record-disposal-review-${review.record.recordId}'),
          review: review,
          timezone: widget.timezone,
          actions: _keeping(review.record, holds, review: true),
        ),
    ];
  }
}

/// The heading of a part of the page.
class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.xs),
    child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleMedium)),
  );
}

/// A list that was not read: the day is over by the business's clock, or the failure with its retry.
class _Failed extends StatelessWidget {
  const _Failed({required this.error, required this.onRetry, required this.onToday});

  final Object error;
  final VoidCallback onRetry;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (!ClientRecordDisposalCommands.isDayOver(error)) {
      return ReadFailureBanner(key: const ValueKey('record-disposal-failed'), error: error, onRetry: onRetry);
    }
    return InlineBanner(
      key: const ValueKey('record-disposal-day-over'),
      icon: Icons.event_busy_outlined,
      text: l10n.recordDisposalDayRefused,
      actionLabel: l10n.recordDisposalToday,
      onAction: onToday,
    );
  }
}
