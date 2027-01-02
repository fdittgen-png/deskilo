// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/widgets.dart';

/// Gives [node]'s field the focus, also where it has it already, so that what is typed next arrives in it. A field that
/// kept the focus asks the page for no typing, and on the web, with a screen reader on, the press on a button has taken
/// the typing away: the field lets go and takes it again.
void focusAgain(FocusNode node) {
  node.unfocus();
  WidgetsBinding.instance
    ..addPostFrameCallback((_) {
      if (node.context?.mounted ?? false) node.requestFocus();
    })
    ..ensureVisualUpdate();
}
