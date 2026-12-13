// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page a project opens over the screen it is reached from. Its path is
// not registered with the router, so it opens over the current page with the
// argument the opener holds.
import '../../../core/navigation/page_spec.dart';
import '../../money/presentation/standalone/standalone_invoice_screen.dart';

/// The invoice editor over the sales draft a project entry made.
final projectDraftPage = PageSpec<Map<String, Object?>>(
  '/projects/draft',
  (draft) => StandaloneInvoiceScreen(projectDraft: draft),
  fallback: '/',
);
