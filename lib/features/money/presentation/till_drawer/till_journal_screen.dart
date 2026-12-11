// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4371 -- the French till journal, for whoever sees the finances where it is on: the last month and the last year are
// closed from here (once each, after they ended, every entry of them signed); each closed period's archive is saved as
// the business keeps it; and an archive kept earlier is verified here, with the business's public key alone. The
// screen says what this is -- the technical conditions of an unalterable till -- and that it is not a certification.
import 'package:file_selector/file_selector.dart' show XFile, XTypeGroup;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/files/file_drop.dart';
import '../../../../core/files/file_picker.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart' show DateShape;
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart' show ReadFailureBanner;
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/till_journal_archive.dart';
import '../../domain/till_journal_signature.dart'
    show TillJournalSignatureState;
import '../../providers/business_day_provider.dart';
import '../../providers/till_journal_providers.dart';
import '../invoice_pdf_actions.dart' show savePdfToDownloads;

class TillJournalScreen extends ConsumerStatefulWidget {
  const TillJournalScreen({super.key, required this.workspaceId});

  final String? workspaceId;

  @override
  ConsumerState<TillJournalScreen> createState() => _TillJournalScreenState();
}

class _TillJournalScreenState extends ConsumerState<TillJournalScreen> {
  bool _busy = false;

  /// What the last verification said, shown under its button.
  String? _verified;

  Future<void> _close(String workspaceId, TillPeriodKind kind, String period) =>
      _run(() async {
        await ref
            .read(tillJournalPortProvider)
            .closePeriod(
              workspaceId,
              requestId: newRequestId(),
              kind: kind,
              period: period,
            );
        ref.invalidate(tillPeriodClosesProvider(workspaceId));
        if (mounted) {
          AppSnack.success(context, context.l10n.tillJournalClosed(_periodName(context, period)));
        }
      });

  Future<void> _save(String workspaceId, TillPeriodClose close) =>
      _run(() async {
        final data = await ref
            .read(tillJournalPortProvider)
            .archive(workspaceId, close.entryId);
        if (!mounted) return;
        await savePdfToDownloads(
          context,
          ref,
          bytes: data.toBytes(),
          fileName: 'till-journal-${close.period}.zip',
        );
      });

  /// The file type a kept archive is picked or dropped as.
  static XTypeGroup _archiveTypes(AppLocalizations l10n) => XTypeGroup(
    label: l10n.tillJournalArchiveFileType,
    extensions: const [_zip],
    mimeTypes: const [_zipMime],
  );
  static const _zip = 'zip';
  static const _zipMime = 'application/zip';

  Future<void> _verify() => _run(() async {
    final file = await ref.read(filePickerProvider)(
      _archiveTypes(context.l10n),
    );
    if (file != null) await _verifyFile(file);
  });

  /// Reads a kept archive (picked or dropped) and says whether it holds.
  Future<void> _verifyFile(XFile file) async {
    final l10n = context.l10n;
    final bytes = await file.readAsBytes();
    String said;
    try {
      final check = verifyTillJournalArchive(bytes);
      final broken =
          check.findings.length +
          check.archiveFaults.length +
          check.signatures
              .where((s) => s != TillJournalSignatureState.valid)
              .length;
      said = broken == 0 && check.entries.isNotEmpty
          ? l10n.tillJournalArchiveHolds(check.period)
          : check.archiveFaults.contains(TillJournalArchiveFault.unreadable)
          ? l10n.tillJournalArchiveUnreadable
          : l10n.tillJournalArchiveBroken(broken == 0 ? 1 : broken);
    } on FormatException catch (e, st) {
      TraceLogger.instance.warn(
        'money',
        'a till journal archive is not readable',
        error: e,
        stackTrace: st,
      );
      said = l10n.tillJournalArchiveUnreadable;
    }
    if (mounted) setState(() => _verified = said);
  }

