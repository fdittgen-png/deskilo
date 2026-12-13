// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3556 (part 2) — which of my groups an invoice is in: each group a switch
// (filed or not, at once), and a new group named and filed in one step. A
// group is my own filing; nothing about the invoice changes.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/finance_overview.dart';
import '../../domain/invoice_groups.dart';
import '../../providers/invoice_group_providers.dart';

/// The words of a refused name.
String invoiceGroupRefusalText(AppLocalizations l10n, InvoiceGroupRefusal r) =>
    switch (r) {
      InvoiceGroupRefusal.nameTaken => l10n.financesGroupNameTaken,
      InvoiceGroupRefusal.nameShape => l10n.financesGroupNameShape,
    };

Future<void> showInvoiceGroupSheet(
  BuildContext context,
  FinanceInvoice invoice,
  InvoiceRef ref,
) => showInvoiceGroupSheetFor(context, [(invoice, ref)]);

/// #3556 (1b) — the same for several invoices at once (a selection): a
/// group holding all of them is ticked, one holding some is marked, and a
/// switch files them all or takes them all out.
Future<void> showInvoiceGroupSheetFor(
  BuildContext context,
  List<(FinanceInvoice, InvoiceRef)> items,
) => showTask<void>(
  context,
  size: TaskSize.standard,
  builder: (_) => _InvoiceGroupSheet(items: items),
);

class _InvoiceGroupSheet extends ConsumerStatefulWidget {
  const _InvoiceGroupSheet({required this.items});

  final List<(FinanceInvoice, InvoiceRef)> items;

  @override
  ConsumerState<_InvoiceGroupSheet> createState() => _InvoiceGroupSheetState();
}

class _InvoiceGroupSheetState extends ConsumerState<_InvoiceGroupSheet> {
  final _name = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _write(Future<void> Function(InvoiceGroups groups) write) async {
    if (_busy) return;
    final l10n = context.l10n;
    setState(() => _busy = true);
    InvoiceGroupRefusal? refusal;
    await runGuarded(
      context,
      domain: 'money',
      message: 'invoice group write failed',
      errorText: l10n.financesGroupFailed,
      action: () async {
        try {
          await write(ref.read(invoiceGroupsProvider.notifier));
        } on InvoiceGroupRefused catch (r, st) {
          // a refused name is shown under its field
          TraceLogger.instance.warn(
            'money',
            'invoice group name refused: ${r.reason.name}',
            error: r,
            stackTrace: st,
          );
          refusal = r.reason;
        }
      },
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = refusal == null ? null : invoiceGroupRefusalText(l10n, refusal!);
      if (refusal == null) _name.clear();
    });
    // #4795 -- written at once: nothing is left to lose when the task closes
    if (refusal == null) TaskSession.maybeOf(context)?.completed();
  }

  /// Whether [g] holds all the invoices (true), some (null) or none.
  bool? _held(InvoiceGroup g) {
    final held = widget.items.where((i) => g.holds(i.$2)).length;
    return held == widget.items.length ? true : (held == 0 ? false : null);
  }

  /// Takes them all out of [g] when it holds them all; else files the ones
  /// it does not hold.
  Future<void> _toggle(InvoiceGroups groups, InvoiceGroup g) async {
    final all = _held(g) == true;
    for (final (invoice, ref) in widget.items) {
      if (all) {
        await groups.remove(g.id, ref);
      } else if (!g.holds(ref)) {
        await groups.add(g.id, ref, invoice.number);
      }
    }
  }

  Future<void> _create() {
    final checked = invoiceGroupName(_name.text);
    if (checked.name == null) {
      setState(
        () => _error = invoiceGroupRefusalText(context.l10n, checked.refusal!),
      );
      return Future.value();
    }
    return _write((groups) async {
      final id = await groups.create(checked.name!);
      for (final (invoice, ref) in widget.items) {
        await groups.add(id, ref, invoice.number);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final read = ref.watch(invoiceGroupsProvider);
    final groups = read.value;
    final media = MediaQuery.of(context);
    return Padding(
      key: const ValueKey('invoice-group-sheet'),
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: AppSpacing.lgAll,
          children: [
            Text(
              l10n.financesGroupAddTitle(
                widget.items.length == 1
                    ? widget.items.single.$1.number
                    : l10n.invoicingInvoiceCount(widget.items.length),
              ),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (read case AsyncError(:final error) when !read.hasValue)
              ReadFailureBanner(
                error: error,
                onRetry: () => ref.invalidate(invoiceGroupsProvider),
              ),
            for (final g in groups ?? const <InvoiceGroup>[])
              AppCheckbox(
                key: ValueKey('invoice-group-toggle-${g.id}'),
                title: g.name,
                value: _held(g),
                onChanged: _busy
                    ? null
                    : (_) => _write((groups) => _toggle(groups, g)),
              ),
            const FormGap(),
            AppTextField(
              controller: _name,
              key: const ValueKey('invoice-group-new-name'),
              label: l10n.financesGroupNewName,
              error: _error,
              maxLength: invoiceGroupNameMax,
              textInputAction: TextInputAction.done,
              enabled: !_busy,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onSubmitted: (_) => _create(),
            ),
            const FormGap.small(),
            FilledButton.icon(
              key: const ValueKey('invoice-group-create'),
              icon: const Icon(Icons.create_new_folder_outlined),
              label: Text(l10n.financesGroupCreate),
              onPressed: _busy ? null : _create,
            ),
          ],
        ),
      ),
    );
  }
}
