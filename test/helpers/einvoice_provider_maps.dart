// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- the e-invoice connectors and their fields by their stored names: the shape the parity lint
// compares with connectors.ts and the server's classification. The app itself reads the enums.
import 'package:deskilo/features/money/domain/einvoice_providers.dart';

/// The connectors and their fields by stored name, for the parity lint against connectors.ts.
final Map<String, List<String>> eInvoiceProviderFields = {
  for (final p in EInvoiceProvider.offered) p.wire: [for (final f in p.fields) f.wire],
};

/// The secret fields by stored name, for the parity lint against the server's classification.
final Set<String> eInvoiceSecretFields = {
  for (final f in EInvoiceField.values) if (f.secret) f.wire,
};

/// The documented sandboxes by stored names, for the parity lint against connectors.ts.
final Map<String, Map<String, String>> eInvoiceSandboxDefaults = {
  for (final p in EInvoiceProvider.offered)
    if (p.sandbox.isNotEmpty) p.wire: {for (final e in p.sandbox.entries) e.key.wire: e.value},
};
