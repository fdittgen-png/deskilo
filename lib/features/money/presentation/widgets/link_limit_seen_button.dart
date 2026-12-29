// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';

/// "Understood" below the notice about the limit of a link: confirms it, and says at the button why where that is refused.
class LinkLimitSeenButton extends StatefulWidget {
  /// Confirms with [onConfirm], which gives what was refused, in words, or null when it is done.
  const LinkLimitSeenButton({required this.onConfirm, super.key});

  final Future<String?> Function() onConfirm;

  @override
  State<LinkLimitSeenButton> createState() => _LinkLimitSeenButtonState();
}

/// Holds whether the confirmation is under way and what was refused last.
class _LinkLimitSeenButtonState extends State<LinkLimitSeenButton> {
  bool _busy = false;
  String? _refused;

  /// Sends the confirmation once and keeps the reason of a refusal; where it is done the notice goes, and this button with it.
  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _refused = null;
    });
    final refused = await widget.onConfirm();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _refused = refused;
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TextButton(
        key: const ValueKey('link-limit-seen'),
        onPressed: _busy ? null : _confirm,
        child: Text(context.l10n.linkAutoLimitSeen),
      ),
      if (_refused case final refused?)
        Semantics(
          liveRegion: true,
          child: Text(
            refused,
            key: const ValueKey('link-limit-seen-refused'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
    ],
  );
}
