// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The accounting page asks whether a period adds up. The check reads a lot, so it runs only when the person asks for it;
// what it answered stays on the page until the person asks again, or until a movement of the bank became something else,
// and then says whether anything changed in between.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/features/enabled_feature_keys.dart';
import '../../../../core/help/help_anchors_money.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_date_picker.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../providers/business_day_provider.dart';
import '../../providers/money_workspace_seam.dart';
import '../../providers/period_check_providers.dart';
import 'order_payments_left_out_section.dart';
import 'period_check_again.dart';
import 'period_check_result.dart';
import 'till_sales_left_out_section.dart';
import 'vat_left_out_section.dart';

/// The permission the server asks for, by its name in the role matrix.
const String _seesFinances = 'viewFinances';

/// How many years back a period can start.
const int _yearsBack = 10;

/// The section of the accounting page that checks a period: nothing where the business keeps no book, or where the
/// person may not see the finances.
class PeriodCheckPanel extends ConsumerStatefulWidget {
  const PeriodCheckPanel({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  ConsumerState<PeriodCheckPanel> createState() => _PeriodCheckPanelState();
}

class _PeriodCheckPanelState extends ConsumerState<PeriodCheckPanel> {
  /// The period the person chose; null means the month before this one.
  DateTimeRange? _chosen;

  /// The issuer the person chose; null means the default site.
  String? _siteId;
  PeriodCheck? _check;

  /// When the check before the shown one was read, and whether the books changed since; null after a first check.
  ({DateTime readAt, bool changed})? _since;

  /// The issuer the last question was about, and what the bank's movements were then.
  String? _asked;
  Object? _bank;
  bool _running = false;
  bool _failed = false;

  /// Counts the questions asked: an answer to an earlier one is dropped.
  int _question = 0;

  @override
  void didUpdateWidget(PeriodCheckPanel old) {
    super.didUpdateWidget(old);
    if (old.workspaceId == widget.workspaceId) return;
    _chosen = null;
    _siteId = null;
    _forget();
  }

  /// Drops the answer: it is about another business, period or issuer than the one shown now.
  void _forget() {
    _question++;
    _check = null;
    _since = null;
    _asked = null;
    _running = false;
    _failed = false;
  }

  /// The chosen period, or the whole month before the business's today.
  DateTimeRange get _period {
    if (_chosen case final chosen?) return chosen;
    final day = ref.read(businessDayProvider);
    return DateTimeRange(
      start: DateTime(day.year, day.month - 1),
      end: DateTime(day.year, day.month, 0),
    );
  }

  /// Lets the person choose another period, up to the end of the business's year; the answer to the one before is
  /// dropped.
  Future<void> _choosePeriod() async {
    final period = _period;
    final picked = await showAppDateRangePicker(
      context: context,
      firstDate: DateTime(period.end.year - _yearsBack),
      lastDate: DateTime(ref.read(businessDayProvider).year, 12, 31),
      initialDateRange: period,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _forget();
      _chosen = picked;
    });
  }

  /// Runs the check for [siteId] and keeps its answer. A failure is said on the page and traced.
  Future<void> _run(String siteId) async {
    final question = ++_question;
    _asked = siteId;
    _bank = ref.read(periodCheckChangeProvider);
    final before = _check;
    final period = _period;
    setState(() {
      _running = true;
      _failed = false;
    });
    PeriodCheck? answer;
    try {
      answer = await ref
          .read(periodCheckReaderProvider)
          .read(widget.workspaceId, siteId, period.start, period.end);
    } on Object catch (e, st) {
      TraceLogger.instance.error(
        'money',
        'the check of a period could not be read',
        error: e,
        stackTrace: st,
      );
    }
    if (!mounted || question != _question) return;
    setState(() {
      _running = false;
      _failed = answer == null;
      _since = answer == null || before == null
          ? null
          : (readAt: before.readAt, changed: before.digest != answer.digest);
      _check = answer;
    });
  }

  @override
  Widget build(BuildContext context) {
    final book = featureOn(
      ref.watch(enabledFeatureKeysProvider),
      accountingBookKey,
      byDefault: false,
    );
    if (!book ||
        !ref
            .watch(myPermissionsProvider)
            .any((p) => p.wireName == _seesFinances)) {
      return const SizedBox.shrink();
    }
    final l = context.l10n;
    final theme = Theme.of(context);
    // the month before follows the business's midnight
    ref.watch(businessDayProvider);
    // card sales the bank paid since then no longer wait. Watched and not listened to: a page under another one hears of
    // it once it is seen again, so a person who works through many movements asks for one answer.
    final bank = ref.watch(periodCheckChangeProvider);
    if (_asked case final siteId? when !identical(bank, _bank)) {
      _bank = bank;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _asked == siteId) unawaited(_run(siteId));
      });
    }
    final sites = ref.watch(sitesProvider).settled;
    final site =
        sites?.where((s) => s.id == _siteId).firstOrNull ??
        sites?.where((s) => s.isDefault).firstOrNull ??
        sites?.firstOrNull;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: KitCard(
        child: Column(
          key: const ValueKey('period-check'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      l.periodCheckTitle,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ),
                HelpDot(
                  l.periodCheckTitle,
                  anchor: MoneyHelpAnchor.moneyPeriodCheck,
                ),
              ],
            ),
            Text(l.periodCheckIntro, style: theme.textTheme.bodySmall),
            const SizedBox(height: AppSpacing.sm),
            if (sites != null && site == null)
              Text(l.booksNoSite, key: const ValueKey('period-check-no-site'))
            else if (site == null)
              ?readsStandIn(ref, [sitesProvider], settled: true)
            else ...[
              if (sites!.length > 1) ...[
                AppDropdownField<String>(
                  key: const ValueKey('period-check-site'),
                  label: l.bookIssuer,
                  value: site.id,
                  items: [for (final s in sites) (s.id, s.name)],
                  onChanged: (id) => setState(() {
                    _forget();
                    _siteId = id;
                  }),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              _actions(site.id),
              ..._answer(
                siteId: site.id,
                siteName: sites.length > 1 ? site.name : null,
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// The period, which opens the calendar, and the button that runs the check.
  Widget _actions(String siteId) {
    final l = context.l10n;
    final format = appFormatOf(context);
    final period = _period;
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Tooltip(
          message: l.periodCheckPeriodChange,
          child: OutlinedButton.icon(
            key: const ValueKey('period-check-period'),
            onPressed: _running ? null : _choosePeriod,
            icon: const Icon(Icons.date_range_outlined),
            label: Text(
              l.bankPreviewPeriodValue(
                format.calendarDay(period.start),
                format.calendarDay(period.end),
              ),
            ),
          ),
        ),
        FilledButton(
          key: const ValueKey('period-check-run'),
          onPressed: _running ? null : () => _run(siteId),
          child: Text(_check == null ? l.periodCheckRun : l.periodCheckAgain),
        ),
      ],
    );
  }

  /// What the last question brought: nothing yet, the wait, the failure, or the check for [siteId]. [siteName] is given
  /// where there are more sites: the check then says what covers only this one.
  List<Widget> _answer({required String siteId, required String? siteName}) {
    final l = context.l10n;
    final format = appFormatOf(context);
    return [
      if (_running || _failed || _check != null)
        const SizedBox(height: AppSpacing.md),
      if (_running)
        Semantics(
          liveRegion: true,
          child: Text(
            l.periodCheckRunning,
            key: const ValueKey('period-check-running'),
          ),
        )
      else if (_failed) ...[
        PeriodCheckAgain(
          key: const ValueKey('period-check-failed'),
          text: l.periodCheckFailed,
          onRun: () => _run(siteId),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const ValueKey('period-check-shorter'),
            onPressed: _choosePeriod,
            child: Text(l.periodCheckShorter),
          ),
        ),
      ] else if (_check case final check?) ...[
        if (_since case final since?) ...[
          Text(
            since.changed
                ? l.periodCheckChanged(format.dateTime(since.readAt))
                : l.periodCheckUnchanged(format.dateTime(since.readAt)),
            key: ValueKey(
              since.changed ? 'period-check-changed' : 'period-check-unchanged',
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        // beside the result, also a clean one: the check reads the books, and some of the till's sales may not be in them
        TillSalesLeftOutSection(
          books: true,
          period: (workspaceId: widget.workspaceId, from: _period.start, to: _period.end, issuerSiteId: siteId),
        ),
        // the bills without entry for want of their VAT, each with the way to state it
        VatLeftOutSection(workspaceId: widget.workspaceId, start: _period.start, end: _period.end),
        // the payments on orders without a document; the check is run again after a deposit invoice was made for one
        OrderPaymentsLeftOutSection(
          period: (workspaceId: widget.workspaceId, from: _period.start, to: _period.end),
          onMade: () => _run(siteId),
        ),
        PeriodCheckResult(
          check: check,
          siteName: siteName,
          onOpen: (path) => openRecordOver(context, path),
        ),
      ],
    ];
  }
}
