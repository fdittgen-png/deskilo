// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form kit: what every form in DesKilo is built from (see the
// deskilo-forms skill and test/lint/form_patterns_test.dart).
//
// It only gathers what the forms already repeated by hand:
//
//   * [FormGap] / [FormSection] — the vertical rhythm, from the spacing
//     tokens, instead of `SizedBox(height: 12)` written in every sheet;
//   * [AppTextField] — a labelled field with its helper, its error under
//     the field (announced by the platform), its keyboard, its autofill
//     hints and an optional help dot, all from the theme;
//   * [FormControllers] — the text controllers of a form, created on
//     demand and disposed together, instead of N declarations and N
//     `dispose()` lines;
//   * [AppFormSheet] — a modal form sheet with a pinned footer, a saving
//     state and the reason the server or the rules refused, shown above
//     the buttons; the sheet closes only when the submit succeeds.
//
// Validation stays domain-first: the rules live in a pure function that
// says what is wrong (an outcome enum, a set of problems); the form maps
// that to [FieldErrors] — field key → localized words — in
// [AppFormSheet.validate], and each [AppTextField] with that [fieldKey]
// shows its own error under itself.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../looking_around/look_environment.dart';
import '../theme/app_spacing.dart';
import '../trace/guarded.dart' show guardSubmit;
import 'adaptive/long_task_page.dart' show LongTaskLayout;
import 'adaptive/task_surface.dart';
import 'form_error_summary.dart';
import 'form_refusal.dart';
import 'form_submit_keys.dart';

export 'amount_field.dart';
export 'app_text_field.dart';
export 'date_field.dart';
export 'form_controllers.dart';
export 'form_refusal.dart' show FormRemedy;
export 'scoped_form_sheet.dart';

/// Per-field problems: the field's key → the localized sentence shown
/// under it. What [AppFormSheet.validate] returns; empty = valid.
typedef FieldErrors = Map<String, String>;

/// A second way to submit a form: its button beside the primary one, and what it does after the same checks. It answers as
/// the primary action does: null when done, or why not.
typedef FormAlternative = ({String label, Key key, Future<String?> Function() onSubmit});

/// The [FieldErrors] of the enclosing form, for the [AppTextField]s
/// inside it; [onEdit] clears a field's error as soon as it is edited.
class FormErrorsScope extends InheritedWidget {
  const FormErrorsScope({
    super.key,
    required this.errors,
    required this.onEdit,
    this.focusNodeFor,
    required super.child,
  });

  final FieldErrors errors;
  final ValueChanged<String> onEdit;

  /// The focus node of the field under a key, so the form can move the
  /// focus to the first problem (#3286); null where the form does not.
  final FocusNode Function(String key)? focusNodeFor;

  static FormErrorsScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FormErrorsScope>();

  @override
  bool updateShouldNotify(FormErrorsScope oldWidget) =>
      !identical(errors, oldWidget.errors);
}

