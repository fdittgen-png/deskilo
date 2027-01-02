// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/fact_line.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../workspace/providers/business_date_provider.dart' show businessDateOfProvider;
import '../../domain/book_period_days.dart';
import '../../providers/book_period_providers.dart';
import '../../providers/business_day_provider.dart';
import 'accounting_export_sheet.dart' show accountingFormatNameOf;
import 'closing_warnings.dart';
import 'premises_lease_dialogs.dart';

Future<void> showBookPeriodsSheet(
  BuildContext context,
  String workspaceId, {
  required bool isOwner,
}) => showTask<void>(
  context,
  size: TaskSize.standard,
  builder: (_) => BookPeriodsView(workspaceId: workspaceId, isOwner: isOwner),
);

/// The Money door to the periods of the books and the export log.
class BookPeriodsButton extends StatelessWidget {
  const BookPeriodsButton({
    required this.workspaceId,
    required this.isOwner,
    super.key,
  });

  final String workspaceId;
  final bool isOwner;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      key: const ValueKey('book-periods-button'),
      onPressed: () =>
          showBookPeriodsSheet(context, workspaceId, isOwner: isOwner),
      icon: const Icon(Icons.lock_clock_outlined),
      label: Text(context.l10n.bookPeriodsTitle),
    );
  }
}

/// A period with its days, how it stands, who closed it and the door to open it again.
class _PeriodCard extends ConsumerWidget {
  const _PeriodCard({required this.period, required this.onReopen});

  final BookPeriod period;

  /// Asks for the reason and reopens the period; null for whoever may not.
  final VoidCallback? onReopen;

  /// Who closed a period, and the business's [day] of it; the day alone where nobody is named.
  String _closedLine(BuildContext context, String name, DateTime day) {
    final on = appFormatOf(context).dates(DateShape.date).format(day);
    return name.isEmpty ? context.l10n.bookPeriodsClosedOn(on) : context.l10n.bookPeriodsClosedBy(name, on);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final p = period;
    return Card(
      key: ValueKey('book-period-${p.id}'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${appFormatOf(context).dates(DateShape.date).format(p.from)} – ${appFormatOf(context).dates(DateShape.date).format(p.to)}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              p.closed
                  ? (p.reason == BookPeriodReason.vatFiled
                        ? l10n.bookPeriodsClosedVat
                        : l10n.bookPeriodsClosedOwner)
                  : l10n.bookPeriodsReopened(p.reopenReason),
              key: ValueKey('book-period-state-${p.id}'),
            ),
            if (p.closedAt case final at? when p.closed)
              Text(
                _closedLine(context, p.closedBy, ref.watch(businessDateOfProvider)(at)),
                key: ValueKey('book-period-by-${p.id}'),
              ),
            if (onReopen != null && p.closed)
              TextButton(
                key: ValueKey('book-period-reopen-${p.id}'),
                onPressed: onReopen,
                child: Text(l10n.bookPeriodsReopen),
              ),
          ],
        ),
      ),
    );
  }
}

/// The closed periods with the doors to close and reopen (for an owner), and
/// the log of the files handed to the accountant.
@visibleForTesting
class BookPeriodsView extends ConsumerWidget {
  const BookPeriodsView({
    required this.workspaceId,
    required this.isOwner,
    super.key,
  });

  final String workspaceId;
  final bool isOwner;

