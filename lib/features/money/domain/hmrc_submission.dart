// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2470 — submitting a prepared UK VAT return to HMRC (Making Tax Digital).
//
// The nine boxes come from `mtd_boxes.dart` (the same the bridging CSV
// writes); the server recomputes them from the prepared return and refuses
// any difference. Only a receipt from HMRC files the return, on the server;
// a timeout or an empty answer is UNCONFIRMED: nothing is filed, no receipt is
// invented, and nothing is retried automatically.

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import '../../../core/failure/app_failure.dart';

/// The state of the workspace's HMRC sign-in.
enum HmrcLink { pending, connected, expired, error }

/// The workspace's live HMRC connection.
class HmrcConnection {
  const HmrcConnection({
    required this.id,
    required this.issuerSiteId,
    required this.link,
    this.statusDetail = '',
  });

  final String id;
  final String issuerSiteId;
  final HmrcLink link;
  final String statusDetail;

  bool get isConnected => link == HmrcLink.connected;

  factory HmrcConnection.fromReader(JsonReader r) => HmrcConnection(
    id: r.string('id'),
    issuerSiteId: r.string('issuer_site_id'),
    link: switch (r.stringOrNull('status')) {
      'connected' => HmrcLink.connected,
      'expired' => HmrcLink.expired,
      'error' => HmrcLink.error,
      _ => HmrcLink.pending,
    },
    statusDetail: r.stringOr('status_detail'),
  );
}

/// What the VAT returns screen needs before it offers the submission.
class HmrcState {
  const HmrcState({
    this.vrn,
    this.connection,
    this.demo = false,
    this.unconfirmedDeclarationIds = const [],
    this.recoveryMarkers = const {},
  });

  /// The Demo's synthetic HMRC: no sign-in page opens and no call is made.
  final bool demo;

  /// The nine digits of the space's UK VAT number; null when it has none.
  final String? vrn;
  final HmrcConnection? connection;

  /// Returns whose last submission ended unconfirmed: they stay off until the
  /// person says they checked at HMRC, on any device and after a reload.
  final List<String> unconfirmedDeclarationIds;

  /// Attempt identifiers for an explicit checked-at-HMRC decision.
  final Map<String, String> recoveryMarkers;

  factory HmrcState.fromJson(Object? json) {
    final r = JsonReader.orEmpty(json, context: 'hmrc_connection_v1');
    return HmrcState(
      vrn: r.stringOrNull('vrn'),
      unconfirmedDeclarationIds: r.strings('unconfirmed_declaration_ids'),
      recoveryMarkers: {
        for (final entry in (r.objectOrNull('recovery_markers')?.json ?? const {}).entries)
          if (entry.value is String) entry.key: entry.value as String,
      },
      connection: r.objectOrNull('connection') == null
          ? null
          : HmrcConnection.fromReader(r.objectOrNull('connection')!),
    );
  }
}

/// HMRC's receipt for an accepted return.
class HmrcReceipt {
  const HmrcReceipt({
    required this.formBundleNumber,
    this.processingDate = '',
    this.chargeRefNumber,
  });

  final String formBundleNumber;
  final String processingDate;
  final String? chargeRefNumber;

  factory HmrcReceipt.fromJson(Object? json) {
    final r = JsonReader.orEmpty(json, context: 'hmrc receipt');
    return HmrcReceipt(
      formBundleNumber: r.stringOr('formBundleNumber'),
      processingDate: r.stringOr('processingDate'),
      chargeRefNumber: r.stringOrNull('chargeRefNumber'),
    );
  }
}

/// Why a submission did not go through; the person is told which.
enum HmrcRefusal {
  notAllowed,
  notConfigured,
  notConnected,
  wrongRegistration,
  signInAgain,
  figuresDiffer,
  acquisitionNotSupported,
  noOpenObligation,
  alreadySubmitted,
  notAuthorised,
  refused,
  busy,
  inFlight,
  acceptedForOtherFigures,

  /// The business stands on a date somebody chose, so nothing goes out.
  chosenDate,
  fraudHeadersMissing,
  unreachable,
  other,
}

/// What HMRC took. [recorded] false: HMRC took the return but it could not
/// be recorded here; the receipt is kept on the server and a new attempt
/// files it without posting again. A [demo] receipt is simulated: no HMRC
/// call was made.
final class HmrcFiling {
  const HmrcFiling(this.receipt, {this.demo = false, this.recorded = true});

