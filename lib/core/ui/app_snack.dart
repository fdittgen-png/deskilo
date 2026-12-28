// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../motion/motion.dart';
import '../theme/app_spacing.dart';
import '../theme/status_colors.dart';
import '../trace/refusal_action.dart';
import 'adaptive/window_class.dart';
import 'app_durations.dart';
import 'kit/bottom_action_bar.dart' show BottomActionBarInset;
import 'kit/kit_metrics.dart';
import 'me_kit/me_tokens.dart';

/// The colours of a notice, the mark before its message, and its width where
/// it does not take the window's; without one, a notice has the theme's
/// default look.
typedef _Look = ({
  Color background,
  Color foreground,
  Widget? leading,
  double? width,
});

/// Semantic snackbars (#209): every `showSnackBar` call site goes through
/// one of the three variants so outcome severity is visible at a glance.
///
///  - [error]: failures and refusals — `colorScheme.error` background;
///  - [success]: saved/booked/copied confirmations — the
///    [AppStatusColors.success] token (#196) with its on-color;
///  - [info]: neutral notices (occupied-by, closure info) — the theme's
///    default inverse-surface look.
///
/// On a wide window of Me a notice is as wide as a sentence, as everything Me says is.
///
/// All variants float (Material 3 recommendation) and keep the message as
/// a plain [Text] — tests keep asserting on the exact text. State is never
/// conveyed by color alone (spec §11): the message itself carries the
/// outcome; color only reinforces it.
///
/// A notice closes by itself, with one exception: a refusal that carries its
/// way out (`wayOut`) waits until the person follows it, closes it, or the
/// next notice takes its place. A bar that comes in at the end of the page
/// while a notice stands there goes under it: the notice moves up.
abstract final class AppSnack {
  /// The notice of each messenger that waits for the person, so that the next
  /// one replaces it instead of queuing behind it for ever.
  static final _waiting = Expando<Object>();

  /// The notices that have not closed yet, in the order they were raised. A messenger keeps its own notices; here they are
  /// only looked up, because a screen that is taken away with its notice never closes it, and would stay in memory with it.
  static final _open = <WeakReference<_Notice>>[];

  /// The notices of [_open] that are still there.
  static List<_Notice> get _standing => [for (final notice in _open) ?notice.target];

  /// Whether the bars at the end of a page are listened to; from the first
  /// notice on.
  static bool _follows = false;

  /// The width of a notice that is one line of a short sentence, on a wide
  /// window; null where it takes the window's. Above a page's action bar a
  /// notice has a margin, and it takes a margin or a width, never both.
  static double? _narrowOn(BuildContext context) =>
      BottomActionBarInset.height.value <= 0 && WindowClass.of(context).atLeast(WindowClass.medium) ? 400 : null;

  /// The page behind [context], for a notice raised after a wait: the row, the
  /// menu or the sheet that asked may be gone when the answer comes, the page
  /// is not. Take it before the wait and ask it for `mounted` after.
  static BuildContext pageOf(BuildContext context) =>
      Navigator.maybeOf(context, rootNavigator: true)?.context ?? context;

  /// A failure or refusal; [wayOut] is what the person can do about it.
  static void error(
    BuildContext context,
    String text, {
    bool replace = false,
    SnackBarAction? action,
    RefusalAction? wayOut,
  }) {
    final scheme = Theme.of(context).colorScheme;
    _show(
      context,
      text,
      look: (
        background: scheme.error,
        foreground: scheme.onError,
        leading: null,
        width: null,
      ),
      replace: replace,
      actions: [?action],
      wayOut: wayOut,
    );
  }

