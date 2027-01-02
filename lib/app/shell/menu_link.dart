// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An entry of the menu as a link of the browser: the middle button and the
// browser's own menu open its page in a new tab, and so do Ctrl or Cmd with a
// click. A plain press goes where the entry goes, as on every other platform.
import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:url_launcher/link.dart';
import 'package:url_launcher/url_launcher.dart';

/// Wraps what [builder] draws in a link to [address]; without an address the entry stays a button.
class MenuLink extends StatelessWidget {
  const MenuLink({required this.address, required this.onTap, required this.builder, super.key});

  final String? address;
  final VoidCallback onTap;

  /// Draws the entry with the press it answers.
  final Widget Function(VoidCallback onTap) builder;

  /// The browser asks for a new tab: Ctrl, or Cmd on a Mac, is held during the press.
  static bool get _newTabAsked =>
      kIsWeb && (HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed);

  @override
  Widget build(BuildContext context) {
    final to = address;
    if (to == null) return builder(onTap);
    return Link(
      uri: Uri.parse(to),
      builder: (context, _) => builder(() {
        // opened here and not by the link: an entry in a flyout answers after the browser has let its click go
        if (_newTabAsked) {
          unawaited(launchUrl(Uri.base.replace(fragment: to), webOnlyWindowName: '_blank'));
        } else {
          onTap();
        }
      }),
    );
  }
}
