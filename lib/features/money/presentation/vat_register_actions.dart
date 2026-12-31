// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The buttons that save the registers and the annual summary of a Spanish
// or an Italian space beside its returns (`application/vat_register_files.dart`
// writes them). Each is a file for the owner or the adviser; nothing here
// transmits.
import 'dart:async';

import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/vat_register_files.dart';
import '../domain/vat_filing_terms.dart';
import '../domain/vat_registers.dart';
import '../providers/till_sales_left_out_providers.dart';
import '../providers/vat_declaration_providers.dart';
import 'invoice_actions.dart';
import 'till_not_included.dart';
import 'vat_filing_file_actions.dart';

/// The buttons of the period `[start, end]` (its last day included) for
/// the workspace's country: the registers when [registers] (the VAT report
/// is on), the annual summary always beside the declarations.
class VatCountryRegisters extends ConsumerWidget {
  const VatCountryRegisters({
    super.key,
    required this.start,
    required this.end,
    required this.registers,
  });

  final DateTime start;
  final DateTime end;
  final bool registers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final country =
        ref.watch(vatRegisterFilesProvider).party?.countryCode ?? '';
    final takings = registers && _hasTakings(ref);
    final kinds = [
      if (registers)
        for (final kind in vatRegistersFor(country))
          if (kind != VatRegisterKind.itCorrispettivi || takings) kind,
    ];
    final annual = vatAnnualSummaryName(country);
    if (kinds.isEmpty && annual == null) return const SizedBox.shrink();
    final buttons = Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          for (final kind in kinds)
            switch (kind) {
              VatRegisterKind.esLibro => OutlinedButton.icon(
                key: const ValueKey('vat-register-es-libro'),
                onPressed: () => _esLibro(context, ref),
                icon: const Icon(Icons.menu_book_outlined),
                label: Text(l10n.vatRegisterEsLibro),
              ),
              VatRegisterKind.esSii => OutlinedButton.icon(
                key: const ValueKey('vat-register-es-sii'),
                onPressed: () => _deliverWithTill(
                  context,
                  ref,
                  kind,
                  (files, sold) => files.esSii(start: start, end: end, sold: sold),
                ),
                icon: const Icon(Icons.code_outlined),
                label: Text(l10n.vatRegisterEsSii),
              ),
              VatRegisterKind.es347 => OutlinedButton.icon(
                key: const ValueKey('vat-register-es-347'),
                onPressed: () => _es347(context, ref),
                icon: const Icon(Icons.groups_outlined),
                label: Text(l10n.vatRegisterEs347('${end.year}')),
              ),
              VatRegisterKind.itRegistro => OutlinedButton.icon(
                key: const ValueKey('vat-register-it-registro'),
                onPressed: () => _deliver(
                  context,
                  ref,
                  () => ref
                      .read(vatRegisterFilesProvider)
                      .itRegistro(start: start, end: end),
                ),
                icon: const Icon(Icons.menu_book_outlined),
                label: Text(l10n.vatRegisterItRegistro),
              ),
              VatRegisterKind.itCorrispettivi => OutlinedButton.icon(
                key: const ValueKey('vat-register-it-corrispettivi'),
                onPressed: () => _deliverWithTill(
                  context,
                  ref,
                  kind,
                  (files, sold) => files.itCorrispettivi(start: start, end: end, sold: sold),
                  empty: l10n.vatRegisterItCorrispettiviEmpty,
                ),
                icon: const Icon(Icons.point_of_sale_outlined),
                label: Text(l10n.vatRegisterItCorrispettivi),
              ),
            },
          if (annual != null)
            OutlinedButton.icon(
              key: const ValueKey('vat-annual-summary'),
              onPressed: () => _deliver(
                context,
                ref,
                () => ref
                    .read(vatRegisterFilesProvider)
                    .annualSummary(
                      year: end.year,
                      header: [
                        l10n.vatAnnualSummaryBox,
                        l10n.vatAnnualSummaryLabel,
                        l10n.vatAnnualSummaryBase,
                        l10n.vatAnnualSummaryTax,
                      ],
                    ),
                empty: l10n.vatAnnualSummaryEmpty('${end.year}'),
              ),
              icon: const Icon(Icons.calendar_view_month_outlined),
              label: Text(l10n.vatAnnualSummaryButton(annual, '${end.year}')),
            ),
        ],
      ),
    );
    if (!kinds.contains(VatRegisterKind.itCorrispettivi)) return buttons;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        buttons,
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: Text(l10n.vatRegisterItCorrispettiviNote, key: const ValueKey('vat-register-it-corrispettivi-note')),
        ),
      ],
    );
  }

  /// Whether there are takings to save a file of: the space sells at a till, or a till that is switched off by now sold in the
  /// period. Where that cannot be read the button stays, and says so when it is pressed.
  bool _hasTakings(WidgetRef ref) {
    final till = ref.watch(vatRegisterFilesProvider).till;
    if (till == null || till.inUse) return till != null;
    final workspaceId = ref.watch(currentWorkspaceProvider).settled?.id;
    if (workspaceId == null) return false;
    final read = ref.watch(tillInReturnsProvider((workspaceId: workspaceId, from: start, to: end)));
    final held = read.settled?.till;
    return read.hasError || (held != null && (held.sales > 0 || held.corrections > 0));
  }

  Future<void> _esLibro(BuildContext context, WidgetRef ref) async {
    final activity = await showAppDialog<String>(
      context: context,
      builder: (context) => _ActivityDialog(
        l10n: context.l10n,
        accepts: ref.read(vatRegisterFilesProvider).acceptsActivity,
      ),
    );
    if (activity == null || !context.mounted) return;
    await _deliverWithTill(
      context,
      ref,
      VatRegisterKind.esLibro,
      (files, sold) => files.esLibro(end: end, activity: activity, sold: sold),
    );
  }

  Future<void> _es347(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final sii = await showAppDialog<bool>(
      context: context,
      builder: (context) => _SiiDialog(l10n: l10n),
    );
    if (sii == null || !context.mounted) return;
    await _deliver(
      context,
      ref,
      () => ref
          .read(vatRegisterFilesProvider)
          .es347(year: end.year, immediateSupply: sii),
      empty: l10n.vatRegister347Empty('${end.year}'),
    );
  }

  /// [_deliver] for the register [kind], which holds the till: reads the till first, and says before the file what of it is in
  /// neither the file nor the return. A till in use that cannot be read makes no file; the person is told and can try again. Of
  /// a till that is switched off nobody knows then whether it sold, so the person decides with that in view.
  Future<void> _deliverWithTill(
    BuildContext context,
    WidgetRef ref,
    VatRegisterKind kind,
    Future<VatRegisterFile?> Function(VatRegisterFiles files, TillIssued sold) build, {
    String? empty,
  }) async {
    final files = ref.read(vatRegisterFilesProvider);
    var sold = const TillIssued();
    var unread = false;
    try {
      sold = await files.tillOf(kind.name, start: start, end: end);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the till could not be read for a register', error: e, stackTrace: st);
      if (!context.mounted) return;
      if (files.till?.inUse ?? true) {
        AppSnack.error(
          context,
          context.l10n.vatRegisterTillUnread,
          action: SnackBarAction(
            key: const ValueKey('vat-register-till-retry'),
            label: context.l10n.commonRetry,
            onPressed: () {
              if (context.mounted) unawaited(_deliverWithTill(context, ref, kind, build, empty: empty));
            },
          ),
        );
        return;
      }
      unread = true;
    }
    if (!context.mounted) return;
    await _deliver(
      context,
      ref,
      () => build(ref.read(vatRegisterFilesProvider), sold),
      empty: empty,
      notes: [
        if (unread) context.l10n.vatRegisterTillOffUnread,
        ...tillNotIncludedSentences(
          context.l10n,
          leftOut: sold.leftOut,
          unsplit: sold.unsplit,
          moneyIn: appFormatOf(context).moneyIn,
        ),
      ],
    );
  }

  /// Writes the file [build] answers and hands it over; says so when the
  /// period holds nothing ([empty], else the register's own words) or the
  /// file is refused (the space's NIF, an invoice the schema cannot hold, a
  /// space in SII asking for a modelo 347). What the file does not hold
  /// ([notes]) is said before it is saved, or with the word that it is empty.
  Future<void> _deliver(
    BuildContext context,
    WidgetRef ref,
    Future<VatRegisterFile?> Function() build, {
    String? empty,
    List<String> notes = const [],
  }) async {
    final l10n = context.l10n;
    final VatRegisterFile? file;
    try {
      file = await build();
    } on VatFilingFileException catch (e, st) {
      TraceLogger.instance.warn(
        'money',
        'vat register refused: ${e.problem.name}',
        stackTrace: st,
      );
      if (context.mounted) {
        // A register names the space's NIF, not a UK VAT number.
        AppSnack.error(
          context,
          e.problem == VatFilingFileProblem.vatNumber
              ? l10n.vatRegisterNif
              : vatFilingProblemText(l10n, e.problem),
        );
      }
      return;
    }
    if (!context.mounted) return;
    if (file == null) {
      AppSnack.info(context, [empty ?? l10n.vatRegisterEmpty, ...notes].join(' '));
      return;
    }
    if (notes.isNotEmpty) {
      final save = await showAppDialog<bool>(context: context, builder: (context) => _NotInFileDialog(notes: notes));
      if (save != true || !context.mounted) return;
    }
    await savePdfToDownloads(
      context,
      ref,
      bytes: file.bytes,
      fileName: file.fileName,
    );
  }
}

