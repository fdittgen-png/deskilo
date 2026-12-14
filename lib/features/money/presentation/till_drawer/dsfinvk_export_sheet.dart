// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4370, #4934 -- the till data of a German business for the tax office: a period, the TSE provider's export attached
// as supplied, and the export written in the DSFinV-K version of each record's recording date, saved as one file and
// recorded with its fingerprint (a repeat of the same bytes is said). The registration sheet (§ 146a(4) AO) lists the
// tills and the TSEs from the stored facts, to copy: the operator reports them through ELSTER, the app submits nothing.
import 'package:file_selector/file_selector.dart' show XTypeGroup;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/files/file_picker.dart';
import '../../../../core/files/file_saver.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/time/workspace_time.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/trace/tse_refusal.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/dsfinvk/dsfinvk_export.dart';
import '../../domain/dsfinvk/dsfinvk_port.dart';
import '../../providers/till_drawer_providers.dart';

/// Opens the export of the business [workspaceId]; [software] names the release that writes it.
Future<void> showDsfinvkExportSheet(BuildContext context, {required String workspaceId, required String software}) => showAppSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (_) => _DsfinvkSheet(workspaceId: workspaceId, software: software),
);

/// The registration sheet of [r] as lines to copy; [day] writes a date.
List<String> _registrationLines(AppLocalizations l10n, TseRegistration r, String Function(DateTime) day) => [
  r.business,
  for (final t in r.tills) l10n.dsfinvkRegTill(t.name, t.start == null ? '' : day(t.start!), t.end == null ? l10n.dsfinvkRegInUse : day(t.end!)),
  for (final u in r.units)
    l10n.dsfinvkRegTse(u.serial, r.type, u.start == null ? '' : day(u.start!), u.end == null ? l10n.dsfinvkRegInUse : day(u.end!)),
  for (final c in r.certifications) l10n.dsfinvkRegCertification(c),
];

class _DsfinvkSheet extends ConsumerStatefulWidget {
  const _DsfinvkSheet({required this.workspaceId, required this.software});

  final String workspaceId;
  final String software;

  @override
  ConsumerState<_DsfinvkSheet> createState() => _DsfinvkSheetState();
}

class _DsfinvkSheetState extends ConsumerState<_DsfinvkSheet> {
  DateTime? _from;
  DateTime? _to;
  DsfinvkProviderExport? _provider;
  bool _busy = false;
  String _said = '';
  List<String> _registration = const [];

  @override
  void initState() {
    super.initState();
    final today = WorkspaceTime.dateOf(ref.read(clockProvider).now());
    _to = today;
    _from = DateTime(today.year, today.month);
  }

  Future<void> _attach() async {
    final file = await ref.read(filePickerProvider)(const XTypeGroup(label: 'TSE', extensions: ['tar', 'zip']));
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (mounted) setState(() => _provider = (name: file.name, bytes: bytes));
  }

  Future<void> _export() async {
    final l10n = context.l10n;
    final (from, to) = (_from, _to);
    if (from == null || to == null || to.isBefore(from) || to.difference(from).inDays > 366) {
      setState(() => _said = l10n.dsfinvkPeriodInvalid);
      return;
    }
    setState(() => _busy = true);
    try {
      final port = ref.read(dsfinvkPortProvider);
      final period = await port.period(widget.workspaceId, from: from, to: to);
      final archive = dsfinvkExport(period, wall: WorkspaceTime.wall, software: widget.software, provider: _provider);
      final saved = await ref.read(typedFileSaverProvider)(bytes: archive.bytes, fileName: 'dsfinvk_${dsfinvkDay(from)}_${dsfinvkDay(to)}.zip');
      // a file that was not saved is no export: nothing is recorded
      if (saved is SaveFailed) {
        if (mounted) setState(() => _said = l10n.dsfinvkNotExported);
        return;
      }
      final recorded = await port.record(widget.workspaceId, (from: from, to: to, versions: archive.versions, sha256: archive.sha256,
          bytes: archive.bytes.length, files: archive.files, providerExport: _provider != null));
      if (!mounted) return;
      setState(() => _said = [
        l10n.dsfinvkExported(archive.versions.map((v) => v.id).join(' + '), '${archive.files}', archive.sha256.substring(0, 16)),
        if (archive.unclosed > 0) l10n.dsfinvkUnclosed('${archive.unclosed}'),
        if (recorded.repeated) l10n.dsfinvkRepeated,
      ].join('\n'));
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the DSFinV-K export was not made', error: e, stackTrace: st);
      if (mounted) setState(() => _said = isTillSessionsOpen(e) ? l10n.dsfinvkCloseTills : l10n.dsfinvkNotExported);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _register() async {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    try {
      final r = await ref.read(dsfinvkPortProvider).registration(widget.workspaceId);
      if (mounted) setState(() => _registration = _registrationLines(l10n, r, (d) => format.date(WorkspaceTime.dateOf(d))));
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the registration facts were not read', error: e, stackTrace: st);
      if (mounted) setState(() => _said = l10n.dsfinvkNotExported);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(child: Text(l10n.dsfinvkTitle, style: Theme.of(context).textTheme.titleLarge)),
            HelpDot(l10n.dsfinvkTitle, anchor: MoneyHelpAnchor.moneyTillDrawerDsfinvk),
          ]),
          Text(l10n.dsfinvkIntro),
          const FormGap(),
          AppDateField(key: const ValueKey('dsfinvk-from'), label: l10n.dsfinvkFrom, value: _from, isRequired: true,
              onChanged: (read) => setState(() => _from = read.date)),
          const FormGap(),
          AppDateField(key: const ValueKey('dsfinvk-to'), label: l10n.dsfinvkTo, value: _to, isRequired: true,
              onChanged: (read) => setState(() => _to = read.date)),
          const FormGap(),
          OutlinedButton.icon(key: const ValueKey('dsfinvk-attach'), icon: const Icon(Icons.attach_file), onPressed: _busy ? null : _attach,
              label: Text(_provider == null ? l10n.dsfinvkAttach : l10n.dsfinvkAttached(_provider!.name))),
          const FormGap(),
          FilledButton(key: const ValueKey('dsfinvk-export'), onPressed: _busy ? null : _export, child: Text(l10n.dsfinvkExport)),
          if (_said.isNotEmpty) Padding(padding: const EdgeInsets.only(top: AppSpacing.sm), child: Text(_said, key: const ValueKey('dsfinvk-said'))),
          const FormGap(),
          TextButton(key: const ValueKey('dsfinvk-registration'), onPressed: _register, child: Text(l10n.dsfinvkRegistration)),
          if (_registration.isNotEmpty) ...[
            Text(l10n.dsfinvkRegistrationIntro),
            for (final line in _registration) Text(line),
            TextButton.icon(key: const ValueKey('dsfinvk-registration-copy'), icon: const Icon(Icons.copy),
                onPressed: () => Clipboard.setData(ClipboardData(text: _registration.join('\n'))), label: Text(l10n.dsfinvkRegCopy)),
          ],
        ],
      ),
    );
  }
}
