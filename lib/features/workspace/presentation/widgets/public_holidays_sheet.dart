// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1274 — the year's public holidays, previewed before anything is written.
//
// Generation is never automatic and never silent: an owner picks a year,
// sees exactly which dates would become closure days, and confirms. The
// server decides the dates and the refusals; this sheet only renders the
// answer and sends it back with `apply: true`.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/country_names.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/closure_reason_words.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/loading_view.dart';
import '../../application/closure_day_refusal.dart';
import '../../application/generate_public_holidays.dart';
import '../../domain/public_holidays.dart';
import '../../domain/workspace_feature.dart';
import '../../providers/holiday_import_providers.dart';
import '../../providers/workspace_providers.dart';
import 'holiday_import_sheet.dart';

Future<void> showPublicHolidaysSheet(
  BuildContext context,
  PublicHolidayGeneration command,
) =>
    showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PublicHolidaysSheet(command: command),
    );

class _PublicHolidaysSheet extends ConsumerStatefulWidget {
  const _PublicHolidaysSheet({required this.command});

  /// The decision, handed in. This widget renders an answer and asks for
  /// a confirmation; it does not know what a repository is (#1234).
  final PublicHolidayGeneration command;

  @override
  ConsumerState<_PublicHolidaysSheet> createState() =>
      _PublicHolidaysSheetState();
}

class _PublicHolidaysSheetState extends ConsumerState<_PublicHolidaysSheet> {
  late int _year = ref.read(clockProvider).now().year;
  HolidayGeneration? _preview;
  bool _busy = false;

  /// Whether the app has no list for the country of this business, whatever the year.
  bool _noList = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    setState(() => _busy = true);
    try {
      final preview = await widget.command.preview(
        workspaceId: workspace.id,
        country: workspace.countryCode,
        year: _year,
      );
      if (!mounted) return;
      setState(() => _preview = preview);
    } on Object catch (e, st) {
      if (noHolidayList(e)) {
        _noList = true; // drawn with the end of the wait, below
        return;
      }
      debugPrint('preview public holidays failed: $e\n$st');
      TraceLogger.instance.error('workspace', 'preview public holidays failed',
          error: e, stackTrace: st);
      if (!mounted) return;
      setState(() => _preview = HolidayGeneration.empty);
      AppSnack.error(
        context,
        context.l10n.workspaceGenericError,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _apply() async {
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      final result = await widget.command.apply(
        workspaceId: workspace.id,
        country: workspace.countryCode,
        year: _year,
      );
      ref.invalidate(workspaceContextProvider); // #2561 L4: the calendar is the context's
      if (!mounted) return;
      // the days that were there before are left as they are: the person reads how many of each
      final left = result.days.where((d) => d.present).length;
      AppSnack.success(
        context,
        left == 0 ? l10n.publicHolidaysCreated(result.created) : l10n.publicHolidaysCreatedAndLeft(result.created, left),
      );
      Navigator.of(context).pop();
    } on Object catch (e, st) {
      debugPrint('apply public holidays failed: $e\n$st');
      TraceLogger.instance.error('workspace', 'apply public holidays failed',
          error: e, stackTrace: st);
      if (!mounted) return;
      setState(() => _busy = false);
      if (closedAlready(e)) {
        // somebody made one of the days a closure day meanwhile: the list is read again
        unawaited(savedTo(ref, const ['closure_days']));
        AppSnack.error(context, l10n.publicHolidaysJustAdded);
        unawaited(_load());
        return;
      }
      AppSnack.error(
        context,
        l10n.workspaceGenericError,
      );
    }
  }

  void _shiftYear(int by) {
    setState(() {
      _year += by;
      _preview = null;
    });
    unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    if (_noList) return _NoHolidayList(country: ref.watch(currentWorkspaceProvider).value?.countryCode ?? '');
    final l10n = context.l10n;
    final preview = _preview;
    final creatable = preview?.creatable.length ?? 0;
    // Hoisted out of the widget: the no-hard-coded-strings lint matches
    // the Text constructor followed by a quote — including inside a
    // comment, which is how this one first failed — and a year is a
    // number rather than a phrase to translate.
    final yearLabel = '$_year';

    return SafeArea(
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Flexible(
                child: Text(
                  l10n.publicHolidaysSheetTitle,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              const Spacer(),
              IconButton(
                key: const ValueKey('holidays-year-previous'),
                tooltip: MaterialLocalizations.of(context).previousMonthTooltip,
                icon: const Icon(Icons.chevron_left),
                onPressed: _busy ? null : () => _shiftYear(-1),
              ),
              Text(yearLabel, style: Theme.of(context).textTheme.titleMedium),
              IconButton(
                key: const ValueKey('holidays-year-next'),
                tooltip: MaterialLocalizations.of(context).nextMonthTooltip,
                icon: const Icon(Icons.chevron_right),
                onPressed: _busy ? null : () => _shiftYear(1),
              ),
            ]),
            const SizedBox(height: AppSpacing.sm),
            if (preview != null && preview.lockedMonths.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Text(
                  l10n.publicHolidaysLockedMonths(
                        preview.lockedMonths.join(', '),
                      ),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            Flexible(
              child: switch (preview) {
                null => const LoadingView(),
                final p when p.days.isEmpty => Text(
                    l10n.publicHolidaysPreviewNone,
                  ),
                final p => ListView(
                    shrinkWrap: true,
                    children: [
                      for (final d in p.days)
                        ListTile(
                          key: ValueKey('holidays-day-${d.key}'),
                          dense: true,
                          leading: Icon(d.locked
                              ? Icons.lock_outline
                              : d.present
                                  ? Icons.check
                                  : Icons.event_busy_outlined),
                          title: Text(closureReasonText(l10n, d.key)),
                          subtitle: Text(appFormatOf(context).dates(DateShape.longDate).format(d.day)),
                          trailing: d.locked
                              ? Text(l10n.publicHolidaysLocked)
                              : d.present
                                  ? Text(l10n.publicHolidaysPresent)
                                  : null,
                        ),
                    ],
                  ),
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            FilledButton(
              key: const ValueKey('holidays-confirm'),
              onPressed: _busy || creatable == 0 ? null : _apply,
              child: Text(
                creatable == 0
                    ? (l10n.publicHolidaysNothingToCreate)
                    : (l10n.publicHolidaysConfirm(creatable)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Said instead of an empty year where the app has no list for [country]: the days come from the import where that is used,
/// otherwise a person adds them on the page behind this sheet.
class _NoHolidayList extends ConsumerWidget {
  const _NoHolidayList({required this.country});

  final String country;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final imports = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.holidayImport);
    return SafeArea(
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
          key: const ValueKey('holidays-no-list'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.publicHolidaysSheetTitle, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: AppSpacing.sm),
            Text(l10n.publicHolidaysNoList(localizedCountryName(l10n, country))),
            const SizedBox(height: AppSpacing.sm),
            Text(imports ? l10n.publicHolidaysNoListImport : l10n.publicHolidaysNoListByHand),
            const SizedBox(height: AppSpacing.md),
            FilledButton(
              key: const ValueKey('holidays-no-list-next'),
              onPressed: () {
                final page = Navigator.of(context);
                final command = imports ? ref.read(publicHolidayImportProvider) : null;
                page.pop();
                if (command != null) unawaited(showHolidayImportSheet(page.context, command));
              },
              child: Text(imports ? l10n.holidayImportAction : MaterialLocalizations.of(context).okButtonLabel),
            ),
          ],
        ),
      ),
    );
  }
}