  /// A saved/booked/copied confirmation. #611 — the check scales in
  /// briefly (finite, settles), marking the success moment; instant
  /// under reduced motion / uiAnimations off.
  static void success(
    BuildContext context,
    String text, {
    bool replace = false,
    /// #1012 — a follow-up the notice offers ("Share" on a saved export).
    SnackBarAction? action,
    /// #3613 — a second follow-up ("Show in folder" before "Open"): a
    /// snackbar has one action slot, so the notice places both itself.
    SnackBarAction? secondaryAction,
    /// On a wide window no wider than a sentence needs, for a page that is
    /// itself under a bar across the window (the Demo).
    bool narrow = false,
  }) {
    final brightness = Theme.of(context).brightness;
    final foreground = AppStatusColors.onSuccessOf(brightness);
    _show(
      context,
      text,
      look: (
        background: AppStatusColors.successOf(brightness),
        foreground: foreground,
        leading: _ScaleInCheck(color: foreground),
        width: narrow ? _narrowOn(context) : null,
      ),
      replace: replace,
      actions: [?secondaryAction, ?action],
    );
  }

  /// A neutral notice — theme default (inverse surface) look; [wayOut] as in
  /// [error], for a refusal that is no failure.
  static void info(
    BuildContext context,
    String text, {
    bool replace = false,
    /// A follow-up the notice offers ("Download again" on a browser
    /// download the page could not confirm).
    SnackBarAction? action,
    RefusalAction? wayOut,
  }) {
    _show(context, text, replace: replace, actions: [?action], wayOut: wayOut);
  }

  /// Takes away what stands on the page of [context] and what still waits
  /// there, when what it says or offers holds no longer.
  static void clear(BuildContext context) =>
      ScaffoldMessenger.maybeOf(context)?.clearSnackBars();

  /// Shows [text] with [actions], in the order they stand, or with [wayOut].
  static void _show(
    BuildContext context,
    String text, {
    _Look? look,
    required bool replace,
    List<SnackBarAction> actions = const [],
    RefusalAction? wayOut,
  }) {
    assert(actions.isEmpty || wayOut == null, 'a way out is the only button of its notice');
    final messenger = ScaffoldMessenger.of(context);
    // `replace` keeps the pre-#209 `clearSnackBars` pattern of rapid-fire
    // sites (seat taps, placement refusals): the newest message wins
    // instead of queuing. A notice that waits for the person would hold the
    // queue for ever, so it gives way to any other.
    if (replace || _waiting[messenger] != null) messenger.clearSnackBars();
    _waiting[messenger] = null;
    // #4849 -- a SnackBar with an action persists by default, and with
    // assistive technology on it never timed out: every notice closes by
    // itself; with a screen reader it stays longer and shows a close. Only a
    // refusal with its way out persists: there is something left to do.
    final assisted = actions.isNotEmpty && MediaQuery.accessibleNavigationOf(context);
    final waits = wayOut != null;
    final said = _content(text, look);
    // what the bar's one slot cannot hold, or cannot wrap, stands with the sentence
    final buttons = waits ? [_button(context, wayOut, look?.foreground)] : [if (actions.length > 1) ...actions];
    final width = look?.width ?? (Theme.of(context).extension<MeTokens>() == null ? null : _narrowOn(context));
    if (!_follows) {
      _follows = true;
      BottomActionBarInset.height.addListener(_rise);
    }
    _raise(
      _Notice(
        messenger,
        waits: waits,
        above: (bar) => SnackBar(
          persist: waits,
          duration: assisted ? AppDurations.assistedNotice : AppDurations.notice,
          showCloseIcon: assisted || waits,
          closeIconColor: waits ? look?.foreground : null,
          behavior: SnackBarBehavior.floating,
          // #4646 -- above a page's action bar, never over the buttons it reports on
          margin: bar > 0 ? EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md + bar) : null,
          width: bar > 0 ? null : width,
          backgroundColor: look?.background,
          action: buttons.isEmpty ? actions.firstOrNull : null,
          content: buttons.isEmpty ? said : _WithButtons(said, buttons),
        ),
      ),
    );
  }

  /// Gives [notice] to its messenger, above the bar that is there now.
  static void _raise(_Notice notice) {
    final bar = BottomActionBarInset.height.value;
    final shown = notice.messenger.showSnackBar(notice.above(bar));
    notice
      ..bar = bar
      ..shown = shown;
    if (!_standing.contains(notice)) _open.add(WeakReference(notice));
    if (notice.waits) _waiting[notice.messenger] = shown;
    unawaited(shown.closed.then((_) {
      if (identical(_waiting[notice.messenger], shown)) _waiting[notice.messenger] = null;
      // raised again meanwhile: it is still open
      if (identical(notice.shown, shown)) _open.removeWhere((held) => identical(held.target, notice));
    }));
  }

  /// A bar has come in, or grown: the notices it would lie under are raised
  /// again above it.
  static void _rise() {
    _open.removeWhere((held) => !(held.target?.messenger.mounted ?? false));
    final bar = BottomActionBarInset.height.value;
    for (final messenger in {for (final n in _standing) if (n.bar < bar) n.messenger}) {
      final again = [for (final n in _standing) if (n.messenger == messenger) n];
      messenger
        ..clearSnackBars()
        ..removeCurrentSnackBar();
      again.forEach(_raise);
    }
  }

  /// The message with what [look] puts before it. The message stays a plain
  /// [Text] — tests assert on the exact text.
  static Widget _content(String text, _Look? look) {
    if (look == null) return Text(text);
    final message = Text(text, style: TextStyle(color: look.foreground));
    final leading = look.leading;
    if (leading == null) return message;
    return Row(children: [leading, const SizedBox(width: 12), Expanded(child: message)]);
  }

  /// The button of [wayOut]. The router is taken now: the notice may outlive
  /// the sheet that raised it, whose context then leads nowhere.
  static SnackBarAction _button(
    BuildContext context,
    RefusalAction wayOut,
    Color? foreground,
  ) {
    final router = GoRouter.maybeOf(context);
    return SnackBarAction(
      key: const ValueKey('snack-way-out'),
      label: wayOut.label,
      textColor: foreground,
      onPressed: () => switch (wayOut) {
        RefusalAction(:final run?) => run(),
        RefusalAction(:final route?) => router?.go(route),
        _ => null,
      },
    );
  }
}