/// #5228 -- the room an outlined field's floating label takes above the
/// field's own top edge: the label is drawn centred on the top border, half
/// of it outside the field. It grows with the text size.
@visibleForTesting
double floatingLabelRoom(BuildContext context) {
  final theme = Theme.of(context);
  final decoration = theme.inputDecorationTheme;
  final style = decoration.floatingLabelStyle ?? decoration.labelStyle ?? theme.textTheme.bodyLarge;
  final painter = TextPainter(
    text: TextSpan(text: 'Ag', style: style),
    textDirection: Directionality.maybeOf(context) ?? TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final label = painter.height;
  painter.dispose();
  // the floating label is drawn at three quarters of its size; one more
  // pixel for the border it straddles, a hairline so it never touches
  return label * 0.75 / 2 + 1 + AppSpacing.xxs;
}

/// #5228 -- [fields] with a [FormGap] between two neighbours that have no
/// space of their own between them, so a floating label never lands on the
/// helper, counter, error or border of the field above it. For a form that
/// puts its fields into a column of its own.
List<Widget> spacedFields(List<Widget> fields) {
  bool spacing(Widget w) => w is FormGap || w is SizedBox || w is Divider || w is Spacer || w is FormSection;
  return [
    for (var i = 0; i < fields.length; i++) ...[
      if (i > 0 && !spacing(fields[i - 1]) && !spacing(fields[i])) const FormGap(),
      fields[i],
    ],
  ];
}

/// The space between two fields of a form: never less than a floating
/// label needs at the person's text size (#5228).
class FormGap extends StatelessWidget {
  /// Between two fields.
  const FormGap({super.key}) : height = AppSpacing.md;

  /// Between a field and the line that belongs to it (a hint, a toggle).
  const FormGap.small({super.key}) : height = AppSpacing.sm;

  /// Before a new group of fields or the actions.
  const FormGap.large({super.key}) : height = AppSpacing.lg;

  final double height;

  @override
  Widget build(BuildContext context) =>
      SizedBox(height: math.max(height, floatingLabelRoom(context)));
}

/// A titled group of fields, separated from the previous group.
class FormSection extends StatelessWidget {
  const FormSection({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        const FormGap.small(),
        ...spacedFields(children),
      ],
    ),
  );
}

/// A modal form sheet: a title, the fields (scrolling when the keyboard
/// is up), and a footer that stays in view with the cancel and the
/// primary action.
///
/// The sheet's fields sit in a `Form` that is saved before anything is
/// checked, so a field that takes its value on leaving (the master-data
/// lookup) takes it too when the submit is pressed while it has the focus.
///
/// [validate], when given, runs first: the [FieldErrors] it returns are
/// shown under their fields (the first one announced), and nothing is
/// submitted until it returns none. [onSubmit] then does the job and
/// returns null when it is done (the sheet closes with `true`), or the
/// reason it could not — a refusal no single field explains — which the
/// sheet shows above the buttons, staying open. The primary button shows
/// progress while [onSubmit] runs and cannot be pressed twice.
///
/// Open it with [showAppFormSheet].
class AppFormSheet extends StatefulWidget {
  const AppFormSheet({
    super.key,
    required this.title,
    required this.builder,
    required this.submitLabel,
    required this.onSubmit,
    this.validate,
    this.submitKey,
    this.submitWaits = false,
    this.alternatives = const [],
    this.errorKey = const ValueKey('form-sheet-error'),
    this.onDispose,
    this.summary,
    this.pinned,
    this.refusedFields,
    this.remedy,
    this.submitLabelNow,
  });

  final String title;

  /// What a long task's form comes to: drawn after the fields when the
  /// page has no room beside them; never in a sheet, dialog or panel.
  final Widget? summary;

  /// What the form comes to, kept in view just above the buttons while the
  /// fields scroll (a price); built again with the fields.
  final WidgetBuilder? pinned;

  /// The fields. [refresh] rebuilds the sheet after a choice changes what
  /// it shows (a toggle revealing more fields).
  final List<Widget> Function(BuildContext context, VoidCallback refresh)
  builder;

  /// The primary button's words; null: there is nothing to submit, and no button.
  final String? submitLabel;

  /// The primary button stands but waits: what it would do is still being read.
  final bool submitWaits;

  /// Saves: null when it did, else why not; an empty sentence where the fields say it themselves.
  final Future<String?> Function() onSubmit;

  /// The other ways to submit, before the primary button; none: there is only that one.
  final List<FormAlternative> alternatives;

  /// The per-field check, run before [onSubmit]; empty = valid.
  final FieldErrors Function()? validate;

  /// The words of the button while the form holds something that changes what it does; null: [submitLabel].
  final String? Function()? submitLabelNow;

  /// Asked after [onSubmit] answered a refusal: the fields the refusal
  /// names (a server detail that names one). When it names any, they are
  /// shown under their fields like [validate]'s, not above the buttons.
  final FieldErrors Function()? refusedFields;

