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

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart' show TextInputFormatter;

import '../theme/app_spacing.dart';
import '../trace/guarded.dart' show guardSubmit;
import 'adaptive/long_task_page.dart' show LongTaskLayout;
import 'adaptive/task_surface.dart';
import 'form_error_summary.dart';
import 'form_submit_keys.dart';
import 'inline_banner.dart';

export 'amount_field.dart';
export 'date_field.dart';
export 'form_controllers.dart';
export 'scoped_form_sheet.dart';

/// Per-field problems: the field's key → the localized sentence shown
/// under it. What [AppFormSheet.validate] returns; empty = valid.
typedef FieldErrors = Map<String, String>;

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

/// The space between two fields of a form.
class FormGap extends StatelessWidget {
  /// Between two fields.
  const FormGap({super.key}) : height = AppSpacing.md;

  /// Between a field and the line that belongs to it (a hint, a toggle).
  const FormGap.small({super.key}) : height = AppSpacing.sm;

  /// Before a new group of fields or the actions.
  const FormGap.large({super.key}) : height = AppSpacing.lg;

  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(height: height);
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
        ...children,
      ],
    ),
  );
}

/// One text field of a form, styled by the theme.
///
/// [error] is shown under the field; without one, a field with a
/// [fieldKey] shows the enclosing form's error for that key
/// ([FormErrorsScope]). [help] (usually a `HelpDot`) sits at the end of
/// the field. E-mail, name, phone and address fields pass [autofillHints].
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.controller,
    required this.label,
    this.fieldKey,
    this.helper,
    this.error,
    this.suffixText,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.maxLines = 1,
    this.maxLength,
    this.obscureText = false,
    this.autofocus = false,
    this.enabled = true,
    this.onChanged,
    this.onSubmitted,
    this.help,
    this.readOnly = false,
    this.onTap,
    this.hint,
    this.prefixIcon,
    this.filled = false,
    this.focusNode,
    this.inputFormatters,
    this.textCapitalization = TextCapitalization.none,
    this.minLines,
    this.counter = true,
  });

  final TextEditingController controller;
  final String label;

  /// The key this field's problems are reported under in [FieldErrors].
  final String? fieldKey;
  final String? helper, error, suffixText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final int? maxLines;
  final int? maxLength;
  final bool obscureText, autofocus, enabled;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final Widget? help;

  /// A field that only opens something (a search that leads to another
  /// screen): it shows [hint] and a [prefixIcon], and [onTap] is the way on.
  final bool readOnly, filled;
  final VoidCallback? onTap;
  final String? hint;
  final Widget? prefixIcon;
  /// For a field a composite control owns (the master-data lookup).
  final FocusNode? focusNode;

  /// What the field lets through (digits only for a count).
  final List<TextInputFormatter>? inputFormatters;

  /// #4648 -- capitals for a code typed in capitals (an IBAN, a BIC).
  final TextCapitalization textCapitalization;

  /// #4662 -- the lines a field starts with when it may grow to [maxLines].
  final int? minLines;

  /// #4662 -- whether a field with a [maxLength] shows its count; false where the cap is a safety net, not a guide.
  final bool counter;

  @override
  Widget build(BuildContext context) {
    final scope = fieldKey == null ? null : FormErrorsScope.maybeOf(context);
    final shown = error ?? scope?.errors[fieldKey];
    return TextField(
      controller: controller,
      readOnly: readOnly,
      onTap: onTap,
      focusNode: focusNode ??
          (fieldKey == null ? null : scope?.focusNodeFor?.call(fieldKey!)),
      enabled: enabled,
      autofocus: autofocus,
      obscureText: obscureText,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      textCapitalization: textCapitalization,
      textInputAction: textInputAction,
      autofillHints: autofillHints,
      maxLines: obscureText ? 1 : maxLines,
      minLines: obscureText ? null : minLines,
      maxLength: maxLength,
      onChanged: (value) {
        if (scope != null && shown != null && error == null) {
          scope.onEdit(fieldKey!);
        }
        onChanged?.call(value);
      },
      onSubmitted: onSubmitted,
      decoration: InputDecoration(
        labelText: label.isEmpty ? null : label,
        hintText: hint,
        hintMaxLines: 2,
        prefixIcon: prefixIcon,
        filled: filled ? true : null,
        helperText: helper,
        helperMaxLines: 3,
        errorText: shown,
        errorMaxLines: 3,
        counterText: counter ? null : '',
        suffixText: suffixText,
        suffixIcon: help,
      ),
    );
  }
}

/// A modal form sheet: a title, the fields (scrolling when the keyboard
/// is up), and a footer that stays in view with the cancel and the
/// primary action.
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
    this.errorKey = const ValueKey('form-sheet-error'),
    this.onDispose,
    this.summary,
    this.refusedFields,
  });

  final String title;

  /// What a long task's form comes to: drawn after the fields when the
  /// page has no room beside them; never in a sheet, dialog or panel.
  final Widget? summary;

  /// The fields. [refresh] rebuilds the sheet after a choice changes what
  /// it shows (a toggle revealing more fields).
  final List<Widget> Function(BuildContext context, VoidCallback refresh)
  builder;
  final String submitLabel;
  final Future<String?> Function() onSubmit;

  /// The per-field check, run before [onSubmit]; empty = valid.
  final FieldErrors Function()? validate;

  /// Asked after [onSubmit] answered a refusal: the fields the refusal
  /// names (a server detail that names one). When it names any, they are
  /// shown under their fields like [validate]'s, not above the buttons.
  final FieldErrors Function()? refusedFields;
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
  String? _problem;
  FieldErrors _fieldErrors = const {};
  final Map<String, FocusNode> _focus = {};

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

  Future<void> _submit() async {
    if (_saving) return;
    final errors = widget.validate?.call() ?? const <String, String>{};
    if (errors.isNotEmpty) {
      _showFieldErrors(errors);
      return;
    }
    setState(() {
      _fieldErrors = const {};
      _saving = true;
      _problem = null;
    });
    final problem = await guardSubmit(context, widget.onSubmit, form: widget.title);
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
    setState(() {
      _saving = false;
      _problem = problem;
    });
  }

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

  @override
  Widget build(BuildContext context) =>
      FormSubmitKeys(onSubmit: _submit, child: _body(context));

  Widget _body(BuildContext context) {
    final media = MediaQuery.of(context);
    // A long task is a page: its bar names it, its scaffold clears the keyboard.
    final page = LongTaskLayout.maybeOf(context);
    // The keyboard when it is up, otherwise the system navigation bar.
    final bottom = page != null ? 0.0 : media.viewInsets.bottom > 0
        ? media.viewInsets.bottom : media.viewPadding.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Column(
        mainAxisSize: page != null ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            fit: page != null ? FlexFit.tight : FlexFit.loose,
            child: SingleChildScrollView(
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
                      children: widget.builder(context, _refresh),
                    ),
                  ),
                  if (widget.summary case final s? when page?.summaryBeside == false)
                    ...[const FormGap.large(), s],
                ],
              ),
            ),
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
                if (_problem != null) ...[
                  InlineBanner(
                    key: widget.errorKey,
                    icon: Icons.error_outline,
                    text: _problem!,
                  ),
                  const FormGap(),
                ],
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
                    FilledButton(
                      key: widget.submitKey,
                      onPressed: _saving ? null : _submit,
                      child: _saving
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(widget.submitLabel),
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
