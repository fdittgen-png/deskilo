// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The link code a business has just made, shown once: it can be selected, copied and is read out one sign at a time.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';

/// Shows [code], which works until the day [until].
class LinkCodeDialog extends StatefulWidget {
  const LinkCodeDialog({super.key, required this.code, required this.until});

  final String code;

  /// The last day of the code, as the person reads dates.
  final String until;

  @override
  State<LinkCodeDialog> createState() => _LinkCodeDialogState();
}

class _LinkCodeDialogState extends State<LinkCodeDialog> {
  bool _copied = false;

  /// Copies the code and says so in the dialog: a message of the page behind it would reach no screen reader.
  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      key: const ValueKey('customer-link-code-made'),
      scrollable: true,
      title: Text(l10n.businessLinkCodeMadeTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.businessLinkCodeMadeBody(widget.until)),
          const SizedBox(height: AppSpacing.md),
          Semantics(
            label: spelledCode(widget.code),
            excludeSemantics: true,
            child: SelectableText(
              widget.code,
              key: const ValueKey('customer-link-code-value'),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          if (_copied)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Semantics(
                liveRegion: true,
                child: Text(l10n.businessLinkCodeCopied, key: const ValueKey('customer-link-code-copied')),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('customer-link-code-copy'),
          onPressed: _copy,
          child: Text(l10n.businessLinkCodeCopy),
        ),
        FilledButton(
          key: const ValueKey('customer-link-code-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
      ],
    );
  }
}

/// The letters and digits of [code] apart, so that a screen reader says each one.
String spelledCode(String code) => code.replaceAll(RegExp('[^A-Za-z0-9]'), '').split('').join(' ');
