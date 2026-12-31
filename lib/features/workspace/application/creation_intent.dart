// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1636 — creating a workspace is an intent, frozen when it is sent.
//
// The wizard used to create a development/production PAIR unless the
// owner unticked it, re-derived an edited currency when the country
// changed, and after ANY failure offered "Create without a template" —
// which, after a response that was merely lost, sent a second request
// for a second pair. Here:
//
//   * the shape is chosen, and one TEST workspace is the default;
//   * what was sent is kept, with its request id, on the device, so a
//     lost reply or a restart retries the SAME creation;
//   * after an uncertain failure the payload may not change until the
//     retry has found out what happened;
//   * after an answer that says nothing was made it may, and a start from a
//     template offers the one without.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/storage/prefs_stores.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../auth/providers/auth_providers.dart';
import '../domain/business_start.dart';
import '../domain/business_start_draft.dart';
import '../domain/new_workspace.dart';
import '../domain/workspace.dart';
import '../providers/workspace_host_providers.dart';

part 'creation_intent.g.dart';

/// What a creation makes: how many workspaces, and whether one is real.
enum CreationShape {
  /// One development workspace. Watermarked, no real billing. Default.
  test,

  /// One production workspace. Its invoices are owed.
  real,

  /// A development and a production workspace with the same name.
  pair;

  WorkspaceEnvironment get environment => this == CreationShape.real
      ? WorkspaceEnvironment.production
      : WorkspaceEnvironment.development;

  bool get withTwin => this == CreationShape.pair;

  /// How many workspaces the server makes for this shape.
  int get workspaceCount => this == CreationShape.pair ? 2 : 1;

  /// Whether any workspace this creates can issue real invoices.
  bool get realBilling => this != CreationShape.test;
}

/// The payload a creation sends, and the id it is known by.
class CreationIntent {
  const CreationIntent({
    required this.requestId,
    required this.name,
    required this.countryCode,
    required this.currencyCode,
    required this.timezone,
    required this.shape,
    required this.templateId,
    this.start = const BusinessStartDraft(),
    this.language,
  });

  final String requestId;
  final String name;
  final String countryCode;
  final String currencyCode;
  final String timezone;
  final CreationShape shape;
  final String? templateId;

  /// What the person said the business is and does; without a kind on an enrolled host, and in a draft kept before the
  /// kind was asked.
  final BusinessStartDraft start;

  /// The language it was filled in; null in a draft of an earlier version. A repeated creation sends the one it was sent
  /// with, whatever the app speaks by then.
  final String? language;

  /// The one object the server is sent, with [start], what the draft comes to by the kinds read now.
  NewWorkspace toCreate(BusinessStart? start) => NewWorkspace(
        name: name,
        countryCode: countryCode,
        currencyCode: currencyCode,
        timezone: timezone,
        requestId: requestId,
        environment: shape.environment,
        withTwin: shape.withTwin,
        templateId: templateId,
        start: start?.inLanguage(language),
      );

  /// Same material payload — the fields the server would create from.
  /// The request id is not material: it is what the payload is known by.
  bool sameMaterial(CreationIntent other) =>
      name.trim() == other.name.trim() &&
      countryCode == other.countryCode &&
      currencyCode.trim().toUpperCase() ==
          other.currencyCode.trim().toUpperCase() &&
      timezone.trim() == other.timezone.trim() &&
      shape == other.shape &&
      templateId == other.templateId &&
      start == other.start &&
      language == other.language;

  Map<String, Object?> toJson() => {
        'requestId': requestId,
        'name': name,
        'countryCode': countryCode,
        'currencyCode': currencyCode,
        'timezone': timezone,
        'shape': shape.name,
        'templateId': templateId,
        'start': start.toJson(),
        'language': ?language,
      };

