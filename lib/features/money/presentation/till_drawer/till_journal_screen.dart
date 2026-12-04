// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4371 -- the French till journal, for whoever sees the finances where it is on: the last month and the last year are
// closed from here (once each, after they ended, every entry of them signed); each closed period's archive is saved as
// the business keeps it; and an archive kept earlier is verified here, with the business's public key alone. The
// screen says what this is -- the technical conditions of an unalterable till -- and that it is not a certification.
import 'package:file_selector/file_selector.dart' show XTypeGroup;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/files/file_picker.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart' show ReadFailureBanner;
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_title.dart';
import '../../../../core/ui/loading_view.dart';
import '../../domain/till_journal_archive.dart';
import '../../domain/till_journal_period.dart';
import '../../domain/till_journal_signature.dart' show TillJournalSignatureState;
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

  Future<void> _close(String workspaceId, TillPeriodKind kind, String period) => _run(() async {
    await ref.read(tillJournalPortProvider).closePeriod(workspaceId, requestId: newRequestId(), kind: kind, period: period);
    ref.invalidate(tillPeriodClosesProvider(workspaceId));
    if (mounted) AppSnack.success(context, context.l10n.tillJournalClosed(period));
  });

  Future<void> _save(String workspaceId, TillPeriodClose close) => _run(() async {
    final data = await ref.read(tillJournalPortProvider).archive(workspaceId, close.entryId);
    if (!mounted) return;
    await savePdfToDownloads(context, ref, bytes: data.toBytes(), fileName: 'till-journal-${close.period}.zip');
  });

  Future<void> _verify() => _run(() async {
    final l10n = context.l10n;
    final file = await ref.read(filePickerProvider)(
      XTypeGroup(label: l10n.tillJournalArchiveFileType, extensions: const ['zip'], mimeTypes: const ['application/zip']),
    );
    if (file == null) return; // cancelled
    final bytes = await file.readAsBytes();
    String said;
    try {
      final check = verifyTillJournalArchive(bytes);
      final broken = check.findings.length + check.archiveFaults.length +
          check.signatures.where((s) => s != TillJournalSignatureState.valid).length;
      said = broken == 0 && check.entries.isNotEmpty
          ? l10n.tillJournalArchiveHolds(check.period)
          : check.archiveFaults.contains(TillJournalArchiveFault.unreadable)
              ? l10n.tillJournalArchiveUnreadable
              : l10n.tillJournalArchiveBroken(broken == 0 ? 1 : broken);
    } on FormatException catch (e, st) {
      TraceLogger.instance.warn('money', 'a till journal archive is not readable', error: e, stackTrace: st);
      said = l10n.tillJournalArchiveUnreadable;
    }
    if (mounted) setState(() => _verified = said);
  });

  Future<void> _run(Future<void> Function() act) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await act();
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the till journal was not served', error: e, stackTrace: st);
      if (mounted) AppSnack.error(context, knownRefusalText(context.l10n, e) ?? context.l10n.tillJournalArchiveUnreadable);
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
    final lastMonth = TillPeriodKind.month.periodOf(DateTime(today.year, today.month - 1));
    final lastYear = TillPeriodKind.year.periodOf(DateTime(today.year - 1));
    final closes = ref.watch(tillPeriodClosesProvider(workspaceId));
    return Scaffold(
      appBar: AppBar(title: PageTitle(l10n.featureCounterIscaFrTitle)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(l10n.tillReadinessNotCertified, key: const ValueKey('journal-not-certified')),
          const FormGap(),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                key: const ValueKey('journal-close-month'),
                onPressed: _busy ? null : () => _close(workspaceId, TillPeriodKind.month, lastMonth),
                child: Text(l10n.tillJournalCloseMonth(lastMonth)),
              ),
              OutlinedButton(
                key: const ValueKey('journal-close-year'),
                onPressed: _busy ? null : () => _close(workspaceId, TillPeriodKind.year, lastYear),
                child: Text(l10n.tillJournalCloseMonth(lastYear)),
              ),
              OutlinedButton.icon(
                key: const ValueKey('journal-verify'),
                icon: const Icon(Icons.verified_outlined),
                onPressed: _busy ? null : _verify,
                label: Text(l10n.tillJournalVerify),
              ),
            ],
          ),
          if (_verified case final said?) ...[const FormGap.small(), Text(said, key: const ValueKey('journal-verified'))],
          const FormGap(),
          Text(l10n.tillJournalClosesTitle, style: theme.textTheme.titleMedium),
          ...closes.when(
            loading: () => const [LinearProgressIndicator()],
            error: (e, _) => [
              ReadFailureBanner(
                error: e,
                refusal: knownRefusalText(l10n, e),
                onRetry: () => ref.invalidate(tillPeriodClosesProvider(workspaceId)),
              ),
            ],
            data: (rows) => rows.isEmpty
                ? [Text(l10n.tillJournalNoClose, key: const ValueKey('journal-no-close'))]
                : [
                    for (final c in rows)
                      ListTile(
                        key: ValueKey('journal-close-${c.period}'),
                        contentPadding: EdgeInsets.zero,
                        title: Text(c.period),
                        subtitle: Text(c.signed ? l10n.tillJournalSigned : l10n.tillJournalWaitsSignature),
                        trailing: TextButton(
                          key: ValueKey('journal-save-${c.period}'),
                          onPressed: _busy ? null : () => _save(workspaceId, c),
                          child: Text(l10n.tillJournalSaveArchive),
                        ),
                      ),
                  ],
          ),
        ],
      ),
    );
  }
}
