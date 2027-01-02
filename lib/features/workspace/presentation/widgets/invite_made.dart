// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An invitation that was made, in the window it was made in: its code and its message, each with a button to copy, and
// whether the device could share it.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/kit/copy_value.dart';

/// One personal invitation: the code, and the message around it as a messenger gets it.
@immutable
class MadeInvitation {
  const MadeInvitation({required this.code, required this.message, required this.whatsappMessage});

  /// The personal code, for one person and one use.
  final String code;

  /// The message as it is shown, copied, shared and sent as a text message.
  final String message;

  /// The same message with the code marked as WhatsApp sets a code apart.
  final String whatsappMessage;
}

/// The code and the message of [made]. [notShared]: the device could not share it, which is said above them.
class InviteMadePart extends StatelessWidget {
  const InviteMadePart({super.key, required this.made, this.notShared = false});

  final MadeInvitation made;
  final bool notShared;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (notShared)
          InlineBanner(
            key: const ValueKey('invite-not-shared'),
            icon: Icons.info_outline,
            text: l10n.inviteNotShared,
            severity: InlineBannerSeverity.info,
          )
        else
          Text(l10n.inviteMadeNote),
        const SizedBox(height: AppSpacing.md),
        _CopyPart(
          label: l10n.inviteMadeCodeLabel,
          value: made.code,
          copyKey: const ValueKey('invite-copy-code'),
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(letterSpacing: 3),
        ),
        const SizedBox(height: AppSpacing.md),
        _CopyPart(
          label: l10n.inviteMadeMessageLabel,
          value: made.message,
          copyKey: const ValueKey('invite-copy-message'),
        ),
      ],
    );
  }
}

/// One text of the invitation under its [label], to select, with the app's copy button on every device.
class _CopyPart extends StatelessWidget {
  const _CopyPart({required this.label, required this.value, required this.copyKey, this.style});

  final String label;
  final String value;
  final Key copyKey;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(child: Text(label, style: Theme.of(context).textTheme.bodySmall)),
          CopyValueButton(key: copyKey, value: value),
        ],
      ),
      SelectableText(value, style: style),
    ],
  );
}
