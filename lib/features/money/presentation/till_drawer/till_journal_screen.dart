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
import '../../../../core/settings/active_settings.dart';
import '../../../../core/settings/setting_defaults.g.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/page_more_menu.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/till_journal_archive.dart';
import '../../domain/till_journal_evidence.dart' show TillJournalEvidenceFault;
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

  /// What the last verification said, shown under its button: the structure, then the fiscal evidence apart.
  String? _verified;
  String? _evidence;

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
    // the keys the business lists, read apart from the archive: a signature by any other key is no evidence
    final workspaceId = widget.workspaceId;
    final trusted = workspaceId == null
        ? const <String>{}
        : await ref.read(tillJournalPortProvider).keyFingerprints(workspaceId);
    String said;
    String? evidence;
    try {
      final check = verifyTillJournalArchive(bytes, trustedFingerprints: trusted);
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
      if (!check.archiveFaults.contains(TillJournalArchiveFault.unreadable)) {
        evidence = check.evidence.holds
            ? l10n.tillJournalEvidenceHolds
            : l10n.tillJournalEvidenceFails(_evidenceReason(l10n, check.evidence.faults.first));
      }
    } on FormatException catch (e, st) {
      TraceLogger.instance.warn(
        'money',
        'a till journal archive is not readable',
        error: e,
        stackTrace: st,
      );
      said = l10n.tillJournalArchiveUnreadable;
    }
    if (mounted) {
      setState(() {
        _verified = said;
        _evidence = evidence;
      });
    }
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
    final workspaceId = widget.workspaceId;
    if (workspaceId == null) return const LoadingView();
    final today = ref.watch(businessDayProvider);
    final lastMonth = TillPeriodKind.month.periodBefore(today);
    final lastYear = TillPeriodKind.year.periodBefore(
      today,
      fiscalStartMonth: ref.watch(activeSettingsProvider)?.read<int>('counter.fiscal_year_start_month') ??
          SettingDefaults.counterFiscalYearStartMonth,
    );
    final closes = ref.watch(tillPeriodClosesProvider(workspaceId));
    final closed = {for (final c in closes.value ?? const <TillPeriodClose>[]) c.period}; // empty-ok: until read, both are offered and the server refuses a second close
    // #4795 slice 8 -- a Records page: the closed periods in a table at the desk, cards on a phone; closing last month
    // worded in the bar, closing last year and verifying a kept archive under More
    return FileDropZone(
      // a kept archive dropped onto the page is verified as a picked one is
      typeGroup: _archiveTypes(l10n),
      onFile: (file) => _run(() => _verifyFile(file)),
      child: MasterListPage(
        title: l10n.featureCounterIscaFrTitle,
        intro: l10n.tillReadinessNotCertified,
        introKey: const ValueKey('journal-not-certified'),
        create: ListNew(
          key: const ValueKey('journal-close-month'),
          label: l10n.tillJournalCloseMonth(_periodName(context, lastMonth)),
          // #4820 -- a period already closed is not offered again
          onPressed: _busy || closed.contains(lastMonth) ? null : () => _close(workspaceId, TillPeriodKind.month, lastMonth),
        ),
        actions: [
          PageMoreMenu(
            key: const ValueKey('journal-more'),
            enabled: !_busy,
            entries: [
              if (!closed.contains(lastYear))
                PageMoreEntry(
                  key: const ValueKey('journal-close-year'),
                  label: l10n.tillJournalCloseMonth(_periodName(context, lastYear)),
                  onSelected: () => _close(workspaceId, TillPeriodKind.year, lastYear),
                ),
              PageMoreEntry(key: const ValueKey('journal-verify'), label: l10n.tillJournalVerify, onSelected: _verify),
            ],
          ),
          HelpDot(l10n.featureCounterIscaFrTitle, anchor: MoneyHelpAnchor.moneyTillJournal),
        ],
        table: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_verified case final said?) ...[
              Text(said, key: const ValueKey('journal-verified')),
              const FormGap.small(),
            ],
            if (_evidence case final evidence?) ...[
              Text(evidence, key: const ValueKey('journal-evidence')),
              const FormGap.small(),
            ],
            Expanded(
              child: AsyncReadBody<List<TillPeriodClose>>(
                value: closes,
                refusal: (e) => knownRefusalText(l10n, e),
                onRetry: () => ref.invalidate(tillPeriodClosesProvider(workspaceId)),
                isEmpty: (rows) => rows.isEmpty,
                data: (rows) => _Closes(rows: rows, busy: _busy, onSave: (c) => _save(workspaceId, c)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The closed periods: the period, whether it is signed, and its archive to save.
class _Closes extends StatelessWidget {
  const _Closes({required this.rows, required this.busy, required this.onSave});

  final List<TillPeriodClose> rows;
  final bool busy;
  final void Function(TillPeriodClose close) onSave;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget save(TillPeriodClose c) => TextButton(
      key: ValueKey('journal-save-${c.period}'),
      onPressed: busy ? null : () => onSave(c),
      child: Text(l10n.tillJournalSaveArchive),
    );
    return RecordsTable<TillPeriodClose>(
      tableId: 'till-journal-closes',
      rows: rows,
      keyOf: (c) => c.period,
      searchText: (c) => '${c.period} ${_periodName(context, c.period)}',
      onOpen: (_) {},
      empty: Text(l10n.tillJournalNoClose, key: const ValueKey('journal-no-close')),
      columns: [
        RecordColumn(
          id: 'period',
          label: l10n.invoiceRegisterPeriodColumn,
          flex: 2,
          cell: (context, c) => Text(_periodName(context, c.period), key: ValueKey('journal-close-${c.period}')),
          sortKey: (c) => c.period,
        ),
        RecordColumn(id: 'state', label: l10n.invoiceRegisterStatus, flex: 2, cell: (context, c) => _Signed(close: c)),
        RecordColumn(id: 'archive', label: l10n.myReservationsColumnActions, flex: 2, cell: (context, c) => save(c)),
      ],
      cardBuilder: (context, c) => KitCard(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_periodName(context, c.period), key: ValueKey('journal-close-${c.period}'), style: Theme.of(context).textTheme.titleSmall),
                  const FormGap.small(),
                  _Signed(close: c),
                ],
              ),
            ),
            save(c),
          ],
        ),
      ),
    );
  }
}

