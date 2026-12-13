// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../motion/motion.dart';
import '../theme/app_spacing.dart';
import '../theme/status_colors.dart';
import 'app_durations.dart';
import 'kit/bottom_action_bar.dart' show BottomActionBarInset;

/// Semantic snackbars (#209): every `showSnackBar` call site goes through
/// one of the three variants so outcome severity is visible at a glance.
///
///  - [error]: failures and refusals — `colorScheme.error` background;
///  - [success]: saved/booked/copied confirmations — the
///    [AppStatusColors.success] token (#196) with its on-color;
///  - [info]: neutral notices (occupied-by, closure info) — the theme's
///    default inverse-surface look.
///
/// All variants float (Material 3 recommendation) and keep the message as
/// a plain [Text] — tests keep asserting on the exact text. State is never
/// conveyed by color alone (spec §11): the message itself carries the
/// outcome; color only reinforces it.
abstract final class AppSnack {
  /// A failure or refusal.
  static void error(
    BuildContext context,
    String text, {
    bool replace = false,
    SnackBarAction? action,
  }) {
    final scheme = Theme.of(context).colorScheme;
    _show(
      context,
      text,
      look: (
        background: scheme.error,
        foreground: scheme.onError,
        leading: null,
      ),
      replace: replace,
      action: action,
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
    /// #3613 — a second follow-up beside the message ("Show in folder"
    /// next to "Open"): a snackbar has one action slot.
    SnackBarAction? secondaryAction,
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
      ),
      trailing: secondaryAction,
      replace: replace,
      action: action,
    );
  }

  /// A neutral notice — theme default (inverse surface) look.
  static void info(
    BuildContext context,
    String text, {
    bool replace = false,
    /// A follow-up the notice offers ("Download again" on a browser
    /// download the page could not confirm).
    SnackBarAction? action,
  }) {
    _show(context, text, replace: replace, action: action);
  }

  static void _show(
    BuildContext context,
    String text, {
    /// The colours and the leading mark; null is the theme's default look.
    ({Color background, Color foreground, Widget? leading})? look,
    Widget? trailing,
    required bool replace,
    SnackBarAction? action,
  }) {
    final messenger = ScaffoldMessenger.of(context);
    // `replace` keeps the pre-#209 `clearSnackBars` pattern of rapid-fire
    // sites (seat taps, placement refusals): the newest message wins
    // instead of queuing.
    if (replace) messenger.clearSnackBars();
    // The message stays a plain [Text] — tests assert on the exact text.
    final message = Text(
      text,
      style: look == null ? null : TextStyle(color: look.foreground),
    );
    final leading = look?.leading;
    // #4849 -- a SnackBar with an action persists by default, and with
    // assistive technology on it never timed out: every notice closes by
    // itself; with a screen reader it stays longer and shows a close.
    final assisted = action != null && MediaQuery.accessibleNavigationOf(context);
    messenger.showSnackBar(
      SnackBar(
        persist: false,
        duration: assisted ? AppDurations.assistedNotice : AppDurations.notice,
        showCloseIcon: assisted,
        behavior: SnackBarBehavior.floating,
        // #4646 -- above a page's action bar, never over the buttons it reports on
        margin: switch (BottomActionBarInset.height.value) {
          final bar when bar > 0 => EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md + bar),
          _ => null,
        },
        backgroundColor: look?.background,
        action: action,
        content: leading == null && trailing == null
            ? message
            : Row(children: [
                if (leading != null) ...[leading, const SizedBox(width: 12)],
                Expanded(child: message),
                ?trailing,
              ]),
      ),
    );
  }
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
