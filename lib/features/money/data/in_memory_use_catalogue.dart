// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- a catalogue kept in memory: the entries of each business and what each person holds, as given.
import '../domain/use_catalogue.dart';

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
  Future<HeldUses> held(String workspaceId, String memberId) async =>
      _held[memberId] ?? const HeldUses(left: {}, memberships: []);
}
