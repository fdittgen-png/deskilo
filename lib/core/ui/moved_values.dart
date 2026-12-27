// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A form whose save was refused because somebody else changed one of its values: the note under the field says what is
// stored now and what the person saw, and lets them take the one or keep the other. A value the form has no field for is
// named above the form with the same two buttons.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../failure/moved_value.dart';
import '../l10n/context_l10n.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';

/// What a note says: the sentence, and the words of the button that takes the value stored now.
typedef MovedValueWords = ({String sentence, String take});

/// The values of one form that somebody else changed, and what the person decided about each.
class MovedValues extends ChangeNotifier {
  MovedValues({required this.put, required this.again});

  /// Puts the value stored now into its field.
  final void Function(MovedValue value) put;

  /// Saves the form again: the person kept their own and nothing is open any more.
  final VoidCallback again;

  List<MovedValue> _open = const [];
  final _taken = <String>{};
  final _places = <String, _MovedValuePlaceState>{};

  /// The values the person has not decided about.
  List<MovedValue> get open => _open;

  /// By column, the values the person was told of and decided about: the next save counts them as seen.
  final Map<String, Object?> told = {};

  /// The columns whose stored value was taken and not decided about otherwise since.
  Set<String> get taken => Set.unmodifiable(_taken);

  /// The columns whose stored value was taken and that have no field on the screen: the next save leaves them alone.
  Set<String> get left => {for (final column in _taken) if (!_places.containsKey(column)) column};

  /// The values the person was told of, for a save that remembers itself what they saw: they are handed over once.
  Map<String, Object?> handOver() {
    final now = Map.of(told);
    told.clear();
    return now;
  }

  /// The open values the form shows no field for.
  List<MovedValue> get _elsewhere => [for (final v in _open) if (!_places.containsKey(v.column)) v];

  /// A save was refused for [values]: their notes appear, whatever was open before.
  void refused(List<MovedValue> values) {
    _open = List.of(values);
    notifyListeners();
  }

  /// The person takes the stored [value]; everything else they typed stays.
  void take(MovedValue value) {
    put(value);
    _taken.add(value.column);
    _decided(value);
  }

  /// The person keeps their own over the stored [value]; with nothing else open the form is saved again.
  void keep(MovedValue value) {
    _taken.remove(value.column);
    _decided(value);
    if (_open.isEmpty) again();
  }

  /// Closes the note of [value], which counts as seen from now on.
  void _decided(MovedValue value) {
    told
      ..[value.column] = value.now
      ..addAll(value.also);
    _open = [for (final v in _open) if (v.column != value.column) v];
    notifyListeners();
  }
}

/// Gives [values] to the fields of a form ([MovedValuePlace]) and shows above [child] the ones that have none. After a
/// refusal it reads the notes out and moves the focus to the first field that has one.
class MovedValuesScope extends StatefulWidget {
  const MovedValuesScope({super.key, required this.values, required this.words, required this.child});

  final MovedValues values;

  /// The words for one value, in the language and the formats of the form.
  final MovedValueWords Function(MovedValue value) words;
  final Widget child;

  @override
  State<MovedValuesScope> createState() => _MovedValuesScopeState();
}

/// Listens to the values, and answers a new refusal with the announcement and the focus.
class _MovedValuesScopeState extends State<MovedValuesScope> {
  var _known = const <MovedValue>[];

  @override
  void initState() {
    super.initState();
    widget.values.addListener(_changed);
  }

  @override
  void dispose() {
    widget.values.removeListener(_changed);
    super.dispose();
  }

  /// A field for [columns] came to the screen or left it: a note about one of them moves under it, or above the form.
  void _placed(Set<String> columns) {
    if (!widget.values.open.any((v) => columns.contains(v.column))) return;
    // the fields come and go while the form is built or taken down, so the notes follow in the next frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  /// Shows the change; values that were not open before are read out.
  void _changed() {
    final open = widget.values.open;
    final fresh = [for (final v in open) if (!_known.contains(v)) v];
    setState(() => _known = open);
    if (fresh.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final words = [for (final v in fresh) widget.words(v).sentence].join(' ');
      unawaited(SemanticsService.sendAnnouncement(View.of(context), words, Directionality.of(context)));
      final place = fresh.map((v) => widget.values._places[v.column]).nonNulls.firstOrNull;
      place?._enter();
    });
  }

