// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2051 — the year's public holidays from the open-data source, every day
// a checkbox, imported only on confirmation.
//
// The source lists the days; the server says which are locked (invoiced
// month) or already there; the owner unticks the days the space stays
// open. The apply sends exactly the ticked days, and the server applies
// its rules to them again. #5119 — a re-import of the same year and region
// names the days the source renamed, dropped or listed twice, and the
// coverage the import cannot vouch for is said, never shown as no days.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/import_public_holidays.dart';
import '../../domain/holiday_import.dart';
import '../../domain/holiday_regions.dart';
import '../../domain/public_holidays.dart';
import '../../domain/workspace_feature.dart';
import '../../providers/holiday_import_providers.dart';
import '../../providers/workspace_providers.dart';
import 'holiday_import_review.dart';

/// The entry on the Availability screen; absent unless holidayImport is
/// effective. The sheet is handed the decision (ADR 0024).
class HolidayImportTile extends ConsumerWidget {
  const HolidayImportTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.holidayImport);
    if (!on) return const SizedBox.shrink();
    final l10n = context.l10n;
    return ListTile(
      key: const ValueKey('availability-holiday-import'),
      leading: const Icon(Icons.cloud_download_outlined),
      title: Text(
        l10n.holidayImportAction,
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => showHolidayImportSheet(
        context,
        ref.read(publicHolidayImportProvider),
      ),
    );
  }
}

/// Opens the import of public holidays with [command], the decision it shows.
Future<void> showHolidayImportSheet(
  BuildContext context,
  PublicHolidayImport command,
) => showAppSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _HolidayImportSheet(command: command),
);

class _HolidayImportSheet extends ConsumerStatefulWidget {
  const _HolidayImportSheet({required this.command});

  final PublicHolidayImport command;

  @override
  ConsumerState<_HolidayImportSheet> createState() => _HolidayImportSheetState();
}

