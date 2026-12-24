// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../domain/invoice_pdf_template.dart';
import '../../providers/money_providers.dart';
import '../../providers/money_workspace_seam.dart' show currentWorkspaceProvider;
import '../widgets/invoice_template_sheet.dart';

/// #822 — the report editor as a ROUTE (`/report-editor`): the whole
/// screen for the designer, a persistent toolbar, a back gesture that
/// asks before dropping unsaved work. The stored template loads first;
/// the editor then owns it exactly as the sheet did.
/// Each business has an editor of its own: when another one is selected while
/// the page is open, its designs are shown and the draft of the first is gone.
class ReportEditorScreen extends ConsumerStatefulWidget {
  const ReportEditorScreen({super.key});

  @override
  ConsumerState<ReportEditorScreen> createState() => _ReportEditorScreenState();
}

class _ReportEditorScreenState extends ConsumerState<ReportEditorScreen> {
  /// The designs that were read last, and the business they belong to.
  ({String businessId, InvoicePdfTemplate designs})? _read;

  @override
  Widget build(BuildContext context) {
    final template = ref.watch(invoicePdfTemplateProvider);
    final businessId = ref.watch(currentWorkspaceProvider).value?.id ?? _read?.businessId ?? '';
    // While another read runs, and after one that failed, the provider still holds the designs before it, which may be
    // those of another business: only an answer is taken over.
    if (template case AsyncData(:final value, isLoading: false)) _read = (businessId: businessId, designs: value);
    if (_read case (businessId: final of, :final designs) when of == businessId) {
      // A read that fails after somebody else has saved does not take the open draft away.
      return KeyedSubtree(
        key: const ValueKey('report-editor-page'),
        child: ReportTemplateEditor(key: ValueKey(businessId), initial: designs, asPage: true),
      );
    }
    if (template case AsyncError(:final error, isLoading: false)) {
      return Scaffold(
        appBar: untitledPageBar(context),
        body: ReadFailureBanner(
          error: error,
          onRetry: () => ref.invalidate(invoicePdfTemplateProvider),
        ),
      );
    }
    return Scaffold(
      appBar: untitledPageBar(context),
      body: const LoadingView(),
    );
  }
}