  /// Asked while a refusal is shown above the buttons: what helps with it; null: its words stand alone.
  final FormRemedy? Function()? remedy;
  final Key? submitKey;
  final Key errorKey;

  /// Called once when the sheet goes away: where its [FormControllers]
  /// are disposed.
  final VoidCallback? onDispose;

  @override
  State<AppFormSheet> createState() => _AppFormSheetState();
}

class _AppFormSheetState extends State<AppFormSheet> {
  bool _saving = false;

  /// The key of the other way to submit that is running: its button then shows the progress. Null: the primary one runs.
  Key? _alternativeRuns;
  String? _problem;
  FieldErrors _fieldErrors = const {};
  final Map<String, FocusNode> _focus = {};

  /// The form the fields register with; saved, never validated, at submit.
  final _form = GlobalKey<FormState>();

  FocusNode _nodeFor(String key) => _focus.putIfAbsent(key, FocusNode.new);

  /// #3286: the focus goes to the first field with a problem.
  void _focusFirstProblem() {
    for (final key in _fieldErrors.keys) {
      final node = _focus[key];
      if (node != null && node.context != null) {
        node.requestFocus();
        return;
      }
    }
  }

  @override
  void dispose() {
    widget.onDispose?.call();
    for (final node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  // content-fit: the most of the room above the keyboard the pinned part takes; more than that scrolls inside it
  static const double _pinnedShare = 0.4;
  // content-fit: the same for a refusal that has no pinned part above it
  static const double _refusalShare = 0.5;

  /// Checks the form and submits it, by the way of [alternative] where one is given.
  Future<void> _submit({FormAlternative? alternative}) async {
    if (_saving || widget.submitWaits || widget.submitLabel == null) return;
    // A value still being typed is taken before the rules read the fields.
    _form.currentState?.save();
    final errors = widget.validate?.call() ?? const <String, String>{};
    if (errors.isNotEmpty) {
      _showFieldErrors(errors);
      return;
    }
    final problem = await _run(alternative?.onSubmit ?? widget.onSubmit, button: alternative?.key);
    if (!mounted) return;
    if (problem == null) {
      TaskSession.maybeOf(context)?.completed();
      Navigator.of(context).pop(true);
      return;
    }
    final refused = widget.refusedFields?.call() ?? const <String, String>{};
    if (refused.isNotEmpty) {
      _saving = false;
      _showFieldErrors(refused);
      return;
    }
    _ended(problem);
  }

  /// Runs what helps with the refusal shown: the refusal goes once it did, or says why it could not.
  Future<void> _help(FormRemedy remedy) async {
    if (_saving) return;
    final problem = await _run(remedy.run, button: remedy.key);
    if (mounted) _ended(problem);
  }

  /// Starts [work], behind the button of the key [button] (null: the primary one); no button works meanwhile.
  Future<String?> _run(Future<String?> Function() work, {Key? button}) {
    setState(() {
      _fieldErrors = const {};
      _saving = true;
      _alternativeRuns = button;
      _problem = null;
    });
    return guardSubmit(context, work, form: widget.title);
  }

  /// The form can be used again and shows [problem], or nothing.
  void _ended(String? problem) => setState(() {
    _saving = false;
    _problem = problem == '' ? null : problem;
  });

  /// Shows [errors] under their fields, focuses the first and announces it.
  void _showFieldErrors(FieldErrors errors) {
    setState(() {
      _problem = null;
      _fieldErrors = errors;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusFirstProblem();
    });
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        errors.values.first,
        Directionality.of(context),
      ),
    );
  }

  void _refresh() {
    TaskSession.maybeOf(context)?.markChanged();
    setState(() {});
  }