  static CreationIntent? fromJson(Object? json) {
    if (json is! Map) return null;
    final shape = CreationShape.values
        .where((s) => s.name == json['shape'])
        .firstOrNull;
    final requestId = json['requestId'];
    final name = json['name'];
    final country = json['countryCode'];
    final currency = json['currencyCode'];
    final timezone = json['timezone'];
    final template = json['templateId'];
    if (shape == null ||
        requestId is! String ||
        name is! String ||
        country is! String ||
        currency is! String ||
        timezone is! String ||
        (template != null && template is! String)) {
      return null;
    }
    return CreationIntent(
      requestId: requestId,
      name: name,
      countryCode: country,
      currencyCode: currency,
      timezone: timezone,
      shape: shape,
      templateId: template as String?,
      start: BusinessStartDraft.fromJson(JsonReader.orEmpty(json).raw('start')),
      language: JsonReader.orEmpty(json).textOrAbsent('language'),
    );
  }
}

/// What a failed creation says of the business it was to make.
enum CreationFailure {
  /// It may stand: no answer came, or none that settles it. Only the same request finds out.
  open,

  /// Nothing was made.
  nothingMade,

  /// Nothing was made, and the refusal says in a sentence of its own what is in the way: it stands in the way of a start
  /// without the template too.
  nothingMadeAsSaid,
}

/// The server's sentence while another attempt of the same creation is still at work: it has a code as a refusal has, but
/// the business may be made in the next moment.
@visibleForTesting
const String creationRunningSentence = 'that workspace is already being created';

/// What [error], the answer to a creation, says of the business. A creation is one transaction: a refusal of the server
/// and a statement it stopped leave nothing behind. [earlier]: an earlier answer to the same request never came. A business
/// that one made is what the server answers with before it refuses anything, so a refusal speaks for both; a statement it
/// stopped, and a session it no longer takes, speak only for this attempt.
CreationFailure creationFailureOf(Object error, {required bool earlier}) {
  final known = knownRefusalOf(error);
  if (known == KnownRefusal.currencyWithdrawn ||
      known == KnownRefusal.serverTakesNoBusiness ||
      error is BusinessStartProfileChanged) {
    return CreationFailure.nothingMadeAsSaid;
  }
  return switch (appFailureFrom(error)) {
    Refusal(:final code, :final message)
        when (code ?? '').isNotEmpty &&
            message != creationRunningSentence &&
            !(earlier && known == KnownRefusal.session) =>
      CreationFailure.nothingMade,
    TransportFailure(nothingDone: true) when !staysUnknown(error, earlier: earlier) => CreationFailure.nothingMade,
    _ => CreationFailure.open,
  };
}

/// A sent creation that no answer confirmed, and the account that sent it.
/// Nothing secret: no password, no token, no key.
class CreationDraft {
  const CreationDraft({
    required this.userId,
    required this.savedAt,
    required this.intent,
    this.failure = CreationFailure.open,
  });

  final String userId;
  final DateTime savedAt;
  final CreationIntent intent;

  /// What the last answer said; open while none came.
  final CreationFailure failure;

  /// Older than this, the draft is dropped rather than resumed: a server
  /// that did create the workspace shows it in the list by then.
  static const Duration lifetime = Duration(days: 7);

  /// The version written. The first one had no kind and no answers: it is read with its name and its place, and the
  /// person is asked the rest.
  static const int _version = 2;

  String encode() => jsonEncode({
        'v': _version,
        'userId': userId,
        'savedAt': savedAt.toUtc().toIso8601String(),
        'intent': intent.toJson(),
        if (failure != CreationFailure.open) 'failure': failure.name,
      });

  /// The draft in [raw] if it is [userId]'s and still fresh at [now].
  /// Another account's draft, an expired one or a malformed one is null:
  /// never resumed, never shown.
  static CreationDraft? decodeFor(String? raw,
      {required String? userId, required DateTime now}) {
    if (raw == null || userId == null) return null;
    Object? json;
    try {
      json = jsonDecode(raw);
    } on FormatException catch (e, st) {
      TraceLogger.instance.log(TraceLevel.debug, 'workspace', 'creation_intent: FormatException handled', error: e, stackTrace: st);
      return null;
    }
    if (json is! Map || !const {1, _version}.contains(json['v']) || json['userId'] != userId) {
      return null;
    }
    final savedAt = DateTime.tryParse('${json['savedAt']}');
    final intent = CreationIntent.fromJson(json['intent']);
    if (savedAt == null || intent == null) return null;
    if (now.toUtc().difference(savedAt.toUtc()) > lifetime) return null;
    // a word of a later version settles nothing here
    final failure = CreationFailure.values.asNameMap()['${json['failure']}'] ?? CreationFailure.open;
    return CreationDraft(userId: userId, savedAt: savedAt, intent: intent, failure: failure);
  }
}

