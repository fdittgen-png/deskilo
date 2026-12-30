// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/features/money/domain/einvoice_gateway.dart';
import 'package:deskilo/features/money/domain/einvoice_transmissions.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart'
    show EInvoiceFormat;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../codes/dk_code.dart';
import '../../../instance/national_channels.dart';
import '../demo_money.dart';
import '../demo_workspace_domain.dart';

/// #2591 — the demo's e-invoice transmission and its channel credentials,
/// answered from one space's in-memory money store ([DemoMoney]);
/// every other port of that space reads and writes the same store.
class DemoEInvoiceTransmissions implements EInvoiceTransmissions {
  DemoEInvoiceTransmissions(this._m);

  final DemoMoney _m;

  /// The keys that are never shown again, of the live and of the test environment.
  static final _secretKeys = {
    for (final f in EInvoiceField.values)
      if (f.secret) ...[f.wire, f.testKey],
  };

  /// The keys that say where a French platform is.
  static final _addressKeys = {EInvoiceField.baseUrl.wire, EInvoiceField.tokenUrl.wire};

  /// #3883 — the demo's latest sandbox test document.
  EInvoiceTestVerdict testVerdict = EInvoiceTestVerdict.none;
  String testId = '';
  int tests = 0;

  /// What the demo server refuses the next saving of the platform with, or null where it takes it; a test sets it.
  Exception? credentialsRefusal;

  /// #4120 — the Demo's invoices are sent as they were issued: nothing of a
  /// sending is today's.
  @override
  Future<EInvoiceSendBasis> fetchSendBasis(String invoiceId) async =>
      EInvoiceSendBasis.sameAsToday;

  /// #4120 — the Demo keeps no sent document: refused as for an invoice never
  /// sent, the server's answer.
  @override
  Future<SentEInvoiceDocument> fetchSentDocument(String invoiceId) async =>
      throw const PostgrestException(
        message: 'no sent document for this invoice',
        code: DkCode.dkn01,
      );

  @override
  Future<EInvoiceGatewayConfig> fetchEInvoiceGateway(
    String workspaceId,
  ) async => _m.einvoiceGateway;

  @override
  Future<Map<String, InvoiceTransmission>> fetchInvoiceTransmissions(
    String workspaceId,
  ) async => Map.of(_m.transmissions);

  @override
  Future<EInvoiceProviderStatus> fetchEInvoiceStatus(
    String workspaceId,
  ) async => EInvoiceProviderStatus(
    // a platform that answers has its access stored, as on the server
    configured: _m.einvoiceConfig.isNotEmpty || _m.einvoiceGateway.configured,
    provider: switch (_m.einvoiceConfig['provider']) {
      final stored? => EInvoiceProvider.fromWire(stored),
      null => _m.einvoiceGateway.provider,
    },
    fields: {
      for (final entry in _m.einvoiceConfig.entries)
        if (!_secretKeys.contains(entry.key)) entry.key: entry.value,
    },
    secretsSet: [for (final key in _m.einvoiceConfig.keys) if (_secretKeys.contains(key)) key],
  );

  @override
  Future<EInvoiceSubmission> sendEInvoice({
    required String workspaceId,
    required String invoiceId,
    required String fileName,
    required String mimeType,
    required List<int> bytes,
    String environment = 'prod',
    String destination = 'government',
    String format = '',
    String receiverScheme = '',
    String receiverId = '',
  }) async {
    _m.sentEInvoices.add((
      invoiceId: invoiceId,
      fileName: fileName,
      bytes: bytes.length,
      environment: environment,
      destination: destination,
    ));
    _m.transmissions[invoiceId] = InvoiceTransmission(
      id: 'transmission-${_m.sentEInvoices.length}',
      format: format,
      invoiceId: invoiceId,
      status: _m.einvoiceOutcome,
      sentAt: _m.clock(),
      externalId: 'platform-${_m.sentEInvoices.length}',
      environment: environment,
      destination: destination,
    );
    return EInvoiceSubmission(
      status: _m.einvoiceOutcome,
      externalId: 'platform-${_m.sentEInvoices.length}',
      detail: _m.einvoiceOutcome == EInvoiceSubmissionStatus.accepted
          ? ''
          : 'the platform said no',
    );
  }

  /// #2358 — the demo platform answers at once: delivered.
  @override
  Future<EInvoiceSubmission> requestEInvoiceReceipt({
    required String workspaceId,
    required String transmissionId,
  }) async {
    for (final MapEntry(:key, :value) in _m.transmissions.entries) {
      if (value.id == transmissionId) {
        _m.transmissions[key] = value.copyWithReceipt(const {
          'state': 'delivered',
        });
      }
    }
    return const EInvoiceSubmission(status: EInvoiceSubmissionStatus.accepted);
  }

