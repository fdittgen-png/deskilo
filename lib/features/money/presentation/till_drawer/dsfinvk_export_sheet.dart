// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4370, #4934 -- the till data of a German business for the tax office: a period, the TSE provider's export attached
// as supplied (picked or dropped), and the export written in the DSFinV-K version of each record's recording date,
// saved as one file and recorded with its fingerprint (a repeat of the same bytes is said). The registration sheet
// (§ 146a(4) AO) lists the tills and the TSEs from the stored facts, to copy: the operator reports them through ELSTER,
// the app submits nothing. Days and times are the business's own calendar, never the device's.
import 'package:file_selector/file_selector.dart' show XFile, XTypeGroup;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/files/file_drop.dart';
import '../../../../core/files/file_picker.dart';
import '../../../../core/files/file_saver.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/business_calendar.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/trace/tse_refusal.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/dsfinvk/dsfinvk_export.dart';
import '../../domain/dsfinvk/dsfinvk_port.dart';
import '../../providers/business_day_provider.dart';
import '../../providers/till_drawer_providers.dart';

const _providerExport = XTypeGroup(label: 'TSE', extensions: ['tar', 'zip']);

/// Opens the export of the business [workspaceId]; [software] names the release that writes it.
Future<void> showDsfinvkExportSheet(BuildContext context, {required String workspaceId, required String software}) =>
    showTask<void>(context, size: TaskSize.standard, builder: (_) => _DsfinvkSheet(workspaceId: workspaceId, software: software));

/// The registration sheet of [r] as lines to copy; [day] writes a date.
List<String> _registrationLines(AppLocalizations l10n, TseRegistration r, String Function(DateTime) day) => [
  r.business,
  for (final t in r.tills) l10n.dsfinvkRegTill(t.name, t.start == null ? '' : day(t.start!), t.end == null ? l10n.dsfinvkRegInUse : day(t.end!)),
  for (final u in r.units)
    l10n.dsfinvkRegTse(u.serial, r.type, u.start == null ? '' : day(u.start!), u.end == null ? l10n.dsfinvkRegInUse : day(u.end!)),
  for (final c in r.certifications) l10n.dsfinvkRegCertification(c),
];

/// What the sheet holds and does: the period, the provider's export, whether it is busy, what it said, the
/// registration lines; its readers listen to it.
class _Export extends ChangeNotifier {
  _Export({required this.ref, required this.workspaceId, required this.software, required DateTime day})
    : to = day,
      from = DateTime(day.year, day.month);

  /// The sheet's scope, whose providers it reads.
  final WidgetRef ref;
  final String workspaceId;
  final String software;
  DateTime? from;
  DateTime? to;
  DsfinvkProviderExport? provider;
  bool busy = false;
  String said = '';
  List<String> registration = const [];

  void period({DateTime? from, DateTime? to}) {
    this.from = from ?? this.from;
    this.to = to ?? this.to;
    notifyListeners();
  }

  Future<void> take(XFile file) async {
    final bytes = await file.readAsBytes();
    provider = (name: file.name, bytes: bytes);
    notifyListeners();
  }

  Future<void> attach() async {
    final file = await ref.read(filePickerProvider)(_providerExport);
    if (file != null) await take(file);
  }

  Future<void> export(AppLocalizations l10n) async {
    final (from, to, provider) = (this.from, this.to, this.provider);
    if (from == null || to == null || to.isBefore(from) || to.difference(from).inDays > 366) {
      said = l10n.dsfinvkPeriodInvalid;
      notifyListeners();
      return;
    }
    busy = true;
    notifyListeners();
    var words = l10n.dsfinvkNotExported;
    try {
      final port = ref.read(dsfinvkPortProvider);
      final period = await port.period(workspaceId, from: from, to: to);
      final archive = dsfinvkExport(period, software: software, provider: provider);
      final saved = await ref.read(typedFileSaverProvider)(bytes: archive.bytes, fileName: 'dsfinvk_${dsfinvkDay(from)}_${dsfinvkDay(to)}.zip');
      // a file that was not saved is no export: nothing is recorded
      if (saved is! SaveFailed) {
        final recorded = await port.record(workspaceId, (from: from, to: to, versions: archive.versions, sha256: archive.sha256,
            bytes: archive.bytes.length, files: archive.files, providerExport: provider != null));
        words = [
          l10n.dsfinvkExported(archive.versions.map((v) => v.id).join(' + '), '${archive.files}', archive.sha256.substring(0, 16)),
          if (archive.unclosed > 0) l10n.dsfinvkUnclosed(archive.unclosed),
          if (recorded.repeated) l10n.dsfinvkRepeated,
        ].join('\n');
      }
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the DSFinV-K export was not made', error: e, stackTrace: st);
      if (isTillSessionsOpen(e)) words = l10n.dsfinvkCloseTills;
    }
    busy = false;
    said = words;
    notifyListeners();
  }

