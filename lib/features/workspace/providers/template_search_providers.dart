// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../data/supabase_template_search_repository.dart';
import '../data/supabase_template_sharing_repository.dart';
import '../domain/template_search_page.dart';
import '../domain/template_sharing.dart';
import 'operation_context_providers.dart';

part 'template_search_providers.g.dart';

/// #1659 — the server's paged template search (0283).
@Riverpod(keepAlive: true)
TemplateSearchRepository templateSearchRepository(Ref ref) =>
    SupabaseTemplateSearchRepository(ref.watch(selectedWorkspaceClientProvider));

/// Whom configurations are shared with, on the server of the selected business.
@Riverpod(keepAlive: true)
TemplateSharingRepository templateSharingRepository(Ref ref) =>
    SupabaseTemplateSharingRepository(ref.watch(selectedWorkspaceClientProvider));

/// The configurations [workspaceId] used that have a newer version: one read for the library and every page of it.
@riverpod
Future<List<NewerTemplateVersion>> newerTemplateVersions(Ref ref, String workspaceId) =>
    ref.watch(templateSharingRepositoryProvider).newerVersions(workspaceId);