/// #5287 -- whether [error] is the server refusing the currency as withdrawn on the new workspace's day (DKR04,
/// 1218). Nothing was made, and the person picks another currency in the form they filled.
bool isCurrencyWithdrawnRefusal(Object error) => knownRefusalOf(error) == KnownRefusal.currencyWithdrawn;

/// Whether [error] is the server taking no new business (DKR05): it filled up, or was closed, since the first step asked.
/// Nothing was made.
bool isServerFullRefusal(Object error) => knownRefusalOf(error) == KnownRefusal.serverTakesNoBusiness;

/// The device's copy of the one pending creation.
abstract class CreationDraftStore {
  Future<String?> read();
  Future<void> write(String? draft);
}

class _PrefsCreationDraftStore extends PrefsStringStore
    implements CreationDraftStore {
  const _PrefsCreationDraftStore() : super('workspace_creation_draft');
}

class InMemoryCreationDraftStore implements CreationDraftStore {
  InMemoryCreationDraftStore([this.value]);
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String? draft) async => value = draft;
}

@Riverpod(keepAlive: true)
CreationDraftStore creationDraftStore(Ref ref) =>
    const _PrefsCreationDraftStore();

/// #1636 — the pending creation, for the account signed in now. The
/// wizard asks this; it never reads the store or the account itself.
///
/// #2562 C2c -- the one draft slot is this server's: while a creation runs
/// on a chosen host ([_onHost]), nothing is resumed, kept or cleared, so a
/// draft is never resent to another server than the one it went to.
class CreationDrafts {
  const CreationDrafts(this._store, this._userId, this._clock,
      [this._onHost = _never]);

  final CreationDraftStore _store;
  final String? Function() _userId;
  final Clock _clock;
  final bool Function() _onHost;
  static bool _never() => false;

  /// The draft this account left, while fresh; null otherwise.
  Future<CreationDraft?> pending() async => _onHost()
      ? null
      : CreationDraft.decodeFor(
          await _store.read(),
          userId: _userId(),
          now: _clock.now(),
        );

  /// Sends [intent] with [send]. It is kept before it leaves, and an answer that says nothing was made is kept with it.
  /// [earlier]: an earlier answer to the same request never came.
  Future<T> sending<T>(CreationIntent intent, Future<T> Function() send, {required bool earlier}) async {
    await _keep(intent, CreationFailure.open);
    try {
      return await send();
    } on Object catch (e, st) {
      // trace-exempt: rethrown with its stack; runGuarded traces it.
      final failure = creationFailureOf(e, earlier: earlier);
      if (failure != CreationFailure.open) await _keep(intent, failure);
      Error.throwWithStackTrace(e, st);
    }
  }

  /// Without an account there is nobody to resume it for, so nothing is kept.
  Future<void> _keep(CreationIntent intent, CreationFailure failure) async {
    final userId = _userId();
    if (userId == null || _onHost()) return;
    await _store.write(CreationDraft(
      userId: userId,
      savedAt: _clock.now(),
      intent: intent,
      failure: failure,
    ).encode());
  }

  /// The creation was confirmed: nothing is pending any more.
  Future<void> confirmed() async {
    if (!_onHost()) await _store.write(null);
  }
}

@riverpod
CreationDrafts creationDrafts(Ref ref) {
  final auth = ref.watch(authRepositoryProvider);
  final creation = ref.watch(creationHostProvider.notifier);
  return CreationDrafts(
    ref.watch(creationDraftStoreProvider),
    () => auth.currentUserId,
    ref.watch(realClockProvider),
    creation.isHeld,
  );
}
