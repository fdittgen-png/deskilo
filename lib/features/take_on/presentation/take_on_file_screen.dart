// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of one file (Routes.takeOnFile): it checks the file as soon as it opens, adds its records or takes them back
// when the person says so, tells where the file stands, and shows its lines.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/kit/bar_title.dart';
import '../../../core/ui/kit/kit_action_button.dart';
import '../../../core/ui/kit/kit_card.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/take_on_run.dart';
import '../domain/take_on_batch.dart';
import '../domain/take_on_kind.dart';
import '../providers/take_on_providers.dart';
import '../providers/take_on_record_providers.dart';
import 'take_on_bring.dart';
import 'take_on_file_standing.dart';
import 'take_on_in_use_list.dart';
import 'take_on_keep_file.dart';
import 'take_on_lines.dart';
import 'take_on_take_back.dart';
import 'take_on_texts.dart';

/// The page of one file a business brought.
class TakeOnFileScreen extends ConsumerWidget {
  /// The page of the file [fileId], or [missing] when the open business has no such file for this person.
  const TakeOnFileScreen({required this.fileId, required this.missing, super.key});

  /// The id of the file on the server.
  final String fileId;

  /// The app's page for an address that leads nowhere.
  final Widget missing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider.select((w) => w.value?.id));
    final files = workspaceId == null ? null : takeOnBatchesProvider(workspaceId);
    final read = files == null ? const AsyncLoading<List<TakeOnBatch>>() : ref.watch(files);
    final file = read.value?.where((b) => b.id == fileId).firstOrNull;
    // a list that is being read again may be the one from before the file was handed over
    if (file == null && read is AsyncData && !read.isLoading) return missing;
    final title = l10n.featureDataTakeOnTitle;
    return Scaffold(
      appBar: titledPageBar(
        context,
        title: BarTitle(title, whenCut: l10n.takeOnTitleShort),
        actions: [
          HelpDot(title, anchor: MoneyHelpAnchor.moneyFromFile),
          if (file != null) TakeOnFileMenu(batch: file, workspaceId: workspaceId!),
        ],
      ),
      body: AsyncReadBody<TakeOnBatch>(
        value: file == null && read is! AsyncError
            ? const AsyncLoading()
            : read.whenData((batches) => batches.where((b) => b.id == fileId).first),
        onRetry: () => ref.invalidate(takeOnBatchesProvider),
        data: (batch) => _File(key: ValueKey(batch.id), batch: batch, workspaceId: workspaceId!),
      ),
    );
  }
}

/// One file: its name, its kind and its day, the card that says where it stands, and its lines.
class _File extends ConsumerStatefulWidget {
  const _File({required this.batch, required this.workspaceId, super.key});

  final TakeOnBatch batch;
  final String workspaceId;

  @override
  ConsumerState<_File> createState() => _FileState();
}

class _FileState extends ConsumerState<_File> {
  NotifierProvider<TakeOnRunner, TakeOnProgress?> get _run =>
      takeOnRunProvider((workspaceId: widget.workspaceId, batchId: widget.batch.id));

  /// Whether the lines are shown: from the end of the first check on, and then as long as the page is there.
  bool _lines = false;

  /// The day the file was taken back, once this page saw it.
  DateTime? _backAt;

  /// The top of the page: the name of the file and its card.
  final _card = GlobalKey();

