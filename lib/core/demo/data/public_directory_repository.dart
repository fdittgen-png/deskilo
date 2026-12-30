// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../features/directory/domain/discovery_paging.dart';
import '../../../features/directory/domain/public_workspace.dart';
import '../../public_network/public_network_codec.dart';
import '../../public_network/public_network_negotiator.dart';
import '../../public_network/public_network_operations.dart';
import '../../text/collation.dart';

/// #1847 — one in-memory directory behind all three interfaces: what the
/// public reads, what the owner manages and what a participant asks.
class FakeDirectoryRepository
    implements
        PublicDiscoveryRepository,
        PublicationRepository,
        DirectoryParticipantRepository {
  final cards = <PublicWorkspace>[];

  /// #2343 — the origins linked to the global directory, and the state a
  /// probe answers for any other.
  final linked = <String>[];
  DirectoryLinkState unlinked = DirectoryLinkState.linkable;
  final pages = <String, Map<String, dynamic>>{};
  final requests = <String>[];
  bool fail = false;

  /// #1847 B — when set, apply is refused before anything is sent, as the
  /// real repository refuses an action it could not negotiate.
  PublicActionRefusal? refuseApply;

  /// Every page of cards asked, as `origin#page`, in order.
  final reads = <String>[];

  /// Pages of a source that fail, as `origin#page`; a test clears one to
  /// let its retry succeed.
  final failPages = <String>{};

  /// #3553 — what this installation publishes of a business of its own,
  /// read live (its kinds, the services marked public, whether it takes
  /// inquiries), as the server's projection does; empty for another's.
  Future<Map<String, Object?>> Function(String workspace)? offer;

  /// Whether a business of the Demo is a test, and the real side of one that is: what the server knows of a pair. Only the
  /// first is ever answered.
  bool Function(String workspace)? isTest;
  String? Function(String workspace)? realSideOf;

  /// Whether [card] is the test side of a business whose real side the same installation publishes: the list leaves it
  /// out, its own page still opens.
  bool _besideReal(PublicWorkspace card) {
    final real = realSideOf?.call(card.id);
    return real != null && cards.any((c) => c.id == real && c.source == card.source);
  }

  /// [card] as it is published now: with its live offer, and with the word of a test business.
  Future<PublicWorkspace> _withOffer(PublicWorkspace card) async {
    final own = {...?await offer?.call(card.id), if (isTest?.call(card.id) ?? false) 'test': true};
    if (own.isEmpty) return card;
    return PublicWorkspace(card.id, card.source, card.key, {
      ...card.document,
      ...own,
    });
  }

  /// Whether [query] finds [w]: in its name, its address and the name and
  /// category of each published service, with or without accents, as the
  /// server's search text does.
  static bool _matches(PublicWorkspace w, String query) {
    final words = [
      w.name,
      w.text('address'),
      for (final s in w.services) ...[s.name, ?s.category],
    ];
    return foldForSearch(words.join(' ')).contains(foldForSearch(query.trim()));
  }

  /// #2832 — origins whose installation predates the facet filters: they do
  /// not advertise `profile_facets`.
  final withoutFacets = <String>{};

  /// Cards per page of one source; the contract's page size by default.
  int pageSize = PublicNetworkOperations.directoryWorkspacesSearch.pageSize!;

  /// Every source the cards name, in the order they first appear, on one
  /// page of the directory.
  @override
  Future<DirectorySourcesPage> sources({int page = 0}) async {
    if (fail) throw StateError('directory unavailable');
    final origins = <String, String>{};
    for (final c in cards) {
      origins.putIfAbsent(c.source, () => c.key);
    }
    return DirectorySourcesPage([
      if (page == 0)
        for (final e in origins.entries) DirectorySource(e.key, e.value),
    ], more: false);
  }

  @override
  Future<SourceCardsPage> workspaces(
    DirectorySource source,
    String query, {
    int page = 0,
    String? kind,
    List<String> amenities = const [],
    List<String> accessibility = const [],
  }) async {
    reads.add('${source.origin}#$page');
    // #2832 — a source that does not advertise `profile_facets` is not asked
    // for a fact: it answers uncovered, as the real repository's negotiation
    // does, and its silence is not "no result".
    if ((amenities.isNotEmpty || accessibility.isNotEmpty) &&
        withoutFacets.contains(source.origin)) {
      return const SourceCardsPage([], uncovered: true, more: false);
    }
    if (fail || failPages.contains('${source.origin}#$page')) {
      throw StateError('directory unavailable');
    }
    final own = [
      for (final w in cards.where((w) => w.source == source.origin))
        if (!_besideReal(w)) await _withOffer(w),
    ];
    final matching = own
        .where((w) => _matches(w, query))
        // #3553 — the Demo's installations narrow by kind, as this one does.
        .where((w) => kind == null || w.kinds.contains(kind))
        // #2832 — exact containment of the published facts; a card that
        // publishes none of them is unknown, so it does not match a fact.
        .where((w) => amenities.every((a) => w.amenities?.contains(a) ?? false))
        .where((w) => accessibility.every((a) => w.accessibility?.contains(a) ?? false))
        .toList();
    // the real ones first, as the server orders its list
    final listed = [...matching.where((w) => !w.isTest), ...matching.where((w) => w.isTest)];
    final slice = listed.skip(page * pageSize).take(pageSize).toList();
    return SourceCardsPage(slice, more: slice.length == pageSize);
  }

  @override
  Future<PublicWorkspace?> detail(PublicWorkspace card) async {
    if (fail) throw StateError('directory unavailable');
    if (card.source.isEmpty) return card;
    final held = cards
        .where((w) => w.id == card.id && w.source == card.source)
        .firstOrNull;
    return held == null ? null : _withOffer(held);
  }

  /// #2086 — the workspace's own information an inherited field follows.
  final local = <String, String>{'host_type': 'company', 'address': ''};

  /// The workspace's own name, which its public page always carries.
  String ownName = 'Demo workspace';

  /// The same business facts the live publication projection reads.
  bool Function(String workspace)? placeBooking;
  String Function(String workspace)? timezoneOf;

  Map<String, dynamic> _resolved(String workspace) {
    final stored = Map<String, dynamic>.from(
      (pages[workspace]?['document'] as Map?) ?? const <String, dynamic>{},
    );
    return {
      ...local,
      for (final entry in stored.entries)
        if (entry.key != 'opening_hours') entry.key: entry.value,
      if (!(placeBooking?.call(workspace) ?? true) &&
          stored['opening_hours'] is String &&
          (stored['opening_hours'] as String).trim().isNotEmpty)
        'opening_hours': {'note': stored['opening_hours'],
          'timezone': timezoneOf?.call(workspace) ?? 'UTC'},
      'name': ownName,
      'contacts': <Map<String, dynamic>>[],
    };
  }

  @override
  Future<Map<String, dynamic>> ownPage(String workspace) async {
    final stored = (pages[workspace]?['document'] as Map?) ?? const {};
    return {
      'published': pages[workspace]?['published'] == true,
      'document': {..._resolved(workspace), ...?await offer?.call(workspace)},
      'following': {
        for (final field in publicInheritedFields)
          field: !stored.containsKey(field),
      },
    };
  }

  @override
  Future<Map<String, dynamic>> savePage(
    String workspace,
    PublicationPatch document, {
    required bool published,
  }) async {
    final input = encodePublicInput(
      PublicNetworkOperations.publicationPageSave.input['p_document']!,
      document.fields,
    );
    final note = input['opening_hours'];
    if ((placeBooking?.call(workspace) ?? true) &&
        note is String && note.isNotEmpty) {
      throw StateError('opening hours follow availability');
    }
    final stored = document.mode == PublicationWriteMode.patch
        ? Map<String, Object?>.from(pages[workspace]?['document'] as Map? ?? {})
        : <String, Object?>{};
    for (final entry in input.entries) {
      if (entry.value == null) {
        stored.remove(entry.key);
      } else {
        stored[entry.key] = entry.value;
      }
    }
    final place = publicPlaceOf(stored);
    stored
      ..remove('latitude')
      ..remove('longitude');
    if (place != null) stored.addAll(publicPlaceFields(place));
    pages[workspace] = {'published': published, 'document': stored};
    return {..._resolved(workspace), ...?await offer?.call(workspace)};
  }

  @override
  Future<Map<String, dynamic>> resetPage(
    String workspace, {
    Set<String>? fields,
  }) async {
    final stored = pages[workspace]?['document'] as Map<String, dynamic>?;
    stored?.removeWhere(
      (key, _) => (fields ?? publicInheritedFields.toSet()).contains(key),
    );
    return ownPage(workspace);
  }

  @override
  Future<void> register(String origin, String key) async {
    if (fail) throw StateError('directory unavailable');
    if (!linked.contains(origin)) linked.add(origin);
  }

  @override
  Future<DirectoryLinkState> linkState(String origin, String key) async =>
      linked.contains(origin) ? DirectoryLinkState.linked : unlinked;
  @override
  Future<void> apply(PublicWorkspace workspace) async {
    final refusal = refuseApply;
    if (refusal != null) throw refusal;
    requests.add(workspace.id);
  }
}

