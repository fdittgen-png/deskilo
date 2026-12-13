// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The pages the projects open over the screen they are reached from. Neither
// path is registered with the router, so each opens over the current page
// with the argument the opener holds.
import '../../../core/navigation/page_spec.dart';
import '../../money/domain/standalone_invoice.dart' show StandaloneDraftSeed;
import '../../money/presentation/standalone/standalone_invoice_screen.dart';
import 'projects_screen.dart';

T _same<T>(T page) => page;

/// The projects of a workspace, from the projects button.
const projectsPage = PageSpec<ProjectsScreen>(
  '/projects',
  _same,
  fallback: '/',
);

/// The invoice editor over the sales draft a project entry made.
final projectDraftPage = PageSpec<Map<String, dynamic>>(
  '/projects/draft',
  (draft) => StandaloneInvoiceScreen(
    projectDraft: StandaloneDraftSeed.fromJson(draft),
  ),
  fallback: '/',
);