  Future<void> _change(
    BuildContext context,
    WidgetRef ref,
    Future<bool?> Function() dialog,
  ) async {
    if (await dialog() != true) return;
    ref.invalidate(bookPeriodsProvider(workspaceId));
    if (context.mounted) AppSnack.success(context, context.l10n.bookPeriodsSaved);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final overview = ref.watch(bookPeriodsProvider(workspaceId));
    final periods = overview.settled?.periods;
    // what can be closed follows from what is closed already: before that is read there is nothing to propose
    final days = periods == null
        ? null
        : BookPeriodDays.of(periods, ref.watch(businessDayProvider));
    return SheetShell(
      title: l10n.bookPeriodsTitle,
      children: [
        Text(l10n.bookPeriodsIntro, style: Theme.of(context).textTheme.bodySmall),
        if (isOwner)
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              key: const ValueKey('book-period-close'),
              onPressed: days == null || days.nothingToClose
                  ? null
                  : () => _change(
                      context,
                      ref,
                      () => _showCloseDialog(context, workspaceId, days),
                    ),
              icon: const Icon(Icons.lock_outline),
              label: Text(l10n.bookPeriodsClose),
            ),
          ),
        if (isOwner && days != null && days.nothingToClose)
          Text(
            l10n.bookPeriodsNothingYet(appFormatOf(context).dates(DateShape.date).format(days.closableFrom)),
            key: const ValueKey('book-period-nothing-yet'),
          ),
        overview.when(
          loading: () => const LoadingView(),
          error: (e, _) => ReadFailureBanner(
            error: e,
            onRetry: () => ref.invalidate(bookPeriodsProvider(workspaceId)),
          ),
          data: (o) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (o.periods.isEmpty)
                Text(l10n.bookPeriodsEmpty, key: const ValueKey('book-periods-empty')),
              for (final p in o.periods)
                _PeriodCard(
                  period: p,
                  onReopen: isOwner ? () => _change(context, ref, () => _showReopenDialog(context, workspaceId, p)) : null,
                ),
              const SizedBox(height: AppSpacing.md),
              Text(l10n.bookPeriodsExports, style: Theme.of(context).textTheme.titleSmall),
              if (o.exports.isEmpty)
                Text(l10n.bookPeriodsNoExports, key: const ValueKey('book-exports-empty')),
              for (final e in o.exports)
                ListTile(
                  key: ValueKey('book-export-${e.id}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    l10n.bookPeriodsExportLine(
                      accountingFormatNameOf(l10n, e.formatId),
                      appFormatOf(context).dates(DateShape.date).format(e.from),
                      appFormatOf(context).dates(DateShape.date).format(e.to),
                    ),
                  ),
                  subtitle: Text(
                    factLine(l10n, [
                      appFormatOf(context).dates(DateShape.date).format(e.exportedAt),
                      '${e.sha256.substring(0, 12)}…',
                      if (e.closedPeriod) l10n.bookPeriodsExportClosed,
                    ]),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Closes a period of the books: its first and last day, both before today, proposed by [days].
Future<bool?> _showCloseDialog(BuildContext context, String workspaceId, BookPeriodDays days) =>
    showAppDialog<bool>(
      context: context,
      builder: (_) => _CloseDialog(workspaceId: workspaceId, days: days),
    );

/// Asks for the two days of the period to close.
class _CloseDialog extends ConsumerStatefulWidget {
  const _CloseDialog({required this.workspaceId, required this.days});

  final String workspaceId;

  /// The days the period can take, where at least one can still be chosen.
  final BookPeriodDays days;

  @override
  ConsumerState<_CloseDialog> createState() => _CloseDialogState();
}

class _CloseDialogState extends ConsumerState<_CloseDialog> {
  /// The next days to close stand proposed; both stay changeable.
  late DateTime? _from = widget.days.proposed;
  late DateTime? _to = widget.days.lastDayFor(widget.days.proposed);
  var _invalid = false;

  void _edit(VoidCallback change) => setState(change);

  /// Takes [day] as the first one; a last day before it is asked for again.
  void _startsOn(DateTime day) => _edit(() {
    _from = day;
    if (_to?.isBefore(day) ?? false) _to = null;
  });

  Future<void> _save() async {
    final from = _from;
    final to = _to;
    if (from == null || to == null) {
      _edit(() => _invalid = true);
      return;
    }
    final navigator = Navigator.of(context);
    var accepted = false;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'close book period failed',
      errorText: context.l10n.bookPeriodsRefused,
      action: () async {
        accepted =
            await ref
                .read(bookPeriodCommandProvider)
                .close(
                  widget.workspaceId,
                  from,
                  to,
                  ref.read(businessDayProvider),
                ) !=
            null;
      },
    );
    if (ok && accepted && mounted) {
      navigator.pop(true);
    } else if (ok && mounted) {
      _edit(() => _invalid = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final BookPeriodDays(:proposed, :last) = widget.days;
    final earliest = DateTime(last.year - 20);
    return AlertDialog(
      title: Text(l10n.bookPeriodsClose),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.bookPeriodsCloseBody(appFormatOf(context).dates(DateShape.date).format(last)),
              key: const ValueKey('book-period-close-body'),
            ),
            LeaseDateButton(
              fieldKey: 'book-period-from',
              label: l10n.bookPeriodsFrom,
              value: _from,
              first: earliest,
              last: last,
              opensAt: proposed,
              onPicked: _startsOn,
            ),
            LeaseDateButton(
              fieldKey: 'book-period-to',
              label: l10n.bookPeriodsTo,
              value: _to,
              first: _from ?? earliest,
              last: last,
              opensAt: widget.days.lastDayFor(_from ?? proposed),
              onPicked: (d) => _edit(() => _to = d),
            ),
            if ((_from, _to) case (final from?, final to?))
              ClosingWarnings(days: (workspaceId: widget.workspaceId, from: from, to: to)),
            if (_invalid)
              Text(
                l10n.bookPeriodsInvalid,
                key: const ValueKey('book-period-invalid'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('book-period-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('book-period-close-save'),
          onPressed: _save,
          child: Text(l10n.bookPeriodsClose),
        ),
      ],
    );
  }
}

/// Reopens a closed period; the reason is kept with it.
Future<bool?> _showReopenDialog(
  BuildContext context,
  String workspaceId,
  BookPeriod period,
) => showAppDialog<bool>(
  context: context,
  builder: (_) => _ReopenDialog(workspaceId: workspaceId, period: period),
);

class _ReopenDialog extends ConsumerStatefulWidget {
  const _ReopenDialog({required this.workspaceId, required this.period});

  final String workspaceId;
  final BookPeriod period;

  @override
  ConsumerState<_ReopenDialog> createState() => _ReopenDialogState();
}

class _ReopenDialogState extends ConsumerState<_ReopenDialog> {
  final _reason = TextEditingController();
  var _invalid = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final navigator = Navigator.of(context);
    var accepted = false;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'reopen book period failed',
      errorText: context.l10n.bookPeriodsRefused,
      action: () async {
        accepted =
            await ref
                .read(bookPeriodCommandProvider)
                .reopen(widget.workspaceId, widget.period, _reason.text) !=
            null;
      },
    );
    if (ok && accepted && mounted) {
      navigator.pop(true);
    } else if (ok && mounted) {
      setState(() => _invalid = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.bookPeriodsReopen),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.bookPeriodsReopenBody),
            AppTextField(
              key: const ValueKey('book-period-reason'),
              controller: _reason,
              label: l10n.bookPeriodsReason,
              maxLength: TextLimits.periodReopenReason,
            ),
            if (_invalid)
              Text(
                l10n.bookPeriodsInvalid,
                key: const ValueKey('book-period-reopen-invalid'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('book-period-reopen-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('book-period-reopen-save'),
          onPressed: _save,
          child: Text(l10n.bookPeriodsReopen),
        ),
      ],
    );
  }
}