class FakeAccountContactRepository implements AccountContactRepository {
  bool available = false;
  final visible = <String, bool>{};
  final employed = <String, bool>{};
  final people = <Map<String, dynamic>>[];
  // What my_reachable_people answers.
  final reachable = <ReachablePerson>[];
  // When set, my_reachable_people fails (a server that cannot answer).
  bool failReachable = false;
  // When set, answers in place of [reachable], at the time of the call
  // (the demo's persona can change between two calls).
  List<ReachablePerson> Function()? reachableOf;
  final threads = <Map<String, dynamic>>[];
  final notes = <String, List<Map<String, dynamic>>>{};
  @override
  Future<bool> availability() async => available;
  @override
  Future<void> setAvailability({required bool value}) async {
    available = value;
  }

  @override
  Future<bool> adminVisibility(String workspace, {bool? visible}) async {
    if (visible != null) this.visible[workspace] = visible;
    return this.visible[workspace] ?? false;
  }

  @override
  Future<bool> employment(String member, {bool? employed}) async {
    if (employed != null) this.employed[member] = employed;
    return this.employed[member] ?? false;
  }

  /// The accounts whose name holds [query], with or without accents; nobody
  /// for fewer than two letters, as on the server.
  @override
  Future<List<Map<String, dynamic>>> search(
    String query, {
    String? before,
  }) async {
    final typed = query.trim();
    if (typed.length < 2) return [];
    final words = foldForSearch(typed);
    return people.where((p) => foldForSearch(p['name'] as String).contains(words)).toList();
  }
  @override
  Future<List<ReachablePerson>> reachablePeople() async {
    if (failReachable) throw StateError('directory unavailable');
    return reachableOf?.call() ?? reachable;
  }
  @override
  Future<List<Map<String, dynamic>>> conversations({
    DateTime? beforeAt,
    String? beforeId,
  }) async => threads;
  @override
  Future<List<Map<String, dynamic>>> messages(
    String conversation, {
    DateTime? beforeAt,
    String? beforeId,
  }) async => notes[conversation] ?? [];
  @override
  Future<String?> conversationWith(String recipient) async =>
      threads.where((t) => t['recipient'] == recipient).firstOrNull?['id']
          as String?;
}
