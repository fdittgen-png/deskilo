// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S1 -- Me's peek, the L2 surface (ME_DESIGN_LANGUAGE.md §5.4): a look at one thing without leaving the page. A
// bottom sheet with its handle on a phone and a tablet, a panel from the end edge at the desk; the content decides nothing
// about which.
import 'dart:async';

import 'package:flutter/material.dart';

import '../adaptive/window_class.dart';
import '../app_sheet.dart';
import '../kit/copy_value.dart';
import 'me_side_panel.dart';
import 'me_tokens.dart';

abstract final class MePeek {
  /// How much of a phone's height the sheet may take: the page's top stays in view.
  // content-fit: the sheet leaves the page's header visible above it
  static const double sheetHeightFactor = 0.92;

  /// Shows [builder]'s content in the peek; answers what it is closed with.
  static Future<T?> show<T>(BuildContext context, {required WidgetBuilder builder}) =>
      WindowClass.of(context).atLeast(WindowClass.expanded)
      ? showMeSidePanel<T>(context, builder: builder)
      : showAppSheet<T>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          showDragHandle: true,
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * sheetHeightFactor),
          builder: (sheet) => SizedBox(
            key: const ValueKey('me-peek'),
            // a page in the sheet (its own Scaffold) needs a height to lay out in
            height: MediaQuery.sizeOf(sheet).height * sheetHeightFactor,
            child: builder(sheet),
          ),
        );
}

/// What stands in a peek, a sheet or a panel of Me: whom or what it is about, the way to put it away, what it says, and at
/// its end the one thing to do about it.
class MeSheet extends StatelessWidget {
  const MeSheet({
    super.key,
    required this.title,
    this.face,
    this.about,
    this.tools = const [],
    this.closeKey,
    this.fills = false,
    this.reading = false,
    this.button,
    required this.child,
  });

  final String title;

  /// Before its title: a face, or the sign of its kind.
  final Widget? face;

  /// What is said quietly under the title.
  final Widget? about;

  /// Beside the title, before the way to put it away.
  final List<Widget> tools;
  final Key? closeKey;

  /// Whether it takes all the height there is, with its [button] at the very end.
  final bool fills;

  /// Whether what is shown is being read again.
  final bool reading;
  final Widget? button;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), text = theme.textTheme;
    return SafeArea(
      top: false,
      // it stands on the keyboard of a phone, so its act stays in sight while one types
      minimum: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * MePeek.sheetHeightFactor),
        child: Column(
          mainAxisSize: fills ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(MeSpace.s4, MeSpace.s3, MeSpace.s2, MeSpace.s2),
              child: Row(
                children: [
                  if (face case final face?) ...[face, const SizedBox(width: MeSpace.s3)],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(header: true, child: Text(title, style: text.titleLarge?.meDisplay)),
                        if (about case final about?)
                          DefaultTextStyle.merge(
                            style: text.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                            child: about,
                          ),
                      ],
                    ),
                  ),
                  ...tools,
                  IconButton(
                    key: closeKey ?? const ValueKey('me-sheet-close'),
                    tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                    icon: const Icon(Icons.close_rounded),
                    // a task asks before it loses what was typed in it
                    onPressed: () => unawaited(Navigator.of(context).maybePop()),
                  ),
                ],
              ),
            ),
            if (reading) const LinearProgressIndicator(minHeight: MeSpace.hair),
            if (fills) Expanded(child: child) else Flexible(child: child),
            if (button case final button?)
              Padding(
                padding: const EdgeInsets.fromLTRB(MeSpace.s4, MeSpace.s2, MeSpace.s4, MeSpace.s4),
                child: button,
              ),
          ],
        ),
      ),
    );
  }
}

/// One thing a sheet says about what it is opened for, after the sign of what it is: when, where, how it stands.
class MeFact extends StatelessWidget {
  const MeFact(IconData this.sign, this.text, {super.key, this.color, this.copies = false}) : face = null;

  /// Which business it is, told by its [face] in the place of a sign.
  const MeFact.faced(Widget this.face, this.text, {super.key}) : sign = null, color = null, copies = false;

  /// How large a [face] is: as a sign.
  static const double faceSize = 24;

  final IconData? sign;
  final Widget? face;
  final String text;

  /// The colour of its sign where that says something, that of a state.
  final Color? color;

  /// Whether it is taken elsewhere, as an address is: it can be marked, and copied with one tap.
  final bool copies;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(MeSpace.s4, 0, MeSpace.s4, MeSpace.s3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        face ?? Icon(sign, color: color ?? MeTokens.of(context).secondaryText),
        const SizedBox(width: MeSpace.s3),
        Expanded(
          child: copies
              ? SelectableText(text, style: Theme.of(context).textTheme.bodyLarge)
              : Text(text, style: Theme.of(context).textTheme.bodyLarge),
        ),
        if (copies) CopyValueButton(value: text),
      ],
    ),
  );
}
