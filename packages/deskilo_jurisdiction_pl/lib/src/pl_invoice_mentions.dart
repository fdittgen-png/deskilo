// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Polish invoice mentions: the words of a reverse charge. The law adds no line to an invoice beyond the Directive's list here.
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';

/// Bumped in the same commit as any change of what this add-on states.
const plInvoiceMentionsImplementationVersion = '1';

/// The Polish invoice mentions.
class PlInvoiceMentions extends InvoiceMentionsContribution {
  const PlInvoiceMentions();

  @override
  CapabilityDescriptor get descriptor => const CapabilityDescriptor(
    moduleId: 'pl.invoice_mentions',
    implementationVersion: plInvoiceMentionsImplementationVersion,
    contractVersion: invoiceMentionsContractVersion,
    formatVersion: 'reverse-charge',
    capabilityId: 'invoice_mentions.PL',
  );

  /// Source: Ministry of Finance, information sheet on the logical structure FA(3), August 2026, field P_18: the invoice bears the
  /// words of art. 106e(1)(18) of the VAT act.
  @override
  String get reverseChargeWords => 'odwrotne obciążenie';

  @override
  List<String> mentions(InvoiceMentionContext context) => const [];
}