/// Says what a register does not hold before it is saved: [notes], one paragraph each. True when the person saves it.
class _NotInFileDialog extends StatelessWidget {
  const _NotInFileDialog({required this.notes});

  final List<String> notes;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      key: const ValueKey('vat-register-not-in-file'),
      scrollable: true,
      title: Text(l10n.vatRegisterNotInFile),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.sm,
        children: [for (final note in notes) Text(note)],
      ),
      actions: [
        TextButton(
          key: const ValueKey('vat-register-not-in-file-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('vat-register-not-in-file-save'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.commonSave),
        ),
      ],
    );
  }
}

class _ActivityDialog extends StatefulWidget {
  const _ActivityDialog({required this.l10n, required this.accepts});

  final AppLocalizations l10n;

  /// Whether what was typed is an activity code of the country's libro.
  final bool Function(String raw) accepts;

  @override
  State<_ActivityDialog> createState() => _ActivityDialogState();
}

class _ActivityDialogState extends State<_ActivityDialog> {
  final _fields = FormControllers({'activity': ''});
  String? _error;

  @override
  void dispose() {
    _fields.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _fields.text('activity');
    if (!widget.accepts(value)) {
      setState(() => _error = widget.l10n.vatRegisterActivityInvalid);
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    return AlertDialog(
      title: Text(l10n.vatRegisterEsLibro),
      content: AppTextField(
        key: const ValueKey('vat-register-activity'),
        controller: _fields['activity'],
        fieldKey: 'activity',
        autofocus: true,
        label: l10n.vatRegisterActivity,
        helper: l10n.vatRegisterActivityHelp,
        error: _error,
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
      ),
      actions: [
        TextButton(
          key: const ValueKey('vat-register-activity-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('vat-register-activity-ok'),
          onPressed: _submit,
          child: Text(l10n.vatRegisterEsLibro),
        ),
      ],
    );
  }
}

/// Asks whether the space keeps its books through SII; null when cancelled.
class _SiiDialog extends StatefulWidget {
  const _SiiDialog({required this.l10n});

  final AppLocalizations l10n;

  @override
  State<_SiiDialog> createState() => _SiiDialogState();
}

class _SiiDialogState extends State<_SiiDialog> {
  var _sii = false;

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    return AlertDialog(
      content: SwitchListTile(
        key: const ValueKey('vat-register-347-sii'),
        contentPadding: EdgeInsets.zero,
        title: Text(l10n.vatDeclFilingEsSii),
        value: _sii,
        onChanged: (v) => setState(() => _sii = v),
      ),
      actions: [
        TextButton(
          key: const ValueKey('vat-register-347-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('vat-register-347-ok'),
          onPressed: () => Navigator.of(context).pop(_sii),
          child: Text(l10n.commonOk),
        ),
      ],
    );
  }
}
