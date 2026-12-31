// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup step "invoice look": which design the invoices print with,
// the shipped looks to start from (saved through [SaveInvoiceLook], after
// the same "replace your design?" question the designer asks), and the
// designer one tap away. The preview is a sample invoice rendered through
// the report engine with the workspace's own design and letterhead (or the
// look being tried), marked as a sample and never numbered.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/failure/moved_value.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/setup_step_layout.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../l10n/dictionary_labels.dart';
import '../../application/save_invoice_look.dart';
import '../../domain/invoice_pdf_template.dart';
import '../../providers/money_providers.dart';
import '../report_defaults.dart';
import 'design_draft_letter.dart';
import 'design_moved_question.dart';
import 'report_editor_dialogs.dart';
import 'setup_sample_invoice.dart';

/// The report kind the step designs.
const _invoiceDoc = 'invoice';

class SetupDocumentsStep extends ConsumerWidget {
  const SetupDocumentsStep({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The sample's line is taxed at the default rate: read before drawing.
    final rates = ref.watch(vatRatesProvider);
    return switch (ref.watch(invoicePdfTemplateProvider)) {
      AsyncValue(hasValue: true, :final value)
          // #4414 kept: the sample waits for the rates' answer, whichever
          when rates.hasValue || rates.hasError =>
        _DocumentsPage(
          workspaceId: workspaceId,
          stored: value ?? InvoicePdfTemplate.empty,
        ),
      AsyncError(:final error) => Padding(
        padding: AppSpacing.lgAll,
        child: ReadFailureBanner(
          key: const ValueKey('setup-documents-failed'),
          error: error,
          onRetry: () => ref.invalidate(invoicePdfTemplateProvider),
        ),
      ),
      _ => const LoadingView(),
    };
  }
}

class _DocumentsPage extends ConsumerStatefulWidget {
  const _DocumentsPage({required this.workspaceId, required this.stored});

  final String workspaceId;

  /// The template as stored: what a save writes back around the look.
  final InvoicePdfTemplate stored;

  @override
  ConsumerState<_DocumentsPage> createState() => _DocumentsPageState();
}

class _DocumentsPageState extends ConsumerState<_DocumentsPage> {
  /// The id of the look being tried; null shows the stored design.
  final _look = ValueNotifier<String?>(null);
  final _busy = ValueNotifier<bool>(false);
  late final _changes = Listenable.merge([_look, _busy]);

  @override
  void dispose() {
    _look.dispose();
    _busy.dispose();
    super.dispose();
  }

  Future<void> _apply(ReportPreset look) async {
    if (widget.stored.invoiceBands.hasBands &&
        !await confirmReportReplace(context)) {
      return;
    }
    if (!mounted) return;
    final l10n = context.l10n;
    _busy.value = true;
    final saves = SavedTables(ref, const ['workspaces']);
    final outcome = await _replace(look.bands);
    unawaited(saves.refresh());
    if (!mounted) return;
    _busy.value = false;
    if (outcome == null) return;
    _look.value = null;
    if (outcome.keptTheirs) return;
    AppSnack.success(context, [l10n.setupGrowDocumentsSaved, ?_replaced(l10n, outcome.over)].join(' '));
  }

  /// Saves [look] as the invoice's design, asking as often as somebody else changed the invoice since it was shown. Answers
  /// the version it went over, if there was one, or that the other version was kept; null when nothing was decided.
  Future<({MovedValue? over, bool keptTheirs})?> _replace(ReportBands look) async {
    var opened = widget.stored;
    MovedValue? over;
    while (true) {
      var moved = const <MovedDesign>[];
      final ok = await runGuarded(
        context,
        domain: 'money',
        message: 'setup invoice look failed',
        errorText: context.l10n.setupGrowSaveFailed,
        action: () async => moved = await movedDesignsOf(
          () => ref.read(saveInvoiceLookProvider).apply(widget.workspaceId, look, opened: opened),
        ),
      );
      if (!ok || !mounted) return null;
      if (moved.isEmpty) return (over: over, keptTheirs: false);
      final answers = await askAboutMovedDesigns(
        context,
        moved,
        look: (part, stored) async => preparePartLetter(context, ref, part, part.put(opened, stored))?.show(context, ref),
      );
      if (answers == null || !mounted) return null;
      if (answers.containsValue(DesignAnswer.theirs)) return (over: null, keptTheirs: true);
      over = moved.single.value;
      opened = moved.single.part.put(opened, over.now);
    }
  }

  /// What the look went [over], when somebody else saved it while this page was open; null when nobody did.
  String? _replaced(AppLocalizations l10n, MovedValue? over) => switch ((over, over?.changedBy, over?.changedAt)) {
    (null, _, _) => null,
    (_, final by?, final at?) => l10n.setupGrowDocumentsReplacedBy(by, appFormatOf(context).dateTime(at)),
    _ => l10n.setupGrowDocumentsReplacedOther,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final looks = presetsForDoc(_invoiceDoc, l10n);
    final own = widget.stored.invoiceBands.hasBands;
    return SetupStepLayout(
      form: ListenableBuilder(
        listenable: _changes,
        builder: (context, _) {
          final tried = looks.where((l) => l.id == _look.value).firstOrNull;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.setupStepHint('documents')),
              const FormGap.large(),
              Text(
                own
                    ? l10n.setupGrowDocumentsOwn
                    : l10n.setupGrowDocumentsBuiltIn,
                key: own
                    ? const ValueKey('setup-documents-own')
                    : const ValueKey('setup-documents-built-in'),
              ),
              if (widget.stored.layoutFor(_invoiceDoc) != null) ...[
                const FormGap(),
                InlineBanner(
                  key: const ValueKey('setup-documents-layout'),
                  icon: Icons.info_outline,
                  severity: InlineBannerSeverity.info,
                  text: l10n.setupGrowDocumentsLayout,
                ),
              ],
              const FormGap(),
              Text(l10n.setupGrowDocumentsChoose),
              const FormGap.small(),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final look in looks)
                    ChoiceChip(
                      key: ValueKey('setup-documents-look-${look.id}'),
                      label: Text(look.name),
                      selected: look.id == _look.value,
                      onSelected: _busy.value
                          ? null
                          : (on) => _look.value = on ? look.id : null,
                    ),
                ],
              ),
              if (own) ...[
                const FormGap.small(),
                Text(
                  l10n.setupGrowDocumentsReplaces,
                  key: const ValueKey('setup-documents-replaces'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const FormGap(),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton(
                  key: const ValueKey('setup-documents-apply'),
                  onPressed: tried == null || _busy.value
                      ? null
                      : () => _apply(tried),
                  child: Text(l10n.setupGrowDocumentsApply),
                ),
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  key: const ValueKey('setup-documents-open-designer'),
                  onPressed: () => context.push(Routes.reportsDocuments),
                  child: Text(l10n.setupGrowDocumentsOpenDesigner),
                ),
              ),
            ],
          );
        },
      ),
      preview: ValueListenableBuilder<String?>(
        valueListenable: _look,
        builder: (context, id, _) {
          final report = setupSampleReport(
            context,
            ref,
            look: looks.where((l) => l.id == id).firstOrNull?.bands,
          );
          return report == null
              ? const SizedBox.shrink()
              : SetupSampleSheet(
                  key: const ValueKey('setup-documents-preview'),
                  report: report,
                );
        },
      ),
    );
  }
}
