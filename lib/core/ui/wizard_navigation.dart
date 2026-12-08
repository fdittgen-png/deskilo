// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/context_l10n.dart';
import '../shortcuts/app_shortcuts.dart';
import 'open_modal.dart';

/// Connects the existing router's exit callback to the mounted flow.
class WizardNavigationController {
  Future<bool> Function()? _onExit;
  bool completed = false;
  Future<bool> requestExit() async => completed || await (_onExit?.call() ?? Future.value(true));
}

/// Delegates step navigation to the flow; only abandoning a draft asks first.
class WizardNavigation extends StatefulWidget {
  const WizardNavigation({super.key, required this.busy,
    required this.hasDraft, required this.discardMessage,
    required this.builder, this.onStepBack, this.controller,
    this.draftNow, this.leaveTitle, this.leaveLabel});
  final WizardNavigationController? controller;
  final bool busy;
  final bool hasDraft;
  final String discardMessage;

  /// #3629 — whether there is a draft at the moment of leaving, when it is
  /// kept outside this widget's build (an autosaved draft); else [hasDraft].
  final bool Function()? draftNow;

  /// #3629 — the question and the leaving button, when leaving keeps the
  /// draft rather than discarding it; else the discard words.
  final String? leaveTitle;
  final String? leaveLabel;
  final VoidCallback? onStepBack;
  final Widget Function(VoidCallback back) builder;

  @override
  State<WizardNavigation> createState() => _WizardNavigationState();
}

class _WizardNavigationState extends State<WizardNavigation> {
  bool _asking = false;
  bool _leaving = false;
  void _detach(WizardNavigationController? controller) {
    if (controller?._onExit == _allowExit) controller?._onExit = null;
  }
  @override
  void initState() { super.initState(); _attach(); }
  void _attach() { widget.controller?..completed = false.._onExit = _allowExit; }
  @override
  void didUpdateWidget(WizardNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _detach(oldWidget.controller); _attach();
    }
  }
  @override
  void dispose() { _detach(widget.controller); super.dispose(); }


  Future<void> _back() async {
    final navigator = Navigator.of(context);
    if (!navigator.canPop() && widget.onStepBack == null) return;
    if (await _allowExit() && mounted) navigator.pop();
  }

  Future<bool> _allowExit() async {
    if (_leaving || widget.controller?.completed == true) return true;
    if (widget.busy || _asking) return false;
    if (widget.onStepBack != null) { widget.onStepBack!(); return false; }
    if (!(widget.draftNow?.call() ?? widget.hasDraft)) { _leaving = true; return true; }
    _asking = true;
    final l10n = context.l10n;
    final leave = await showAppDialog<bool>(context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(widget.leaveTitle ?? l10n.reportDesignerDiscardTitle),
        content: Text(widget.discardMessage),
        actions: [
          TextButton(key: const ValueKey('wizard-keep-draft'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.reportDesignerKeepEditing)),
          TextButton(key: const ValueKey('wizard-discard-draft'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(widget.leaveLabel ?? l10n.reportDesignerDiscard)),
        ],
      ));
    _asking = false;
    return _leaving = mounted && leave == true;
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: !widget.busy && widget.onStepBack == null && !widget.hasDraft,
    onPopInvokedWithResult: (didPop, _) { if (!didPop) unawaited(_back()); },
    // #3610 — the registry's close key.
    child: CallbackShortcuts(
      bindings: shortcutBindings({AppShortcutId.close: _back}),
      child: widget.builder(_back)),
  );
}