/// Whether a closed period is signed, as a worded chip.
class _Signed extends StatelessWidget {
  const _Signed({required this.close});

  final TillPeriodClose close;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: StatusChip(
        label: close.signed ? l10n.tillJournalSigned : l10n.tillJournalWaitsSignature,
        tone: close.signed ? StatusTone.ok : StatusTone.warn,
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

/// #4930 -- why an archive is not fiscal evidence, in the reader's words: the first fault, grouped by what it means.
String _evidenceReason(AppLocalizations l10n, TillJournalEvidenceFault fault) => switch (fault) {
  TillJournalEvidenceFault.structure => l10n.tillJournalEvidenceStructure,
  TillJournalEvidenceFault.unsigned || TillJournalEvidenceFault.closeUnsigned => l10n.tillJournalEvidenceUnsigned,
  TillJournalEvidenceFault.badSignature ||
  TillJournalEvidenceFault.unknownKey ||
  TillJournalEvidenceFault.untrustedKey => l10n.tillJournalEvidenceKeys,
  TillJournalEvidenceFault.noClose || TillJournalEvidenceFault.boundsNotStated => l10n.tillJournalEvidenceNoBounds,
  TillJournalEvidenceFault.boundsMismatch ||
  TillJournalEvidenceFault.periodMismatch ||
  TillJournalEvidenceFault.countMismatch ||
  TillJournalEvidenceFault.totalsMismatch => l10n.tillJournalEvidenceMismatch,
};
