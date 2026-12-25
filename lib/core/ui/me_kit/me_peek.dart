// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S1 -- Me's peek, the L2 surface (ME_DESIGN_LANGUAGE.md §5.4): a look at one thing without leaving the page. A
// bottom sheet with its handle on a phone and a tablet, a panel from the end edge at the desk; the content decides nothing
// about which.
import 'package:flutter/material.dart';

import '../adaptive/window_class.dart';
import '../app_sheet.dart';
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
                    onPressed: () => Navigator.of(context).pop(),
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
