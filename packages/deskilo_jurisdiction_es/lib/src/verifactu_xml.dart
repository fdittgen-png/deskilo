// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Verifactu record as the file the AEAT reads. The record itself, its
// huella and the chain stand in `verifactu.dart`.
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';
import 'package:xml/xml.dart';

import 'vat_register_es.dart' show esOperationOf;
import 'verifactu.dart';

/// The AEAT schema the record elements belong to.
const _verifactuNamespace =
    'https://www2.agenciatributaria.gob.es/static_files/common/internet/'
    'dep/aplicaciones/es/aeat/tike/cont/ws/SuministroInformacion.xsd';

/// The software that produced the record (SistemaInformatico). The
/// producer's NIF is the software maker's, which an instance operator
/// states in its connector configuration.
class VerifactuSystem {
  const VerifactuSystem({
    this.producerName = 'DesKilo',
    this.producerNif = '',
    this.version = '1.0',
    this.installationNumber = '1',
  });

  final String producerName;
  final String producerNif;
  final String version;
  final String installationNumber;
}

/// One entry of the breakdown: [total] for a buyer in [buyerCountry], written with [el]. Its key and its cause are those of the SII
/// ([esOperationOf]), so that both name one cause.
void _breakdownEntry(RegisterVatLine total, String buyerCountry, void Function(String name, String text) el) {
  final op = esOperationOf(total.category, buyerCountry, nature: total.nature);
  // Only what is subject and not exempt states a rate and a tax (S1 the seller's, S2 the customer's).
  final stated = op.exemption.isEmpty && op.qualification.startsWith('S');
  el('Impuesto', '01');
  el('ClaveRegimen', op.key);
  if (op.exemption.isEmpty) {
    el('CalificacionOperacion', op.qualification);
  } else {
    el('OperacionExenta', op.exemption);
  }
  if (stated) el('TipoImpositivo', total.percent.toStringAsFixed(2));
  el('BaseImponibleOimporteNoSujeto', verifactuAmount(total.netCents));
  if (stated) el('CuotaRepercutida', verifactuAmount(total.vatCents));
}

/// The record as the AEAT's RegistroAlta element, in the schema's
/// element order (an out-of-order record is refused before any rule).
String verifactuRecordXml(
  VerifactuRecord r, {
  required String issuerName,
  String description = 'Servicios de espacio de trabajo',
  VerifactuSystem system = const VerifactuSystem(),
}) {
  final b = XmlBuilder();
  void el(String name, String text) =>
      b.element('sum1:$name', nest: () => b.text(text));
  void id(String nif, String number, String date) {
    el('IDEmisorFactura', nif);
    el('NumSerieFactura', number);
    el('FechaExpedicionFactura', date);
  }

  b.element(
    'sum1:RegistroAlta',
    nest: () {
      b.namespace(_verifactuNamespace, 'sum1');
      el('IDVersion', '1.0');
      b.element(
        'sum1:IDFactura',
        nest: () => id(r.issuerNif, r.number, r.issueDate),
      );
      el('NombreRazonEmisor', issuerName);
      el('TipoFactura', r.type);
      // A rectification "por diferencias" states the change itself.
      if (r.type.startsWith('R')) el('TipoRectificativa', 'I');
      // #4560 -- the invoice it rectifies, by the issuer's NIF, its number
      // and its date (Validaciones §4: only on R1-R5).
      if (r.rectifiedNumber.isNotEmpty) {
        b.element(
          'sum1:FacturasRectificadas',
          nest: () => b.element(
            'sum1:IDFacturaRectificada',
            nest: () => id(r.issuerNif, r.rectifiedNumber, r.rectifiedIssueDate),
          ),
        );
      }
      if (r.operationDate.isNotEmpty) el('FechaOperacion', r.operationDate);
      el('DescripcionOperacion', description);
      if (r.buyerNif.isNotEmpty) {
        b.element(
          'sum1:Destinatarios',
          nest: () {
            b.element(
              'sum1:IDDestinatario',
              nest: () {
                el('NombreRazon', r.buyerName);
                el('NIF', r.buyerNif);
              },
            );
          },
        );
      }
      b.element(
        'sum1:Desglose',
        nest: () {
          for (final t in r.breakdown) {
            b.element('sum1:DetalleDesglose', nest: () => _breakdownEntry(t, r.buyerCountry, el));
          }
        },
      );
      el('CuotaTotal', r.taxTotal);
      el('ImporteTotal', r.grandTotal);
      b.element(
        'sum1:Encadenamiento',
        nest: () {
          if (r.isFirst) {
            el('PrimerRegistro', 'S');
          } else {
            b.element(
              'sum1:RegistroAnterior',
              nest: () {
                id(r.issuerNif, r.previousNumber, r.previousIssueDate);
                el('Huella', r.previousHuella);
              },
            );
          }
        },
      );
      b.element(
        'sum1:SistemaInformatico',
        nest: () {
          el('NombreRazon', system.producerName);
          el('NIF', system.producerNif);
          el('NombreSistemaInformatico', 'DesKilo');
          el('IdSistemaInformatico', 'DK');
          el('Version', system.version);
          el('NumeroInstalacion', system.installationNumber);
          el('TipoUsoPosibleSoloVerifactu', 'S');
          el('TipoUsoPosibleMultiOT', 'N');
          el('IndicadorMultiplesOT', 'N');
        },
      );
      el('FechaHoraHusoGenRegistro', r.generatedAt);
      el('TipoHuella', '01');
      el('Huella', r.huella);
    },
  );
  return b.buildDocument().toXmlString(pretty: true, indent: '  ');
}
