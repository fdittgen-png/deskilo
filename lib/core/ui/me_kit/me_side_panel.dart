// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What opens over a page of Me at the desk opens at its end edge: a white panel with round corners, as wide as the text
// needs, with the page still in sight beside it. A date, what can be done with a message, a form: all in the same place.
import 'package:flutter/material.dart';

import '../open_modal.dart';
import 'me_tokens.dart';

class MeSidePanel extends StatelessWidget {
  const MeSidePanel({super.key, this.width = MeLayout.peekWidth, required this.child});

  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    return Padding(
      padding: const EdgeInsets.all(MeLayout.dockInset),
      child: Container(
        width: width,
        height: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: MeRadius.panelAll,
          boxShadow: MeElevation.e3(t),
        ),
        // what opens here comes from a dialog, a sheet or a page, and none of them may miss its Material
        child: Material(type: MaterialType.transparency, child: child),
      ),
    );
  }
}

/// How far the panel glides in from, as a share of its width.
// content-fit: a short glide reads as "from the side" without crossing the page
const double _glide = 0.2;

/// Opens [builder]'s content in the panel (at once under reduced motion); answers what it is closed with. What is opened
/// from a panel covers that one, as the next thing in the same place: it is as wide, and nothing more is laid over the page.
Future<T?> showMeSidePanel<T>(BuildContext context, {required WidgetBuilder builder}) {
  final under = context.findAncestorWidgetOfExactType<MeSidePanel>();
  return showAppDialog<T>(
    context: context,
    // a question asked from the same page while the panel is open is another modal, as it is over a sheet
    id: (context, ModalKind.sheet),
    barrierColor: under == null ? MeTokens.veil : MeTokens.none,
    builder: (dialog) => Align(
      alignment: AlignmentDirectional.centerEnd,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: _glide, end: 0),
        duration: MeMotion.standardOf(dialog),
        curve: MeMotion.standardCurve,
        builder: (context, shift, panel) => FractionalTranslation(
          translation: Offset(Directionality.of(context) == TextDirection.rtl ? -shift : shift, 0),
          child: panel,
        ),
        child: MeSidePanel(
          key: const ValueKey('me-peek'),
          width: under?.width ?? MeLayout.peekWidth,
          child: builder(dialog),
        ),
      ),
    ),
  );
}