  @override
  void initState() {
    super.initState();
    // a run that is still on its way since the page was left goes on as it is: a second one would ask beside it
    if (widget.batch.state == TakeOnState.unknown || ref.read(_run) != null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_step((run) => run.open(widget.batch)));
    });
  }

  /// Runs [step], also when the page is left meanwhile, and then reads the list of files again and [tables] with it.
  Future<void> _step(Future<void> Function(TakeOnRunner run) step, {List<String> tables = const []}) async {
    final saves = SavedTables(ref, ['take_on_batches', ...tables]);
    await step(ref.read(_run.notifier));
    await saves.refresh();
  }

  /// Adds the records; the lists of the app that show such records are read again.
  Future<void> _add() => _step((run) => run.add(), tables: takeOnTablesOf(widget.batch.kind));

  /// Goes on where it stopped. Adding and taking back go on by themselves only here: the person has said so before.
  Future<void> _goOn() {
    final now = ref.read(_run);
    if (now?.step == TakeOnStep.takingBack) return takeFileBack(ref, widget.batch, widget.workspaceId);
    return now?.step == TakeOnStep.adding && (now?.standing?.toWrite ?? 0) > 0 ? _add() : _step((run) => run.check());
  }

  /// Follows the way back: the menu begins it wherever the page is scrolled to, so the page goes to its top, and the day
  /// it ends is kept, for the server does not tell it.
  void _onProgress(TakeOnProgress? before, TakeOnProgress? now) {
    if (now?.step == TakeOnStep.takingBack && before?.step != TakeOnStep.takingBack) {
      if (_card.currentContext case final card?) Scrollable.maybeOf(card)?.position.jumpTo(0);
    }
    if (now?.step == TakeOnStep.takenBack && before?.step == TakeOnStep.takingBack) {
      _backAt = ref.read(realClockProvider).now();
    }
  }

  /// Goes on with the file [id], which was chosen again. The same file goes on here; another one that was chosen instead
  /// has its own page.
  Future<void> _broughtAgain(String id) async {
    final files = takeOnBatchesProvider(widget.workspaceId);
    if (id != widget.batch.id) return context.pushReplacement(Routes.takeOnFile(id));
    final batches = await ref.read(files.future);
    final again = batches.where((b) => b.id == id).firstOrNull;
    if (again != null && mounted) await _step((run) => run.open(again));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final format = appFormatOf(context);
    final batch = widget.batch;
    final kind = switch (batch.kind) {
      final known? => takeOnKindText(l10n, known),
      null => l10n.takeOnKindUnknown,
    };
    ref.listen<TakeOnProgress?>(_run, _onProgress);
    final progress = ref.watch(_run);
    final standing = TakeOnFileStanding.of(
      l10n,
      batch,
      progress ?? TakeOnProgress.first(batch),
      format.number,
      backOn: _backAt == null ? null : format.date(_backAt!),
    );
    // a file in a state this build does not know is never checked, but its lines can be read
    _lines = _lines || batch.state == TakeOnState.unknown || (progress != null && !progress.working);
    final now = progress?.standing ?? TakeOnStanding.ofBatch(batch);
    final keep = _keep(now, progress);
    return CustomScrollView(
      key: const ValueKey('take-on-file-page'),
      slivers: [
        SliverPadding(
          padding: AppSpacing.gutterAll,
          sliver: SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  key: _card,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(header: true, child: Text(batch.fileName, style: theme.textTheme.titleLarge)),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      l10n.commaPair(kind, format.date(batch.broughtAt)),
                      style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    if (standing.next == TakeOnNext.chooseAgain && batch.kind != null)
                      TakeOnBringZone(
                        kind: batch.kind!,
                        workspaceId: widget.workspaceId,
                        onHandedOver: _broughtAgain,
                        builder: (ways) =>
                            _Standing(standing, action: _action(standing.next, choose: ways.choose), keep: keep),
                      )
                    else
                      _Standing(standing, action: _action(standing.next), keep: keep),
                    const SizedBox(height: AppSpacing.lg),
                  ],
                ),
              ),
              if ((progress?.inUse, batch.kind) case (final inUse?, final kind?))
                TakeOnInUseList(
                  inUse: inUse,
                  kind: kind,
                  workspaceId: widget.workspaceId,
                  halfway: progress?.step == TakeOnStep.takingBack,
                ),
              if (_lines)
                TakeOnLinesList(
                  batch: batch,
                  workspaceId: widget.workspaceId,
                  counts: now.counts,
                  // while a file goes back, what is left of it still stands in the business
                  added:
                      progress?.step == TakeOnStep.takingBack ||
                      (now.state == TakeOnState.applied && now.toWrite == 0),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// The buttons for the files to keep, or null while there is none: the refused lines once every line has its verdict
  /// or checking stopped, the numbers once everything is added. A movement of stock has no number.
  Widget? _keep(TakeOnStanding now, TakeOnProgress? progress) {
    final kind = widget.batch.kind;
    if (kind == null || !_lines) return null;
    final checking = (progress?.working ?? false) && now.left > 0;
    final refused = now.counts.refused > 0 && !checking;
    final numbers =
        kind != TakeOnKind.stock &&
        progress?.step == TakeOnStep.added &&
        (now.written ?? now.counts.accepted) + now.counts.known > 0;
    if (!refused && !numbers) return null;
    return TakeOnKeepButtons(
      batch: widget.batch,
      kind: kind,
      workspaceId: widget.workspaceId,
      refused: refused,
      numbers: numbers,
    );
  }

  /// The button for what is [next], or null when there is nothing to do; [choose] chooses the file again.
  Widget? _action(TakeOnNext? next, {Future<void> Function()? choose}) {
    final l10n = context.l10n;
    final kind = widget.batch.kind;
    final waiting = ref.read(_run)?.standing?.toWrite ?? TakeOnStanding.ofBatch(widget.batch).toWrite;
    return switch (next) {
      TakeOnNext.goOn => KitActionButton(
        key: const ValueKey('take-on-go-on'),
        label: l10n.takeOnGoOn,
        onPressed: _goOn,
      ),
      TakeOnNext.add => KitActionButton(
        key: const ValueKey('take-on-add'),
        label: l10n.takeOnAdd(kind?.wire ?? 'other', waiting, appFormatOf(context).number(waiting)),
        onPressed: _add,
      ),
      TakeOnNext.chooseAgain when kind != null => KitActionButton(
        key: const ValueKey('take-on-choose-again'),
        label: l10n.takeOnChooseAgain,
        // the button waits for the person, in the picker and in the task
        showProgress: false,
        onPressed: choose,
      ),
      TakeOnNext.show when kind != null => KitActionButton(
        key: const ValueKey('take-on-show'),
        label: l10n.takeOnShow(kind.wire),
        showProgress: false,
        onPressed: () async => unawaited(context.push(_recordsOf(kind))),
      ),
      _ => null,
    };
  }
}

/// The card on top of the page: where the file stands, a bar while a step runs, the button for what comes next, and the
/// files to keep.
class _Standing extends StatelessWidget {
  const _Standing(this.standing, {this.action, this.keep});

  final TakeOnFileStanding standing;
  final Widget? action;
  final Widget? keep;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return KitCard(
      child: Column(
        key: const ValueKey('take-on-standing'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // while a step runs its count changes with every call: only where it ends is read out
          Semantics(
            liveRegion: standing.part == null,
            child: Text(standing.headline, style: theme.textTheme.titleMedium),
          ),
          if (standing.note case final note?) ...[const SizedBox(height: AppSpacing.xs), Text(note)],
          if (standing.unpriced case final unpriced?) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(unpriced, key: const ValueKey('take-on-not-for-sale')),
          ],
          if (standing.part case final part?) ...[
            const SizedBox(height: AppSpacing.md),
            LinearProgressIndicator(value: part, semanticsLabel: standing.headline),
          ],
          if (action case final action?) ...[const SizedBox(height: AppSpacing.md), action],
          if (keep case final keep?) ...[const SizedBox(height: AppSpacing.md), keep],
        ],
      ),
    );
  }
}

/// The page where the records of [kind] are.
String _recordsOf(TakeOnKind kind) => switch (kind) {
  TakeOnKind.customers => Routes.moneyCustomers,
  TakeOnKind.suppliers => Routes.moneySuppliers,
  TakeOnKind.items => Routes.stockItems,
  TakeOnKind.stock => Routes.stock,
};