  final HmrcReceipt receipt;
  final bool demo;
  final bool recorded;
}

/// Refused; nothing was filed. The cause of the submission's refusal.
final class HmrcRefusalCause implements TypedRefusal {
  const HmrcRefusalCause(
    this.refusal, {
    this.code = '',
    this.missing = const [],
  });

  final HmrcRefusal refusal;

  /// HMRC's or the server's own code, never a token.
  final String code;

  /// The fraud-prevention values the browser did not supply.
  final List<String> missing;

  @override
  String toString() => 'HmrcRefusalCause($refusal, $code)';
}

/// The return may have reached HMRC (timeout, empty answer): nothing is
/// filed here, and the person checks at HMRC before trying again. The cause
/// of the submission's not-reached outcome.
@visibleForTesting
final class HmrcUnconfirmed implements Exception {
  const HmrcUnconfirmed({this.code = ''});

  final String code;

  @override
  String toString() => 'HmrcUnconfirmed($code)';
}

/// Filed and recorded, with HMRC's receipt.
CommandOutcome<HmrcFiling> hmrcFiled(HmrcReceipt receipt, {bool demo = false}) =>
    CommandDone(HmrcFiling(receipt, demo: demo));

/// HMRC took it; it could not be recorded here.
CommandOutcome<HmrcFiling> hmrcAcceptedNotRecorded(HmrcReceipt receipt) =>
    CommandDone(HmrcFiling(receipt, recorded: false));

/// Refused; nothing was filed.
CommandOutcome<HmrcFiling> hmrcRefused(
  HmrcRefusal refusal, {
  String code = '',
  List<String> missing = const [],
}) => CommandRefused(
  Refusal(
    code: code.isEmpty ? null : code,
    cause: HmrcRefusalCause(refusal, code: code, missing: missing),
  ),
);

/// It may have reached HMRC: nothing is filed here.
CommandOutcome<HmrcFiling> hmrcUnconfirmed({String code = ''}) =>
    CommandUnreached(TransportFailure(HmrcUnconfirmed(code: code)));

/// The refusal of [outcome], or null when it was not refused.
HmrcRefusalCause? hmrcRefusalOf(CommandOutcome<HmrcFiling>? outcome) =>
    switch (outcome) {
      CommandRefused(refusal: Refusal(cause: final HmrcRefusalCause cause)) =>
        cause,
      _ => null,
    };

/// The filing of [outcome] when HMRC took it, recorded or not.
HmrcFiling? hmrcFilingOf(CommandOutcome<HmrcFiling>? outcome) =>
    switch (outcome) {
      CommandDone(:final value) => value,
      _ => null,
    };

/// What only the person's browser knows (HMRC's fraud-prevention headers of
/// connection method WEB_APP_VIA_SERVER). The server adds its own side and
/// never guesses a value.
class HmrcClientValues {
  const HmrcClientValues({
    required this.browserJsUserAgent,
    required this.deviceId,
    required this.timezone,
    required this.screens,
    required this.windowSize,
    required this.doNotTrack,
  });

  final String browserJsUserAgent;
  final String deviceId;

  /// `UTC+01:00`.
  final String timezone;

  /// `width=1920&height=1080&scaling-factor=1&colour-depth=24`.
  final String screens;

  /// `width=1256&height=803`.
  final String windowSize;
  final bool doNotTrack;

  Map<String, Object?> toJson() => {
    'browser_js_user_agent': browserJsUserAgent,
    'device_id': deviceId,
    'timezone': timezone,
    'screens': screens,
    'window_size': windowSize,
    'do_not_track': doNotTrack,
  };
}

/// The HMRC submission port.
abstract interface class HmrcRepository {
  /// The space's UK VAT number and its live HMRC connection.
  Future<HmrcState> state(String workspaceId);

  /// The HMRC sign-in page for [issuerSiteId]; the person comes back to the
  /// app when HMRC redirects.
  Future<Uri> startConnect(String workspaceId, String issuerSiteId);

  /// Submits the prepared return [declarationId]. [boxes] are the nine boxes
  /// the screen shows (pounds); the server compares them with its own.
  Future<CommandOutcome<HmrcFiling>> submit({
    required String declarationId,
    required String connectionId,
    required Map<String, num> boxes,
    required HmrcClientValues client,
    String? recoveryMarker,
  });
}