  @override
  Widget build(BuildContext context) {
    final elsewhere = widget.values._elsewhere;
    return _MovedValuesInherited(
      scope: this,
      open: widget.values.open,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (elsewhere.isNotEmpty) ...[
            Text(context.l10n.movedValuesTitle, style: Theme.of(context).textTheme.titleSmall),
            for (final value in elsewhere) _MovedValueNote(scope: this, value: value),
          ],
          widget.child,
        ],
      ),
    );
  }
}

/// Hands the open values down to the places of the form.
class _MovedValuesInherited extends InheritedWidget {
  const _MovedValuesInherited({required this.scope, required this.open, required super.child});

  final _MovedValuesScopeState scope;
  final List<MovedValue> open;

  @override
  bool updateShouldNotify(_MovedValuesInherited old) => old.open != open || old.scope != scope;
}

/// The field, or the group of fields, that holds [columns]: the notes about them stand under [child]. Outside of a
/// [MovedValuesScope] it is [child] alone.
class MovedValuePlace extends StatefulWidget {
  const MovedValuePlace({super.key, required this.columns, required this.child});

  final Set<String> columns;
  final Widget child;

  @override
  State<MovedValuePlace> createState() => _MovedValuePlaceState();
}

/// Tells the values that these columns have a field while it is on the screen.
class _MovedValuePlaceState extends State<MovedValuePlace> {
  final _focus = FocusNode(debugLabel: 'moved value', canRequestFocus: false, skipTraversal: true);
  MovedValues? _values;
  _MovedValuesScopeState? _scope;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = context.dependOnInheritedWidgetOfExactType<_MovedValuesInherited>()?.scope;
    final values = scope?.widget.values;
    if (values == _values) return;
    _leave();
    _values = values;
    _scope = scope;
    for (final column in widget.columns) {
      values?._places[column] = this;
    }
    scope?._placed(widget.columns);
  }

  @override
  void dispose() {
    _leave();
    _focus.dispose();
    super.dispose();
  }

  /// Takes these columns out of the values that have a field.
  void _leave() {
    _values?._places.removeWhere((_, place) => identical(place, this));
    _scope?._placed(widget.columns);
  }

  /// Moves the focus to the field and brings it into view.
  void _enter() {
    _focus.descendants.where((n) => n.canRequestFocus && !n.skipTraversal).firstOrNull?.requestFocus();
    unawaited(Scrollable.ensureVisible(context, alignment: 0.2));
  }

  @override
  Widget build(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_MovedValuesInherited>();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Focus(focusNode: _focus, child: widget.child),
        if (scope != null)
          for (final value in scope.open)
            if (widget.columns.contains(value.column)) _MovedValueNote(scope: scope.scope, value: value),
      ],
    );
  }
}

/// The sentence about one value and its two buttons.
class _MovedValueNote extends StatelessWidget {
  const _MovedValueNote({required this.scope, required this.value});

  final _MovedValuesScopeState scope;
  final MovedValue value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final words = scope.widget.words(value);
    final values = scope.widget.values;
    final style = TextButton.styleFrom(foregroundColor: colors.onSecondaryContainer);
    return Container(
      key: ValueKey('moved-${value.column}'),
      margin: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.sm),
      decoration: BoxDecoration(color: colors.secondaryContainer, borderRadius: AppRadius.mdAll),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(words.sentence, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: colors.onSecondaryContainer)),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              TextButton(
                key: ValueKey('moved-take-${value.column}'),
                style: style,
                onPressed: () => values.take(value),
                child: Text(words.take),
              ),
              TextButton(
                key: ValueKey('moved-keep-${value.column}'),
                style: style,
                onPressed: () => values.keep(value),
                child: Text(context.l10n.movedValueKeep),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
