// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/backend/backend_settings.dart';
import '../../../core/backend/connected_installations.dart';
import '../../../core/backend/personal_home.dart';
import '../../../core/public_network/data/public_network_client.dart';
import '../../../core/public_network/public_network_codec.dart';
import '../../../core/public_network/public_network_negotiator.dart';
import '../../../core/public_network/public_network_operations.dart';
import '../../../core/public_network/public_network_spec.dart';
import '../../../core/text/collation.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/discovery_paging.dart';
import '../domain/public_workspace.dart';

/// #1847 — the PUBLIC discovery interface. Every request is anonymous: a
/// fresh client per origin, behind [OriginOnlyClient], carrying only that
/// installation's publishable key. A signed-in user's session never
/// accompanies a catalogue request, including to this installation. What
/// it binds to and what it keeps are the generated contract's.
class SupabasePublicDiscoveryRepository implements PublicDiscoveryRepository {
  SupabasePublicDiscoveryRepository({
    required this.directoryHome,
    this.local,
    http.Client Function()? transport,
    PublicNetworkNegotiator? negotiator,
  }) : transport = transport ?? http.Client.new,
       negotiator =
           negotiator ?? PublicNetworkNegotiator(transport: transport);

  /// #3553 — asks a source what it can do before a filtered search.
  final PublicNetworkNegotiator negotiator;

  /// The capability a source advertises when it can narrow its search to
  /// one business kind.
  static const kindFilter = 'kind_filter';

  /// #2832 — the capability a source advertises when it can narrow its
  /// search by published amenities and accessibility facts.
  static const profileFacets = 'profile_facets';

  /// The capability a source advertises when its cards are found by folded
  /// words: small letters, without accents.
  static const foldedSearch = 'folded_search';

  /// The directory's origin and publishable key: #2561 L3 — the personal
  /// home the installation declares, resolved at each read.
  final Future<BackendEndpoint> Function() directoryHome;

  /// #2343 — this device's own server: its published spaces are listed
  /// whether or not it was linked (once, when it is the directory).
  final BackendEndpoint? local;

  /// The raw HTTP client each anonymous client is built on.
  final http.Client Function() transport;

  static const _sources = PublicNetworkOperations.directorySourcesList;
  static const _search = PublicNetworkOperations.directoryWorkspacesSearch;
  static const _listed = PublicNetworkOperations.directoryWorkspacesListed;
  static const _detail = PublicNetworkOperations.directoryWorkspacesDetail;

  /// Which read answered the first page of a listing. The two reads differ in order and in what they leave out, so a
  /// later page asked of the other one would skip or repeat a business.
  final _begun = <(String, DiscoveryFilter), PublicOperationSpec>{};

  /// The read that lists the cards of [source]: the one that leaves out the test side of a published business where the
  /// source offers it, the plain search of the cards on a server of before or one that does not say what it offers.
  Future<PublicOperationSpec> _listFor(DirectorySource source, DiscoveryFilter filter, int page) async {
    final listing = (source.origin, filter);
    if (page > 0) {
      if (_begun[listing] case final begun?) return begun;
    }
    try {
      await negotiator.negotiate(source.origin, source.key, _listed);
      return _begun[listing] = _listed;
    } on PublicActionRefusal catch (e, st) {
      TraceLogger.instance.log(
        TraceLevel.debug,
        'directory',
        'a source does not leave out test sides: its cards are read as they are',
        error: e.reason.name,
        stackTrace: st,
      );
      return _begun[listing] = _search;
    }
  }

  SupabaseClient _anonymous(String url, String key) => SupabaseClient(
    url,
    key,
    httpClient: OriginOnlyClient(url, transport()),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );

  /// The pattern that finds [typed] in what a card of [source] is searched in, or null when nothing is typed. The words go
  /// folded only to a source that keeps them so; another is sent them as typed, which is what it can find. A percent sign,
  /// an underscore and a backslash are letters.
  Future<String?> _pattern(DirectorySource source, String typed) async {
    final words = typed.trim();
    if (words.isEmpty) return null;
    final folds = await negotiator.advertises(source.origin, source.key, foldedSearch);
    final letters = (folds ? foldForSearch(words) : words).replaceAllMapped(RegExp(r'[\\%_]'), (sign) => r'\' '${sign[0]}');
    return '%$letters%';
  }

  PostgrestTransformBuilder<PostgrestList> _ordered(
    PostgrestTransformBuilder<PostgrestList> query,
    PublicOperationSpec op,
  ) {
    for (final term in op.order) {
      final parts = term.split('.');
      query = query.order(parts.first, ascending: parts.contains('asc'), nullsFirst: parts.last == 'nullsfirst');
    }
    return query;
  }

  Future<PostgrestList> _read(
    PostgrestTransformBuilder<PostgrestList> query,
    PublicOperationSpec op,
  ) => query.timeout(Duration(seconds: op.timeoutSeconds ?? 12));

  /// The directory this installation names; null when it refuses to say so
  /// and [local] is there to be asked alone. Every other failure is thrown.
  Future<BackendEndpoint?> _directory() async {
    try {
      return await directoryHome();
    } on Object catch (e, st) {
      if (local == null || !isDeclarationRefused(e)) rethrow;
      TraceLogger.instance.warn(
        'directory',
        'the declaration of the personal home is refused: only the own '
            'installation is listed',
        error: e.runtimeType,
        stackTrace: st,
      );
      return null;
    }
  }

  /// One page of the sources to ask for places. Refused the declaration, it
  /// is this device's own installation alone: its public places are no guess,
  /// and which other server would be the directory is not known.
  @override
  Future<DirectorySourcesPage> sources({int page = 0}) async {
    final size = _sources.pageSize!;
    final directory = await _directory();
    if (directory == null) {
      return DirectorySourcesPage(
        [if (page == 0) DirectorySource(local!.url, local!.key)],
        ownOnly: true,
        more: false,
      );
    }
    final home = _anonymous(directory.url, directory.key);
    final PostgrestList rows;
    try {
      rows = await _read(
        _ordered(
          home.from(_sources.relation!).select(_sources.selectClause),
          _sources,
        ).range(page * size, page * size + size - 1),
        _sources,
      );
    } finally {
      await home.dispose();
    }
    // The directory and this device's own server lead the first page; a
    // later page lists only what the directory names.
    final endpoints = <String, String>{
      if (page == 0) directory.url: directory.key,
      if (page == 0)
        if (local case final own?) own.url: own.key,
    };
    final refused = <String>[];
    for (final row in rows) {
      try {
        final source = decodePublicRecord(_sources.output!, row);
        endpoints.putIfAbsent(
          source['origin']! as String,
          () => source['publishable_key']! as String,
        );
      } on PublicContractRefusal catch (e, st) {
        TraceLogger.instance.log(TraceLevel.debug, 'directory', 'supabase_public_discovery_repository: PublicContractRefusal handled', error: e, stackTrace: st);
        refused.add('${row['origin']}');
      }
    }
    final valid = <DirectorySource>[];
    for (final MapEntry(:key, :value) in endpoints.entries) {
      if (validateBackendEndpoint(key, value) == null) {
        valid.add(DirectorySource(key, value));
      } else {
        refused.add(key);
      }
    }
    return DirectorySourcesPage(
      valid,
      refused: refused,
      more: rows.length == size,
    );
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
    if (validateBackendEndpoint(source.origin, source.key) != null) {
      throw StateError('invalid public endpoint');
    }
    // #3553 — a source that cannot narrow by kind is not asked: its cards
    // would be unfiltered, and an empty answer would read as no result. #2832
    // — the same for the published facts.
    final faceted = amenities.isNotEmpty || accessibility.isNotEmpty;
    if ((kind != null &&
            !await negotiator.advertises(source.origin, source.key, kindFilter)) ||
        (faceted &&
            !await negotiator.advertises(source.origin, source.key, profileFacets))) {
      return const SourceCardsPage([], uncovered: true, more: false);
    }
    final list = await _listFor(
      source,
      DiscoveryFilter(query, kind: kind, amenities: amenities, accessibility: accessibility),
      page,
    );
    final size = list.pageSize!;
    final pattern = await _pattern(source, query);
    final client = _anonymous(source.origin, source.key);
    try {
      final rpc = list.rpc;
      var request = rpc == null
          ? client.from(list.relation!).select(list.selectClause)
          // consumer-contract: public_workspace_listing
          : client.rpc<PostgrestList>(rpc, params: const {}, get: true);
      if (kind != null) {
        request = request.filter('document->kinds', 'cs', jsonEncode([kind]));
      }
      if (amenities.isNotEmpty) {
        request = request.filter('document->amenities', 'cs', jsonEncode(amenities));
      }
      if (accessibility.isNotEmpty) {
        request = request.filter('document->accessibility', 'cs', jsonEncode(accessibility));
      }
      if (pattern != null) request = request.ilike('search_text', pattern);
      final rows = await _read(
        _ordered(rpc == null ? request : request.select(list.selectClause), list)
            .range(page * size, page * size + size - 1),
        list,
      );
      final cards = <PublicWorkspace>[];
      var incompatible = false;
      for (final row in rows) {
        try {
          cards.add(_card(row, source.origin, source.key));
        } on PublicContractRefusal catch (e, st) {
          TraceLogger.instance.log(TraceLevel.debug, 'directory', 'supabase_public_discovery_repository: PublicContractRefusal handled', error: e, stackTrace: st);
          incompatible = true;
        }
      }
      return SourceCardsPage(
        cards,
        incompatible: incompatible,
        more: rows.length == size,
      );
    } on Object catch (e, st) {
      // Never include remote request headers or response bodies in
      // diagnostics.
      TraceLogger.instance.warn(
        'directory',
        'public directory unavailable',
        error: e.runtimeType,
        stackTrace: st,
      );
      rethrow;
    } finally {
      await client.dispose();
    }
  }

  @override
  Future<PublicWorkspace?> detail(PublicWorkspace card) async {
    // A preview of one's own page has no source to ask.
    if (card.source.isEmpty) return card;
    if (validateBackendEndpoint(card.source, card.key) != null) {
      throw StateError('invalid public endpoint');
    }
    final client = _anonymous(card.source, card.key);
    try {
      final rows = await _read(
        _ordered(
          client
              .from(_detail.relation!)
              .select(_detail.selectClause)
              .eq('workspace_id', card.id),
          _detail,
        ).limit(_detail.pageSize!),
        _detail,
      );
      if (rows.isEmpty) return null;
      return _card(rows.single, card.source, card.key);
    } finally {
      await client.dispose();
    }
  }

  PublicWorkspace _card(Map<String, dynamic> row, String source, String key) {
    final card = decodePublicRecord(_search.output!, row);
    return PublicWorkspace(
      card['workspace_id']! as String,
      source,
      key,
      Map<String, dynamic>.from(card['document']! as Map),
    );
  }
}
