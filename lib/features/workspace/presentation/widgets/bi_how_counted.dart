// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the figures on the analysis page are counted, said once for the whole page and closed until the reader asks: a
// sentence several figures share stands there once, one that belongs to a single figure stands under its name.
import 'package:flutter/foundation.dart' show listEquals, mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/loading_view.dart';
import '../../domain/bi_modules.dart';
import '../../domain/bi_query.dart';
import '../../domain/bi_result.dart';
import '../../providers/bi_providers.dart';
import 'bi_module_section.dart';
import 'bi_notes.dart';

/// "How this is counted" of the [modules] the page shows for [query]. It follows the figures its cards read and asks the
/// server nothing of its own.
class BiHowCounted extends ConsumerStatefulWidget {
  const BiHowCounted({super.key, required this.workspaceId, required this.modules, required this.query, this.filters = const {}});

  final String workspaceId;
  final List<BiModule> modules;

  /// What the card of a figure is narrowed to, by the id of the figure.
  final Map<String, BiFigureFilter> filters;
  final BiQueryContext query;

  @override
  ConsumerState<BiHowCounted> createState() => _BiHowCountedState();
}

class _BiHowCountedState extends ConsumerState<BiHowCounted> {
  /// Held here and not by the sentences: they come and go while the page reads, the choice of the reader stays.
  bool _open = false;

  /// What each figure's read said last, by the figure's id; a figure not in it is still to be read.
  final _reads = <String, AsyncValue<BiResult>>{};
  final _following = <ProviderSubscription<AsyncValue<BiResult>>>[];

  @override
  void initState() {
    super.initState();
    _afterFrame(_follow);
  }

  @override
  void didUpdateWidget(BiHowCounted old) {
    super.didUpdateWidget(old);
    final same = old.workspaceId == widget.workspaceId &&
        old.query == widget.query &&
        mapEquals(old.filters, widget.filters) &&
        listEquals([for (final m in old.modules) m.id], [for (final m in widget.modules) m.id]);
    if (!same) _afterFrame(_follow);
  }

  /// Runs [act] once the frame in progress is done, if the section is still there. The cards and this section read the
  /// same figures: reading or answering one of them while the other builds would ask it to build again in mid-build.
  void _afterFrame(VoidCallback act) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) act();
  });

  /// Follows the figures of the page as it stands now, in place of those before.
  void _follow() {
    for (final before in _following) {
      before.close();
    }
    _following.clear();
    setState(_reads.clear);
    for (final module in widget.modules) {
      if (module.unsupported(widget.query).isNotEmpty) continue;
      final id = module.id;
      _following.add(
        ref.listenManual(
          biModuleResultProvider(widget.workspaceId, id, widget.query.narrowedTo(widget.filters[id])),
          (_, read) => _heard(id, read),
          fireImmediately: true,
        ),
      );
    }
  }

  /// Keeps [read] as the last word on the figure [id], and shows it.
  void _heard(String id, AsyncValue<BiResult> read) {
    _reads[id] = read;
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      _afterFrame(() => setState(() {}));
    } else {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    var reading = false;
    final said = <(String, List<String>)>[];
    for (final module in widget.modules) {
      final view = biModuleViews[module.id];
      if (view == null || module.unsupported(widget.query).isNotEmpty) continue;
      final read = _reads[module.id];
      if (read?.settled case final result?) {
        said.add((view.title(l10n), biNotesOf(view, result, l10n, format).counted));
      } else if (read == null || read.isLoading) {
        reading = true;
      }
    }
    // Every card refused or failed: there is no figure to explain.
    if (!reading && said.every((s) => s.$2.isEmpty)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Toggle(open: _open, turn: () => setState(() => _open = !_open)),
          if (_open) _Lines(said: said),
          if (_open && reading) const LoadingView(),
        ],
      ),
    );
  }
}

/// The section's button: it names the section and says whether it is open.
class _Toggle extends StatelessWidget {
  const _Toggle({required this.open, required this.turn});

  final bool open;

  /// Opens the closed section and closes the open one.
  final VoidCallback turn;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      expanded: open,
      child: InkWell(
        key: const ValueKey('bi-how-counted'),
        onTap: turn,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
          child: Row(
            children: [
              Expanded(child: Text(context.l10n.biHowCounted, style: Theme.of(context).textTheme.titleMedium)),
              Icon(open ? Icons.expand_less : Icons.expand_more),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The sentences of the figures in [said] (name, sentences): the shared ones first, then each figure's own.
class _Lines extends StatelessWidget {
  const _Lines({required this.said});

  final List<(String, List<String>)> said;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    // the figures each sentence belongs to, in the order of the page
    final figuresOf = <String, Set<String>>{};
    for (final (name, lines) in said) {
      for (final line in lines) {
        (figuresOf[line] ??= {}).add(name);
      }
    }
    final own = <String, List<String>>{};
    for (final MapEntry(key: line, value: names) in figuresOf.entries) {
      if (names.length == 1) (own[names.single] ??= []).add(line);
    }
    Widget sentence(String line) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Text(line, style: theme.bodySmall),
    );
    return Column(
      key: const ValueKey('bi-how-counted-lines'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final MapEntry(key: line, value: names) in figuresOf.entries)
          if (names.length > 1) sentence(line),
        for (final MapEntry(key: name, value: lines) in own.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.xs),
            child: Semantics(header: true, child: Text(name, style: theme.titleSmall)),
          ),
          for (final line in lines) sentence(line),
        ],
      ],
    );
  }
}
