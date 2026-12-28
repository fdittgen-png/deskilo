// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The QR code of a WhatsApp group for the wall: it holds the address of its page in DesKilo, never the invitation.
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../core/ui/qr_png.dart';
import '../../domain/whatsapp_group.dart';
import '../../domain/whatsapp_group_address.dart';

/// Shows the code of [group] and hands it on as an image.
Future<void> showWhatsappGroupQr(BuildContext context, {required String workspaceId, required ManagedWhatsappGroup group}) {
  final l10n = context.l10n;
  final content = WhatsappGroupAddress(workspaceId: workspaceId, groupId: group.id).qr;
  return showAppDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.whatsappGroupQr),
      scrollable: true,
      content: SizedBox(
        width: 280,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(group.name, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.md),
            // a square of its own: a dialog asks for the width of what it holds, and the code cannot answer that
            SizedBox.square(
              dimension: 220,
              child: QrImageView(
                key: const ValueKey('whatsapp-group-qr'),
                data: content,
                backgroundColor: Colors.white,
                semanticsLabel: l10n.whatsappGroupQrLabel(group.name),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(l10n.whatsappGroupQrHelp),
          ],
        ),
      ),
      actions: [
        TextButton(key: const ValueKey('whatsapp-group-qr-close'), onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonClose)),
        FilledButton(
          key: const ValueKey('whatsapp-group-qr-share'),
          onPressed: () => runGuarded(
            context,
            domain: 'members',
            message: 'QR share failed',
            errorText: l10n.whatsappGroupQrFailed,
            action: () async {
              final image = XFile.fromData(await buildQrPng(content), mimeType: 'image/png');
              await SharePlus.instance.share(ShareParams(files: [image], fileNameOverrides: ['deskilo-whatsapp.png']));
            },
          ),
          child: Text(l10n.whatsappGroupQrShare),
        ),
      ],
    ),
  );
}
