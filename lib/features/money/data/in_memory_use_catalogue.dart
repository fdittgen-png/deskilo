// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- a catalogue kept in memory: the entries of each business and what each person holds, as given.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/use_catalogue.dart';

/// #4718 P4 -- what the server answers when a till item already sells another pass (1123).
const useCatalogueTillItemTaken = PostgrestException(
  message: 'that till item already sells another pass',
  code: DkCode.dko16,
  details: '{"reason": "item_taken"}',
);

class InMemoryUseCatalogue implements UseCatalogueRepository {
  InMemoryUseCatalogue({
    Map<String, List<CatalogueEntry>>? entries,
    Map<String, HeldUses>? held,
  }) : _entries = {...?entries},
       _held = {...?held};

  final Map<String, List<CatalogueEntry>> _entries;

  /// What a person holds, by member id.
  final Map<String, HeldUses> _held;

  @override
  Future<List<CatalogueEntry>> entries(String workspaceId) async => [
    ...?_entries[workspaceId],
  ];

  @override
  Future<void> setTillItem(String workspaceId, String entryId, String? itemId) async {
    final all = _entries[workspaceId] ?? const <CatalogueEntry>[];
    if (itemId != null && all.any((e) => e.id != entryId && e.catalogueItemId == itemId)) {
      throw useCatalogueTillItemTaken;
    }
    _entries[workspaceId] = [for (final e in all) if (e.id == entryId) e.withTillItem(itemId) else e];
  }

  @override
  Future<HeldUses> held(String workspaceId, String memberId) async =>
      _held[memberId] ?? const HeldUses(left: {}, memberships: []);
}
