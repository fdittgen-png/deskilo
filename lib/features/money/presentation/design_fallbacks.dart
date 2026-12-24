// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The word that a business's own design was refused and that another one was
// printed in its place. The documents are made without a page to say it on
// (some without a context at all), so they report it here and
// `DesignFallbackNoticeHost` says it on whatever page is open. The reason, with
// its place in the design, stands in the trace.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/invoice_pdf_template.dart';
import '../providers/money_providers.dart';

/// Holds that an own design was not printed, until the person was told.
class DesignFallbacks extends ChangeNotifier {
  bool _held = false;

  /// An own design was refused and another one printed. Every report is passed
  /// on, so that the notice waits for the last document of a batch.
  void add() {
    _held = true;
    notifyListeners();
  }

  /// Whether something is still to be said, and forgets it.
  bool take() {
    final held = _held;
    _held = false;
    return held;
  }
}

/// The app's one holder. App-wide because an invoice is made from its options
/// alone, without a provider scope to ask.
final designFallbacks = DesignFallbacks();

/// Reports that [layoutXml] was refused when it is a design of the business's
/// own. A refused layout that the app ships is no fault of the business's: it
/// stays in the trace and nobody is told about "your design".
void reportRefusedLayout(WidgetRef ref, String layoutXml) {
  if (!ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.invoicePdfTemplate)) return;
  // The document came from the template that was read; one that is not there
  // (any more) has no own design to speak of, and must not stop the document.
  final InvoicePdfTemplate? template = ref.read(invoicePdfTemplateProvider).value;
  if (template != null && template.ownsLayout(layoutXml)) designFallbacks.add();
}
