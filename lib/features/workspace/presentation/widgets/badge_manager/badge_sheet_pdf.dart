// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The freshly issued badge as a printable PDF card: the QR exists only in the badge dialog, so this is the moment to
// keep it. The cover is the workspace's own wording (#671), the names encode in embedded Roboto. #4746 -- apart
// from the dialog: a mixin of its State, as the export was its method.
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../../../core/files/file_names.dart';
import '../../../../../core/files/file_saver.dart';
import '../../../../../core/i18n/format_controller.dart';
import '../../../../../core/time/clock.dart';
import '../../../../../core/trace/guarded.dart';
import '../../../../../core/ui/app_snack.dart';
import '../../../../money/presentation/batch_cover.dart';
import '../../../domain/badge_pdf.dart';
import '../../../domain/member_badge.dart';
import '../../../providers/workspace_providers.dart';
import '../badge_manager_dialog.dart';

mixin BadgeSheetPdf on ConsumerState<BadgeManagerDialog> {
  /// Downloads the freshly issued badge as a printable PDF card (the QR
  /// exists only in this dialog — this is the moment to keep it).
  Future<void> saveBadgePdf(IssuedBadge issued) async {
    final l10n = widget.l10n;
    final workspaceName =
        ref.read(currentWorkspaceProvider).value?.name ?? '';
    if (!await runGuarded(
      context,
      domain: 'workspace',
      message: 'badge PDF export failed',
      errorText: l10n.workspaceGenericError,
      action: () async {
        // #671 — the sheet's wording is the workspace's own now, edited
        // in report management like every other printable.
        final cover = await batchCover(context, ref, docId: 'badges', data: {
          'workspace': workspaceName,
          'member': widget.name,
          'issued': DateFormat.yMMMMd(ref.read(appFormatProvider).locale).format(ref.read(clockProvider).now()),
        });
        if (!mounted || cover == null) return;
        // The cover has resolved its template and shared images.
        // Embedded Roboto like the bill PDF: accented names must encode.
        final regular =
            await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
        final bold = await rootBundle.load('assets/fonts/Roboto-Bold.ttf');
        final bytes = await buildBadgePdf(
          workspaceName: workspaceName,
          memberName: widget.name,
          token: issued.token,
          hint: l10n.kioskPresentBadge,
          baseFont: pw.Font.ttf(regular),
          boldFont: pw.Font.ttf(bold),
          coverContinuation: cover.continuation,
          pageLabel: l10n.invoicePdfPage,
          coverHeader: cover.header,
          coverBody: cover.body,
          coverFooter: cover.footer,
        );
        final safeName = safeFileSlug(widget.name);
        final path = await ref.read(fileSaverProvider)(
          bytes: bytes,
          fileName: 'deskilo-badge-$safeName.pdf',
        );
        if (!mounted) return;
        if (path == null) {
          AppSnack.error(
            context,
            l10n.commonSaveFailed,
          );
        } else {
          AppSnack.success(
            context,
            l10n.commonSavedTo(path),
          );
        }
      },
    )) {
      return;
    }
  }
}