  Future<void> register(AppLocalizations l10n, String Function(DateTime) date) async {
    final calendar = ref.read(businessCalendarProvider);
    try {
      final r = await ref.read(dsfinvkPortProvider).registration(workspaceId);
      registration = _registrationLines(l10n, r, (d) => date(businessDayOf(calendar, d)));
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the registration facts were not read', error: e, stackTrace: st);
      said = l10n.dsfinvkNotExported;
    }
    notifyListeners();
  }
}

class _DsfinvkSheet extends ConsumerStatefulWidget {
  const _DsfinvkSheet({required this.workspaceId, required this.software});

  final String workspaceId;
  final String software;

  @override
  ConsumerState<_DsfinvkSheet> createState() => _DsfinvkSheetState();
}

class _DsfinvkSheetState extends ConsumerState<_DsfinvkSheet> {
  late final _Export _export = _Export(
    ref: ref,
    workspaceId: widget.workspaceId,
    software: widget.software,
    day: ref.read(businessDayProvider),
  );

  @override
  void dispose() {
    _export.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    return ListenableBuilder(listenable: _export, builder: (context, _) => _body(context, l10n, format.date));
  }

  Widget _body(BuildContext context, AppLocalizations l10n, String Function(DateTime) date) {
    final f = _export;
    return FileDropZone(
      typeGroup: _providerExport,
      enabled: !f.busy,
      onFile: f.take,
      child: SingleChildScrollView(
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
            AppDateField(key: const ValueKey('dsfinvk-from'), label: l10n.dsfinvkFrom, value: f.from, isRequired: true,
                onChanged: (read) => f.period(from: read.date)),
            const FormGap(),
            AppDateField(key: const ValueKey('dsfinvk-to'), label: l10n.dsfinvkTo, value: f.to, isRequired: true,
                onChanged: (read) => f.period(to: read.date)),
            const FormGap(),
            OutlinedButton.icon(key: const ValueKey('dsfinvk-attach'), icon: const Icon(Icons.attach_file), onPressed: f.busy ? null : f.attach,
                label: Text(f.provider == null ? l10n.dsfinvkAttach : l10n.dsfinvkAttached(f.provider!.name))),
            const FormGap(),
            FilledButton(key: const ValueKey('dsfinvk-export'), onPressed: f.busy ? null : () => f.export(l10n), child: Text(l10n.calendarDeskExport)),
            if (f.said.isNotEmpty) Padding(padding: const EdgeInsets.only(top: AppSpacing.sm), child: Text(f.said, key: const ValueKey('dsfinvk-said'))),
            const FormGap(),
            TextButton(key: const ValueKey('dsfinvk-registration'), onPressed: () => f.register(l10n, date), child: Text(l10n.dsfinvkRegistration)),
            if (f.registration.isNotEmpty) ...[
              Text(l10n.dsfinvkRegistrationIntro),
              for (final line in f.registration) Text(line),
              TextButton.icon(key: const ValueKey('dsfinvk-registration-copy'), icon: const Icon(Icons.copy),
                  onPressed: () => Clipboard.setData(ClipboardData(text: f.registration.join('\n'))), label: Text(l10n.dsfinvkRegCopy)),
            ],
          ],
        ),
      ),
    );
  }
}
