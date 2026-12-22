// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Live issuing through a country's national e-invoicing channel, as the
// server says it of each issuer: authorised by evidence the installation's
// operator recorded, kept open from before that evidence was asked for, closed
// by a change, or waiting. The business reads its own issuers; the operator
// reads the installation's and records the evidence.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// Where live issuing stands for one issuer.
enum NationalChannelState {
  authorised('authorised'),
  keptOpen('kept_open'),
  changed('changed'),
  waiting('waiting');

  const NationalChannelState(this.wire);

  final String wire;

  /// The state the server calls [wire]; a word this app does not know reads as
  /// waiting, which promises nothing.
  static NationalChannelState fromWire(String wire) => values.firstWhere((s) => s.wire == wire, orElse: () => waiting);

  /// Whether invoices are issued in this state.
  bool get issues => this == authorised || this == keptOpen;
}

/// One issuer of a business and its national channel.
class NationalChannelIssuer {
  const NationalChannelIssuer({
    required this.country,
    required this.channel,
    required this.name,
    required this.state,
    this.workspaceId = '',
    this.vatId = '',
    this.legalId = '',
    this.connection = '',
    this.tested = false,
    this.reference = '',
    this.authorisedOn,
    this.recordedBy = '',
  });

  /// The issuer as `national_channel_states` answers it.
  factory NationalChannelIssuer.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'national_channel');
    return NationalChannelIssuer(
      workspaceId: r.stringOrNull('workspace_id') ?? '',
      country: r.string('country'),
      channel: r.string('channel'),
      name: r.string('name'),
      vatId: r.stringOrNull('vat_id') ?? '',
      legalId: r.stringOrNull('legal_id') ?? '',
      connection: r.stringOrNull('connection') ?? '',
      tested: r.boolOr('tested', fallback: false),
      state: NationalChannelState.fromWire(r.string('state')),
      reference: r.stringOrNull('reference') ?? '',
      authorisedOn: DateTime.tryParse(r.stringOrNull('authorised_on') ?? ''),
      recordedBy: r.stringOrNull('recorded_by') ?? '',
    );
  }

  /// The issuers in the server's list [json].
  static List<NationalChannelIssuer> listFromJson(Object? json) => [
    for (final row in (json as List?) ?? const []) NationalChannelIssuer.fromJson(row),
  ];

  final String workspaceId;
  final String country;
  final String channel;
  final String name;
  final String vatId;
  final String legalId;

  /// A digest of the configured connection, never a credential; empty while
  /// the business has none for the channel.
  final String connection;

  /// The channel's test environment accepted a document of this configuration.
  final bool tested;
  final NationalChannelState state;
  final String reference;
  final DateTime? authorisedOn;
  final String recordedBy;

  /// The tax numbers the issuer states, as one text.
  String get taxNumbers => [vatId, legalId].where((s) => s.trim().isNotEmpty).join(' / ');

  /// Whether evidence can be recorded now: there is an issuer to name, a
  /// connection to hold it for, and none recorded for both yet.
  bool get recordable => state != NationalChannelState.authorised && connection.isNotEmpty && taxNumbers.isNotEmpty;
}

/// What the installation's operator reads and records.
abstract interface class NationalChannelAuthorisations {
  /// The issuers with a connection, or that issue without evidence.
  Future<List<NationalChannelIssuer>> issuers();

  /// Records the production authorisation of [issuer], for the tax numbers and
  /// the connection it was shown with.
  Future<void> authorise(NationalChannelIssuer issuer, {required String reference, required DateTime authorisedOn});
}
