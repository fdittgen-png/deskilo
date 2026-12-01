// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:meta/meta.dart';

/// One field a connector needs, as the stored credentials name it ([wire]). A secret is typed, stored
/// in Vault (0414) and never shown again: the screen only says that one is set. An address field takes
/// a URL keyboard.
enum EInvoiceField {
  endpoint('endpoint'),
  authValue('auth_value', secret: true),
  baseUrl('base_url', url: true),
  apiKey('api_key', secret: true),
  legalEntityId('legal_entity_id'),
  tokenUrl('token_url', url: true),
  clientId('client_id'),
  clientSecret('client_secret', secret: true),
  loginUrl('login_url', url: true),
  username('username'),
  password('password', secret: true),
  nip('nip'),
  ksefToken('ksef_token', secret: true),
  cif('cif'),
  accessToken('access_token', secret: true),
  clientCertificate('client_certificate', secret: true),
  privateKey('private_key', secret: true);

  const EInvoiceField(this.wire, {this.secret = false, this.url = false});

  final String wire;
  final bool secret;
  final bool url;

  /// The key of this field in the test environment.
  String get testKey => eInvoiceTestKey(wire);
}

/// #2358 — the connectors the send-e-invoice function speaks, and what each needs before it can send.
/// Mirrors `requiredFields` and `SANDBOX` in supabase/functions/send-e-invoice/connectors.ts, which
/// test/lint/einvoice_providers_test.dart keeps in step: the screen asks for exactly what the function
/// will refuse without. Decoded once from the stored name ([fromWire]).
enum EInvoiceProvider {
  generic('generic', [EInvoiceField.endpoint, EInvoiceField.authValue]),
  peppol('peppol', [EInvoiceField.baseUrl, EInvoiceField.apiKey, EInvoiceField.legalEntityId],
      sandbox: {EInvoiceField.baseUrl: 'https://api.storecove.com'}),
  frPa('fr_pa', [EInvoiceField.baseUrl, EInvoiceField.tokenUrl, EInvoiceField.clientId, EInvoiceField.clientSecret]),
  itSdi('it_sdi', [EInvoiceField.baseUrl, EInvoiceField.loginUrl, EInvoiceField.username, EInvoiceField.password],
      sandbox: {
        EInvoiceField.baseUrl: 'https://api-sandbox.acubeapi.com',
        EInvoiceField.loginUrl: 'https://common-sandbox.api.acubeapi.com/login',
      }),
  plKsef('pl_ksef', [EInvoiceField.baseUrl, EInvoiceField.nip, EInvoiceField.ksefToken],
      sandbox: {EInvoiceField.baseUrl: 'https://ksef-test.mf.gov.pl/api/v2'}),
  roEfactura('ro_efactura', [EInvoiceField.baseUrl, EInvoiceField.cif, EInvoiceField.accessToken],
      sandbox: {EInvoiceField.baseUrl: 'https://api.anaf.ro/test/FCTEL/rest'}),
  esVerifactu('es_verifactu', [EInvoiceField.baseUrl, EInvoiceField.clientCertificate, EInvoiceField.privateKey],
      sandbox: {
        EInvoiceField.baseUrl: 'https://prewww1.aeat.es/wlpl/TIKE-CONT/ws/SistemaFacturacion/VerifactuSOAP',
      }),

  /// A connector a newer server names and this app does not know: it is named neutrally, offers no
  /// fields and is never sent.
  unknown('', []);

  const EInvoiceProvider(this.wire, this.fields, {this.sandbox = const {}});

  final String wire;
  final List<EInvoiceField> fields;

  /// The documented test environment, offered as the field's hint so an owner trying a sandbox does
  /// not have to look the address up. A French accredited platform has none shared: its URLs are its own.
  final Map<EInvoiceField, String> sandbox;

  /// The connectors an owner can choose.
  static final offered = [for (final p in values) if (p != unknown) p];

  /// The connector a stored name means; a name this app does not know is [unknown], never [generic].
  static EInvoiceProvider fromWire(String? raw) =>
      offered.firstWhere((p) => p.wire == raw, orElse: () => unknown);
}

/// #3882 — the key a connector field has in the test environment: the function reads `<field>_uat` for
/// a sandbox send and never falls back to the production key, and the server classifies the suffixed
/// key like its base (a secret stays a secret).
String eInvoiceTestKey(String field) => '${field}_uat';

/// The connectors and their fields by stored name, for the parity lint against connectors.ts.
@visibleForTesting
final Map<String, List<String>> eInvoiceProviderFields = {
  for (final p in EInvoiceProvider.offered) p.wire: [for (final f in p.fields) f.wire],
};

/// The secret fields by stored name, for the parity lint against the server's classification.
@visibleForTesting
final Set<String> eInvoiceSecretFields = {
  for (final f in EInvoiceField.values) if (f.secret) f.wire,
};

/// The documented sandboxes by stored names, for the parity lint against connectors.ts.
@visibleForTesting
final Map<String, Map<String, String>> eInvoiceSandboxDefaults = {
  for (final p in EInvoiceProvider.offered)
    if (p.sandbox.isNotEmpty) p.wire: {for (final e in p.sandbox.entries) e.key.wire: e.value},
};
