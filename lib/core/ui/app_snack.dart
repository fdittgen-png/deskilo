// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../motion/motion.dart';
import '../navigation/page_left.dart';
import '../theme/app_spacing.dart';
import '../theme/status_colors.dart';
import '../trace/refusal_action.dart';
import 'adaptive/window_class.dart';
import 'app_durations.dart';
import 'kit/bottom_action_bar.dart' show BottomActionBarInset;
import 'kit/kit_metrics.dart';
import 'me_kit/me_tokens.dart';
import 'open_modal.dart';

/// The button of a notice that takes back what was done. Its notice stays when the page is left or covered: the way back
/// must not go before its time.
class UndoAction extends SnackBarAction {
  const UndoAction({super.key, super.textColor, required super.label, required super.onPressed});
}

/// The colours of a notice, the mark before its message, and its width where
/// it does not take the window's, and a small line under the message; without one, a notice has the theme's
/// default look.
typedef _Look = ({
  Color background,
  Color foreground,
  Widget? leading,
  double? width,
  String? detail,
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
/// next notice takes its place. A notice belongs to its page: it goes when the
/// person opens another, and when a dialog or a sheet opens over the page, whose
/// buttons it would cover. A failure stays there until it was read: a dialog may open by itself right
/// after it. One that offers an [UndoAction] stays in both cases, and a refusal with its
/// way out goes with its page only if it says so (`ofPage`).
/// A bar that comes in at the end of the page while a notice stands there goes under it: the notice moves up.
abstract final class AppSnack {
  /// The notice of each messenger that waits for the person, so that the next
  /// one replaces it instead of queuing behind it for ever.
  static final _waiting = Expando<Object>();

  /// The space around a message with a small line under it. The line takes what a notice otherwise leaves free above and
  /// below its message, so the notice is no taller with it and covers no button it would not cover without.
  static const _aroundDetail = EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 6);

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

  /// A failure or refusal; [wayOut] is what the person can do about it, [detail] a small line under the sentence.
  static void error(
    BuildContext context,
    String text, {
    bool replace = false,
    SnackBarAction? action,
    RefusalAction? wayOut,
    String? detail,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final notice = _show(
      context,
      text,
      look: (
        background: scheme.error,
        foreground: scheme.onError,
        leading: null,
        width: null,
        detail: detail,
      ),
      replace: replace,
      actions: [?action],
      wayOut: wayOut,
      failure: true,
    );
    if (wayOut?.ofPage ?? false) _goesWithPage(context, notice);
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
        detail: null,
      ),
      replace: replace,
      actions: [?secondaryAction, ?action],
    );
  }

  /// A neutral notice — theme default (inverse surface) look; [wayOut] as in
  /// [error], for a refusal that is no failure. [ofPage]: it says why the
  /// person is on this page, and says nothing on another.
  static void info(
    BuildContext context,
    String text, {
    bool replace = false,
    /// A follow-up the notice offers ("Download again" on a browser
    /// download the page could not confirm).
    SnackBarAction? action,
    RefusalAction? wayOut,
    bool ofPage = false,
  }) {
    final notice = _show(context, text, replace: replace, actions: [?action], wayOut: wayOut);
    if (wayOut != null && (ofPage || wayOut.ofPage)) _goesWithPage(context, notice);
  }

  /// Takes away what stands on the page of [context] and what still waits
  /// there, when what it says or offers holds no longer.
  static void clear(BuildContext context) =>
      ScaffoldMessenger.maybeOf(context)?.clearSnackBars();

  /// Shows [text] with [actions], in the order they stand, or with [wayOut]. [failure]: it says that something failed.
  static _Notice _show(
    BuildContext context,
    String text, {
    _Look? look,
    required bool replace,
    List<SnackBarAction> actions = const [],
    RefusalAction? wayOut,
    bool failure = false,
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
    final said = _content(text, look, small: Theme.of(context).textTheme.labelSmall);
    // what the bar's one slot cannot hold, or cannot wrap, stands with the sentence
    final buttons = waits ? [_button(context, wayOut, look?.foreground)] : [if (actions.length > 1) ...actions];
    final width = look?.width ?? (Theme.of(context).extension<MeTokens>() == null ? null : _narrowOn(context));
    if (!_follows) {
      _follows = true;
      BottomActionBarInset.height.addListener(_rise);
      modalsOpened.addListener(_giveWay);
    }
    late final _Notice notice;
    notice = _Notice(
      messenger,
      waits: waits,
      undo: actions.any((action) => action is UndoAction),
      failure: failure,
      above: (bar) => SnackBar(
        persist: waits,
        onVisible: () => notice.seen = true,
        duration: assisted ? AppDurations.assistedNotice : AppDurations.notice,
        showCloseIcon: assisted || waits,
        closeIconColor: waits ? look?.foreground : null,
        behavior: SnackBarBehavior.floating,
        // #4646 -- above a page's action bar, never over the buttons it reports on
        margin: bar > 0 ? EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md + bar) : null,
        width: bar > 0 ? null : width,
        padding: look?.detail == null ? null : _aroundDetail,
        backgroundColor: look?.background,
        action: buttons.isEmpty ? actions.firstOrNull : null,
        content: buttons.isEmpty ? said : _WithButtons(said, buttons),
      ),
    );
    _raise(notice);
    if (!waits && !notice.undo) _goesWithPage(context, notice);
    return notice;
  }

  /// Takes [notice] away when the person leaves the page of [context]. Outside a router it stays.
  static void _goesWithPage(BuildContext context, _Notice notice) {
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    // What is raised together with the way to another page, or waits behind another notice, is still to be read.
    notice.stopWaiting = whenAddressLeft(router, () {
      if (notice.waits || notice.seen) _takeAway(notice);
    });
  }

  /// A dialog or a sheet opens over the page: the notices that stand there make room for its buttons, except a failure.
  static void _giveWay() {
    for (final notice in _standing) {
      if (notice.seen && !notice.waits && !notice.undo && !notice.failure) _takeAway(notice);
    }
  }

  /// Takes [notice] away at once; the others of its messenger stay.
  static void _takeAway(_Notice notice) {
    final messenger = notice.messenger;
    if (!messenger.mounted || !_standing.contains(notice)) return;
    _open.removeWhere((held) => identical(held.target, notice));
    _raiseAgain(messenger, [for (final n in _standing) if (n.messenger == messenger) n]);
  }

  /// Closes every notice of [messenger] and raises [notices] in their place, in their order.
  static void _raiseAgain(ScaffoldMessengerState messenger, List<_Notice> notices) {
    messenger
      ..clearSnackBars()
      ..removeCurrentSnackBar();
    notices.forEach(_raise);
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
      if (!identical(notice.shown, shown)) return;
      _open.removeWhere((held) => identical(held.target, notice));
      notice.stopWaiting?.call();
    }));
  }

  /// A bar has come in, or grown: the notices it would lie under are raised
  /// again above it.
  static void _rise() {
    _open.removeWhere((held) => !(held.target?.messenger.mounted ?? false));
    final bar = BottomActionBarInset.height.value;
    for (final messenger in {for (final n in _standing) if (n.bar < bar) n.messenger}) {
      _raiseAgain(messenger, [for (final n in _standing) if (n.messenger == messenger) n]);
    }
  }

  /// The message with what [look] puts before it, or under it in the [small] type. The message stays a plain
  /// [Text] — tests assert on the exact text.
  static Widget _content(String text, _Look? look, {TextStyle? small}) {
    if (look == null) return Text(text);
    final message = Text(text, style: TextStyle(color: look.foreground));
    if (look.detail case final detail?) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [message, Text(detail, style: (small ?? const TextStyle()).copyWith(color: look.foreground))],
      );
    }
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
  _Notice(this.messenger, {required this.waits, required this.undo, required this.failure, required this.above});

  final ScaffoldMessengerState messenger;

  /// Whether it stays until the person closes it.
  final bool waits;

  /// Whether it offers to take back what was done.
  final bool undo;

  /// Whether it says that something failed.
  final bool failure;

  /// Whether it has come in before the eyes of the person; one that waits behind another has not.
  bool seen = false;

  /// The notice as it stands above a bar of this height; 0 without one.
  final SnackBar Function(double bar) above;

  /// Stops waiting for the person to leave its page; null for a notice of no page.
  VoidCallback? stopWaiting;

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