  /// What a button that submits shows: its [label], or the progress while it works, which keeps the button's name.
  Widget _submitChild(String label, {required bool runs}) => runs
      ? SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: label),
        )
      : Text(label);

  @override
  Widget build(BuildContext context) =>
      FormSubmitKeys(onSubmit: _submit, child: Form(key: _form, child: _body(context)));

  Widget _body(BuildContext context) {
    final media = MediaQuery.of(context);
    // A long task is a page: its bar names it, its scaffold clears the keyboard.
    final page = LongTaskLayout.maybeOf(context);
    final fills = page != null || TaskFills.of(context);
    // The keyboard when it is up, otherwise the system navigation bar.
    final bottom = page != null ? 0.0 : media.viewInsets.bottom > 0
        ? media.viewInsets.bottom : media.viewPadding.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Column(
        mainAxisSize: fills ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            fit: fills ? FlexFit.tight : FlexFit.loose,
            // Tab walks the fields to the last one, also those below the edge, and only then the buttons
            child: FocusTraversalGroup(child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.xl,
                AppSpacing.xl,
                AppSpacing.md,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (page == null) ...[
                    Text(
                      widget.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const FormGap(),
                  ],
                  FormErrorSummary(
                    count: _fieldErrors.length,
                    onGoToFirst: _focusFirstProblem,
                  ),
                  FormErrorsScope(
                    errors: _fieldErrors,
                    focusNodeFor: _nodeFor,
                    onEdit: (key) => setState(
                      () => _fieldErrors = {..._fieldErrors}..remove(key),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: spacedFields(widget.builder(context, _refresh)),
                    ),
                  ),
                  if (widget.summary case final s? when page?.summaryBeside == false)
                    ...[const FormGap.large(), s],
                ],
              ),
            )),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              0,
              AppSpacing.xl,
              AppSpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.pinned case final pinned?) ...[
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: (media.size.height - media.viewInsets.bottom) * _pinnedShare),
                    child: SingleChildScrollView(child: Builder(builder: pinned)),
                  ),
                  const FormGap(),
                ],
                if (_problem case final problem?) ...[
                  FormRefusal(
                    bannerKey: widget.errorKey,
                    text: problem,
                    maxHeight: (media.size.height - media.viewInsets.bottom) *
                        (widget.pinned == null ? _refusalShare : _pinnedShare),
                    remedy: widget.remedy?.call(),
                    onHelp: _help,
                  ),
                  const FormGap(),
                ],
                const LookOnlyNote(),
                // Side by side while they fit; stacked when they do not.
                OverflowBar(
                  alignment: MainAxisAlignment.end,
                  spacing: AppSpacing.sm,
                  overflowSpacing: AppSpacing.sm,
                  overflowAlignment: OverflowBarAlignment.end,
                  overflowDirection: VerticalDirection.up,
                  children: [
                    TextButton(
                      key: const ValueKey('form-sheet-cancel'),
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).maybePop(false),
                      child: Text(
                        MaterialLocalizations.of(context).cancelButtonLabel,
                      ),
                    ),
                    for (final other in widget.alternatives) FilledButton.tonal(
                      key: other.key,
                      onPressed: _saving || widget.submitWaits ? null : () => _submit(alternative: other),
                      child: _submitChild(other.label, runs: _saving && _alternativeRuns == other.key),
                    ),
                    if (widget.submitLabelNow?.call() ?? widget.submitLabel case final label?) FilledButton(
                      key: widget.submitKey,
                      onPressed: _saving || widget.submitWaits ? null : _submit,
                      child: _submitChild(label, runs: _saving && _alternativeRuns == null),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens an [AppFormSheet] as a standard task (a sheet on a phone, a side
/// panel at the desk, #3608); true when it was submitted successfully.
/// A sheet that reads providers opens with [showScopedFormSheet] (#4910).
Future<bool> showAppFormSheet(BuildContext context, AppFormSheet sheet) async =>
    await showTask<bool>(
      context,
      size: TaskSize.standard,
      builder: (_) => sheet,
    ) ??
    false;