  /// #3335 — mirrors the server: only an `uncertain` submission settles,
  /// with a reason and the evidence, and a second resolution changes
  /// nothing.
  @override
  Future<EInvoiceResolveResult> resolveEInvoiceTransmission({
    required String workspaceId,
    required String transmissionId,
    required EInvoiceResolution resolution,
    required String reason,
    required String evidence,
    bool documentRejected = false,
  }) async {
    if (einvoiceResolutionProblem(reason: reason, evidence: evidence) != null) {
      return const EInvoiceResolveResult(
        resolved: false,
        error: 'a reason and the evidence are required',
      );
    }
    for (final MapEntry(:key, :value) in _m.transmissions.entries) {
      if (value.id != transmissionId) continue;
      if (value.status != EInvoiceSubmissionStatus.uncertain) {
        return const EInvoiceResolveResult(
          resolved: false,
          error: 'already_settled',
        );
      }
      _m.transmissions[key] = value.copyWithStatus(switch (resolution) {
        EInvoiceResolution.accepted => EInvoiceSubmissionStatus.accepted,
        EInvoiceResolution.rejected => EInvoiceSubmissionStatus.rejected,
        EInvoiceResolution.failed => EInvoiceSubmissionStatus.failed,
      });
      return const EInvoiceResolveResult(resolved: true);
    }
    return const EInvoiceResolveResult(resolved: false, error: 'unknown');
  }

  @override
  Future<void> setEInvoiceCredentials(
    String workspaceId,
    Map<String, String> config,
  ) async {
    if (credentialsRefusal case final refusal?) throw refusal;
    // the page sends the customer's own service back as it is stored: only a change of it is refused
    if (config.entries.any((e) =>
        e.key.startsWith('customer_') && e.value.trim().isNotEmpty && e.value.trim() != _m.einvoiceConfig[e.key])) {
      _m.functions?.require(WorkspaceFeature.einvoiceCustomerDelivery, workspaceId,
          oneOf: const [WorkspacePermission.manageIntegrations]);
    }
    // Mirrors the RPC: a stored secret stays only while the connection stays at its addresses.
    final moved = _addressKeys.any((k) {
      final next = (config[k] ?? '').trim();
      return next.isNotEmpty && next != _m.einvoiceConfig[k];
    });
    if (moved) _m.einvoiceConfig.remove(EInvoiceField.clientSecret.wire);
    // Mirrors the RPC: blank fields keep their stored value.
    config.forEach((key, value) {
      if (value.trim().isNotEmpty) _m.einvoiceConfig[key] = value.trim();
    });
  }

  /// What the demo platform says of the access: a test account, as nothing leaves the Demo. A test sets another answer.
  EInvoiceConnection connection = const EInvoiceConnection(live: false);

  /// How receiving stands in the Demo.
  EInvoiceReceiving receiving = const EInvoiceReceiving(everOn: false);

  /// Why the demo server does not turn receiving on, or null where it does; a test sets it.
  Exception? receivingRefusal;

  @override
  Future<EInvoiceConnection> checkEInvoiceConnection(String workspaceId) async => connection;

  @override
  Future<EInvoiceReceiving> fetchEInvoiceReceiving(String workspaceId) async => receiving;

  /// Mirrors the RPC: turning on forgets the last problem, turning off keeps when the platform was read and that it was
  /// on.
  @override
  Future<void> setEInvoiceReceiving(String workspaceId, {required bool on}) async {
    if (receivingRefusal case final refusal? when on) throw refusal;
    receiving = EInvoiceReceiving(
      receiving: on,
      everOn: on || (receiving.everOn ?? false),
      lastAskedAt: receiving.lastAskedAt,
      problem: on ? null : receiving.problem,
    );
  }

  /// Mirrors the RPC: without the access nothing is received either, and a new access does not start it by itself.
  @override
  Future<void> clearEInvoiceCredentials(String workspaceId) async {
    _m.einvoiceConfig.clear();
    _m.einvoiceGateway = EInvoiceGatewayConfig.notConfigured;
    receiving = EInvoiceReceiving(
      everOn: receiving.everOn,
      lastAskedAt: receiving.lastAskedAt,
      problem: receiving.problem,
    );
  }

  /// #3883 — offered where the configured channel is the SdI, the one whose
  /// verdict opens an issuing gate; the demo's test awaits until a test
  /// settles it.
  /// What the demo server says of the business's issuers; a test sets it.
  List<NationalChannelIssuer> nationalChannels = const [];

  @override
  Future<List<NationalChannelIssuer>> fetchNationalChannels(String workspaceId) async => nationalChannels;

  @override
  Future<EInvoiceTestState> fetchEInvoiceTest(String workspaceId) async =>
      _m.einvoiceGateway.provider == EInvoiceProvider.itSdi
      ? EInvoiceTestState(
          available: true,
          format: EInvoiceFormat.fatturaPa.name,
          transmissionId: testId,
          verdict: testVerdict,
        )
      : EInvoiceTestState.unavailable;

  @override
  Future<EInvoiceTestSent> sendEInvoiceTest({
    required String workspaceId,
    required String fileName,
    required String format,
    required List<int> bytes,
  }) async {
    if (_m.einvoiceGateway.provider != EInvoiceProvider.itSdi) {
      return const EInvoiceTestSent(refusal: EInvoiceTestRefusal.unavailable);
    }
    if (testVerdict == EInvoiceTestVerdict.awaiting) {
      return const EInvoiceTestSent(refusal: EInvoiceTestRefusal.pending);
    }
    testId = 'demo-test-${++tests}';
    testVerdict = EInvoiceTestVerdict.awaiting;
    return const EInvoiceTestSent(refusal: EInvoiceTestRefusal.none);
  }
}
