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
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/generate_public_holidays.dart';
import '../../domain/public_holidays.dart';
import '../../providers/workspace_providers.dart';

/// The localized name of a holiday the SERVER named. The key travels
/// between the two sides; the word never does.
String _holidayName(AppLocalizations l10n, String key) =>
    switch (_Holiday.values.asNameMap()[key]) {
      _Holiday.newYear => l10n.holidayNewYear,
      _Holiday.easterMonday => l10n.holidayEasterMonday,
      _Holiday.labourDay => l10n.holidayLabourDay,
      _Holiday.victory1945 => l10n.holidayVictory1945,
      _Holiday.ascension => l10n.holidayAscension,
      _Holiday.whitMonday => l10n.holidayWhitMonday,
      _Holiday.nationalDay => l10n.holidayNationalDay,
      _Holiday.assumption => l10n.holidayAssumption,
      _Holiday.allSaints => l10n.holidayAllSaints,
      _Holiday.armistice => l10n.holidayArmistice,
      _Holiday.christmas => l10n.holidayChristmas,
      _Holiday.goodFriday => l10n.holidayGoodFriday,
      _Holiday.germanUnity => l10n.holidayGermanUnity,
      _Holiday.boxingDay => l10n.holidayBoxingDay,
      // A key this build does not know is shown as itself rather than
      // hidden: a newer server may name a day this client has no word for.
      null => key,
    };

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
      AppSnack.success(
        context,
        l10n.publicHolidaysCreated(result.created),
      );
      Navigator.of(context).pop();
    } on Object catch (e, st) {
      debugPrint('apply public holidays failed: $e\n$st');
      TraceLogger.instance.error('workspace', 'apply public holidays failed',
          error: e, stackTrace: st);
      if (!mounted) return;
      setState(() => _busy = false);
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
                          title: Text(_holidayName(l10n, d.key)),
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

/// #4418 -- the holidays the server names by key; the key is the name.
enum _Holiday {
  newYear,
  easterMonday,
  labourDay,
  victory1945,
  ascension,
  whitMonday,
  nationalDay,
  assumption,
  allSaints,
  armistice,
  christmas,
  goodFriday,
  germanUnity,
  boxingDay,
}