/// A notice from when it is raised until it closes.
class _Notice {
  _Notice(this.messenger, {required this.waits, required this.above});

  final ScaffoldMessengerState messenger;

  /// Whether it stays until the person closes it.
  final bool waits;

  /// The notice as it stands above a bar of this height; 0 without one.
  final SnackBar Function(double bar) above;

  /// The height of the bar it was raised above.
  double bar = 0;
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? shown;
}

/// What a notice says, with its buttons: beside the sentence in a notice across a wide window, under it on a phone and in
/// the narrower notice of the desk. They are part of the content, because the bar itself holds one button only and cannot
/// wrap its long words at a large text size.
class _WithButtons extends StatelessWidget {
  const _WithButtons(this.message, this.buttons);

  final Widget message;
  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) {
      // content-fit: below the width of a dialog long buttons leave the sentence too short a line
      if (room.maxWidth > KitMetrics.taskDialogMaxWidth) return Row(children: [Expanded(child: message), ...buttons]);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          message,
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: OverflowBar(overflowAlignment: OverflowBarAlignment.end, children: buttons),
          ),
        ],
      );
    },
  );
}

/// The success check, scaling in with a slight overshoot (#611). A
/// one-shot [TweenAnimationBuilder]: finite by construction, and with
/// motion off the duration is zero — the icon is simply there.
class _ScaleInCheck extends StatelessWidget {
  const _ScaleInCheck({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: motionDuration(context, MotionTokens.standard),
      curve: Curves.easeOutBack,
      builder: (context, value, child) =>
          Transform.scale(scale: value, child: child),
      child: Icon(Icons.check_circle_outline, color: color, size: 20),
    );
  }
}
