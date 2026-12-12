// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5000 -- the kit's choice controls that save the moment they change (a "publish now" switch, an audience chip): the
// kit variant of `AppSwitchRow` and `AppChoiceChips` for a choice that is not part of a form's submit. Each shows the
// value last saved; a change calls [CommitChoice], which answers null when the value was saved or the sentence that says
// why not. While it saves the control cannot be changed again and shows its progress; a refusal shows under the control
// (announced) and the control shows the value last saved again; a saved change offers Undo, which commits the previous
// value the same way. The task is not marked changed: nothing is left to lose when it closes.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../l10n/context_l10n.dart';
import '../trace/trace_logger.dart';
import 'app_snack.dart';
import 'form_choice_controls.dart' show AppChoice;

/// Saves one chosen value: null when it was saved, else the sentence shown under the control.
typedef CommitChoice<T> = Future<String?> Function(T value);

/// The keys a test or the recorder finds a committing control's parts by.
abstract final class CommitKeys {
  static const busy = ValueKey('kit-commit-busy');
  static const failure = ValueKey('kit-commit-failure');
  static const undo = ValueKey('kit-commit-undo');
}

/// A row with a title and a switch that saves the moment it is changed. [onCommit] null shows the switch disabled.
class AppCommitSwitchRow extends StatefulWidget {
  const AppCommitSwitchRow({
    super.key,
    required this.title,
    required this.value,
    required this.onCommit,
    this.subtitle,
  });

  final String title;
  final String? subtitle;

  /// The value last saved.
  final bool value;
  final CommitChoice<bool>? onCommit;

  @override
  State<AppCommitSwitchRow> createState() => _AppCommitSwitchRowState();
}

class _AppCommitSwitchRowState extends State<AppCommitSwitchRow> with _ImmediateCommit<bool, AppCommitSwitchRow> {
  @override
  bool get saved => widget.value;

  @override
  CommitChoice<bool>? get onCommit => widget.onCommit;

  @override
  Widget build(BuildContext context) => frame(
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(widget.title),
      subtitle: widget.subtitle == null ? null : Text(widget.subtitle!),
      value: shown,
      onChanged: busy || widget.onCommit == null ? null : commit,
    ),
  );
}

/// A labelled row of single-choice chips that saves the moment a chip is chosen; a choice that is not
/// [AppChoice.enabled] cannot be chosen. [onCommit] null shows every chip disabled.
class AppCommitChoiceChips<T> extends StatefulWidget {
  const AppCommitChoiceChips({
    super.key,
    required this.label,
    required this.choices,
    required this.selected,
    required this.onCommit,
  });

  final String label;
  final List<AppChoice<T>> choices;

  /// The value last saved.
  final T selected;
  final CommitChoice<T>? onCommit;

  @override
  State<AppCommitChoiceChips<T>> createState() => _AppCommitChoiceChipsState<T>();
}

class _AppCommitChoiceChipsState<T> extends State<AppCommitChoiceChips<T>>
    with _ImmediateCommit<T, AppCommitChoiceChips<T>> {
  @override
  T get saved => widget.selected;

  @override
  CommitChoice<T>? get onCommit => widget.onCommit;

  @override
  Widget build(BuildContext context) => frame(
    Semantics(
      container: true,
      label: widget.label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(child: Text(widget.label, style: Theme.of(context).textTheme.labelLarge)),
          Wrap(
            spacing: 8,
            children: [
              for (final c in widget.choices)
                ChoiceChip(
                  key: c.key,
                  label: Text(c.label),
                  selected: shown == c.value,
                  onSelected: busy || !c.enabled || widget.onCommit == null ? null : (_) => commit(c.value),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// The commit cycle both controls share: the value shown, the save in flight, the refusal, the undo.
mixin _ImmediateCommit<T, W extends StatefulWidget> on State<W> {
  /// The value the owner says was saved last.
  T get saved;
  CommitChoice<T>? get onCommit;

  late T _last = saved;
  late T _seen = saved;
  T? _pending;
  bool busy = false;
  String? _failure;

  /// While saving, the value being saved; else the value saved last.
  T get shown => busy ? _pending as T : _last;

  @override
  void didUpdateWidget(covariant W oldWidget) {
    super.didUpdateWidget(oldWidget);
    // the owner read a new saved value: it wins unless a save is in flight
    if (saved != _seen && !busy) _last = saved;
    _seen = saved;
  }

  Future<void> commit(T value, {bool undoable = true}) async {
    final save = onCommit;
    if (busy || save == null || value == _last) return;
    final previous = _last;
    final l10n = context.l10n;
    setState(() {
      busy = true;
      _pending = value;
      _failure = null;
    });
    String? refusal;
    try {
      refusal = await save(value);
    } on Object catch (error, st) {
      TraceLogger.instance.warn('ui', 'a choice that saves on change threw instead of refusing', error: error, stackTrace: st);
      refusal = l10n.kitCommitFailed;
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      if (refusal == null) _last = value;
      _failure = refusal;
    });
    if (refusal != null) {
      unawaited(SemanticsService.sendAnnouncement(View.of(context), refusal, Directionality.of(context)));
    } else if (undoable) {
      AppSnack.success(
        context,
        l10n.kitCommitSaved,
        replace: true,
        action: SnackBarAction(
          key: CommitKeys.undo,
          label: l10n.kitCommitUndo,
          onPressed: () {
            if (mounted) unawaited(commit(previous, undoable: false));
          },
        ),
      );
    }
  }

  /// The control with its progress while saving and its refusal under it.
  Widget frame(Widget control) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      control,
      if (busy)
        Semantics(
          liveRegion: true,
          label: context.l10n.kitActionBusy,
          child: const LinearProgressIndicator(key: CommitKeys.busy, minHeight: 2),
        ),
      if (_failure case final failure?)
        Semantics(
          liveRegion: true,
          child: Text(
            failure,
            key: CommitKeys.failure,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
    ],
  );
}