  Future<void> _run(Future<void> Function() act) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await act();
    } on Object catch (e, st) {
      TraceLogger.instance.warn(
        'money',
        'the till journal was not served',
        error: e,
        stackTrace: st,
      );
      if (mounted) {
        AppSnack.error(
          context,
          knownRefusalText(context.l10n, e) ??
              context.l10n.tillJournalArchiveUnreadable,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final workspaceId = widget.workspaceId;
    if (workspaceId == null) return const LoadingView();
    final today = ref.watch(businessDayProvider);
    final lastMonth = TillPeriodKind.month.periodBefore(today);
    final lastYear = TillPeriodKind.year.periodBefore(today);
    final closes = ref.watch(tillPeriodClosesProvider(workspaceId));
    final closed = {for (final c in closes.value ?? const <TillPeriodClose>[]) c.period}; // empty-ok: until read, both are offered and the server refuses a second close
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.featureCounterIscaFrTitle,
        actions: [
          HelpDot(
            l10n.featureCounterIscaFrTitle,
            anchor: MoneyHelpAnchor.moneyTillJournal,
          ),
        ],
      ),
      // a kept archive dropped onto the page is verified as a picked one is
      body: FileDropZone(
        typeGroup: _archiveTypes(l10n),
        onFile: (file) => _run(() => _verifyFile(file)),
        child: ListView(
          padding: AppSpacing.lgAll,
          children: [
            Text(
              l10n.tillReadinessNotCertified,
              key: const ValueKey('journal-not-certified'),
            ),
            const FormGap(),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  key: const ValueKey('journal-close-month'),
                  // #4820 -- a period already closed is not offered again
                  onPressed: _busy || closed.contains(lastMonth)
                      ? null
                      : () => _close(
                          workspaceId,
                          TillPeriodKind.month,
                          lastMonth,
                        ),
                  child: Text(l10n.tillJournalCloseMonth(_periodName(context, lastMonth))),
                ),
                OutlinedButton(
                  key: const ValueKey('journal-close-year'),
                  onPressed: _busy || closed.contains(lastYear)
                      ? null
                      : () =>
                            _close(workspaceId, TillPeriodKind.year, lastYear),
                  child: Text(l10n.tillJournalCloseMonth(_periodName(context, lastYear))),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('journal-verify'),
                  icon: const Icon(Icons.verified_outlined),
                  onPressed: _busy ? null : _verify,
                  label: Text(l10n.tillJournalVerify),
                ),
              ],
            ),
            if (_verified case final said?) ...[
              const FormGap.small(),
              Text(said, key: const ValueKey('journal-verified')),
            ],
            const FormGap(),
            Text(
              l10n.tillJournalClosesTitle,
              style: theme.textTheme.titleMedium,
            ),
            ...closes.when(
              loading: () => const [LinearProgressIndicator()],
              error: (e, _) => [
                ReadFailureBanner(
                  error: e,
                  refusal: knownRefusalText(l10n, e),
                  onRetry: () =>
                      ref.invalidate(tillPeriodClosesProvider(workspaceId)),
                ),
              ],
              data: (rows) => rows.isEmpty
                  ? [
                      Text(
                        l10n.tillJournalNoClose,
                        key: const ValueKey('journal-no-close'),
                      ),
                    ]
                  : [
                      for (final c in rows)
                        ListTile(
                          key: ValueKey('journal-close-${c.period}'),
                          contentPadding: EdgeInsets.zero,
                          title: Text(_periodName(context, c.period)),
                          subtitle: Text(
                            c.signed
                                ? l10n.tillJournalSigned
                                : l10n.tillJournalWaitsSignature,
                          ),
                          trailing: TextButton(
                            key: ValueKey('journal-save-${c.period}'),
                            onPressed: _busy
                                ? null
                                : () => _save(workspaceId, c),
                            child: Text(l10n.tillJournalSaveArchive),
                          ),
                        ),
                    ],
            ),
          ],
        ),
      ),
    );
  }
}

/// #4820 -- a period as a reader names it: a month (`2026-04`) as "April 2026" in their format, a year as it is.
String _periodName(BuildContext context, String period) {
  final m = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(period);
  if (m == null) return period;
  return appFormatOf(context).dates(DateShape.monthYear).format(DateTime(int.parse(m[1]!), int.parse(m[2]!)));
}