String _dayKey(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

class _HolidayImportSheetState extends ConsumerState<_HolidayImportSheet> {
  late int _year = ref.read(clockProvider).now().year;
  List<ImportedHoliday>? _all;
  String? _region;
  HolidayReimport? _verdict;
  final Set<String> _kept = {};
  bool _busy = false;
  bool _unavailable = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  List<ImportedHoliday> get _shown => holidaysFor(_all ?? const [], _region);

  HolidayImportScope get _scope =>
      PublicHolidayImport.scopeOf(_year, _region);

  Map<String, HolidayVerdict> get _byDay => {
    for (final d in _verdict?.days ?? const <HolidayVerdict>[])
      _dayKey(d.day): d,
  };

  bool _offerable(ImportedHoliday d) {
    final v = _byDay[_dayKey(d.day)];
    return v != null && holidayOfferable(v);
  }

  Future<void> _load() async {
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    setState(() {
      _busy = true;
      _unavailable = false;
    });
    try {
      final all = await widget.command.fetch(workspace.countryCode, _year);
      if (!mounted) return;
      _all = all;
      if (_region != null && !holidayRegions(all).contains(_region)) {
        _region = null;
      }
    } on Object catch (e, st) {
      // HolidaySourceUnavailable, or anything else the source threw: the
      // owner is told the source is unreachable, never shown an empty
      // year.
      TraceLogger.instance.error(
        'workspace',
        'holiday source unavailable',
        error: e,
        stackTrace: st,
      );
      if (mounted) {
        setState(() {
          _unavailable = true;
          _busy = false;
        });
      }
      return;
    }
    await _preview();
  }

  /// The server's verdict on the days shown; every offerable day starts
  /// ticked.
  Future<void> _preview() async {
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null || !mounted) return;
    setState(() => _busy = true);
    final l10n = context.l10n;
    await runGuarded(
      context,
      domain: 'workspace',
      message: 'preview holiday import failed',
      errorText:
          l10n.holidayImportFailed,
      action: () async {
        final verdict = await widget.command.preview(
          workspace.id,
          _scope,
          holidaysInScope(_all ?? const [], _region),
        );
        if (!mounted) return;
        setState(() {
          _verdict = verdict;
          _kept
            ..clear()
            ..addAll([
              for (final v in verdict.days)
                if (holidayTickedByDefault(v, reimport: verdict.isReimport))
                  _dayKey(v.day),
            ]);
        });
      },
    );
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _setRegion(String? region) async {
    setState(() => _region = region);
    await _preview();
  }

  Future<void> _apply() async {
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    final l10n = context.l10n;
    final scope = _scope;
    final listed = holidaysInScope(_all ?? const [], _region);
    bool kept(ImportedHoliday d) =>
        _offerable(d) && _kept.contains(_dayKey(d.day));
    setState(() => _busy = true);
    HolidayReimport? result;
    final done = await runGuarded(
      context,
      domain: 'workspace',
      message: 'apply holiday import failed',
      errorText:
          l10n.holidayImportFailed,
      action: () async {
        result = await widget.command.apply(workspace.id, scope, listed, kept);
      },
    );
    if (!mounted) return;
    final applied = result;
    if (!done || applied == null) {
      setState(() => _busy = false);
      return;
    }
    ref.invalidate(workspaceContextProvider); // #2561 L4: the calendar is the context's
    AppSnack.success(
      context,
      [
        l10n.publicHolidaysCreated(applied.created),
        if (applied.updated > 0) l10n.holidayImportRenamed(applied.updated),
      ].join(' · '),
    );
    Navigator.of(context).pop();
  }

  void _shiftYear(int by) {
    setState(() {
      _year += by;
      _all = null;
      _verdict = null;
    });
    unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toString();
    final all = _all;
    final verdict = _verdict;
    final regions = holidayRegions(all ?? const []);
    final country =
        ref.watch(currentWorkspaceProvider).value?.countryCode ?? '';
    final yearLabel = '$_year';
    final source =
        l10n.holidayImportSource(holidaySourceName);

    return SafeArea(
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    l10n.publicHolidaysSheetTitle,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                const Spacer(),
                IconButton(
                  key: const ValueKey('holiday-import-year-previous'),
                  tooltip: MaterialLocalizations.of(context)
                      .previousMonthTooltip,
                  icon: const Icon(Icons.chevron_left),
                  onPressed: _busy ? null : () => _shiftYear(-1),
                ),
                Text(yearLabel, style: theme.textTheme.titleMedium),
                IconButton(
                  key: const ValueKey('holiday-import-year-next'),
                  tooltip: MaterialLocalizations.of(context).nextMonthTooltip,
                  icon: const Icon(Icons.chevron_right),
                  onPressed: _busy ? null : () => _shiftYear(1),
                ),
              ],
            ),
            if (regions.isNotEmpty)
              AppDropdownField<String?>(
                key: const ValueKey('holiday-import-region'),
                label: l10n.holidayImportRegion,
                value: _region,
                items: [
                  (null, l10n.holidayImportNationwide),
                  // The code beside a region whose name is not the code itself.
                  for (final r in regions)
                    (r, holidayRegionName(r) == r ? r : '${holidayRegionName(r)}  $r'),
                ],
                onChanged: _busy ? null : _setRegion,
              ),
            const SizedBox(height: AppSpacing.sm),
            if (!_unavailable)
              HolidayImportReview(
                coverage: all == null
                    ? HolidayRegionCoverage.nationalOnly
                    : holidayRegionCoverage(country, all),
                verdict: verdict,
              ),
            Flexible(
              child: _unavailable
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.holidayImportUnavailable,
                          key: const ValueKey('holiday-import-unavailable'),
                        ),
                        TextButton(
                          key: const ValueKey('holiday-import-retry'),
                          onPressed: _busy ? null : _load,
                          child: Text(l10n.holidayImportRetry),
                        ),
                      ],
                    )
                  : verdict == null
                  ? const LoadingView()
                  : _shown.isEmpty
                  ? Text(
                      l10n.publicHolidaysPreviewNone,
                    )
                  : ListView(
                      shrinkWrap: true,
                      children: [
                        for (final d in _shown) _tile(d, l10n, locale),
                      ],
                    ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(source, style: theme.textTheme.bodySmall),
            const SizedBox(height: AppSpacing.sm),
            _confirmButton(l10n),
          ],
        ),
      ),
    );
  }

  /// Imports the ticked days. #5119 — a re-import with nothing new still
  /// records that the source confirmed the days already imported.
  Widget _confirmButton(AppLocalizations l10n) {
    final confirmable =
        _verdict?.days.any((v) => v.origin == HolidayOrigin.same) ?? false;
    final count = _shown
        .where((d) => _offerable(d) && _kept.contains(_dayKey(d.day)))
        .length;
    return FilledButton(
      key: const ValueKey('holiday-import-confirm'),
      onPressed: _busy || (count == 0 && !confirmable) ? null : _apply,
      child: Text(
        count > 0
            ? l10n.holidayImportConfirm(count)
            : confirmable
            ? l10n.holidayImportConfirmRefresh
            : l10n.publicHolidaysNothingToCreate,
      ),
    );
  }

  /// The region's name, its code beside it as secondary text (#2079); a
  /// code without a name is shown alone.
  Widget _tile(ImportedHoliday d, AppLocalizations l10n, String locale) {
    final key = _dayKey(d.day);
    final v = _byDay[key];
    final offerable = _offerable(d);
    final details = [
      DateFormat.yMMMMd(locale).format(d.day),
      if (d.name.isNotEmpty && d.name != d.localName) d.name,
      if (d.regions.isNotEmpty)
        sortHolidayRegions(d.regions).map(holidayRegionName).join(', '),
      if (v?.locked ?? false) l10n.publicHolidaysLocked,
      if (v != null) ?holidayOriginLabel(v, l10n),
    ].join(' · ');
    return CheckboxListTile(
      key: ValueKey('holiday-import-day-$key'),
      dense: true,
      value: offerable && _kept.contains(key),
      onChanged: !offerable || _busy
          ? null
          : (on) =>
                setState(() => on == true ? _kept.add(key) : _kept.remove(key)),
      title: Text(d.localName),
      subtitle: Text(details),
    );
  }
}
