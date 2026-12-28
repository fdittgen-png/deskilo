// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The path a configuration names a value by ("tables.services[Yoga].price_cents"), read once: the part it belongs to,
// the rows it stands in and the field. The pages put words to these three.
import 'configuration_field.dart';
import 'deployment.dart';

/// The part each field of the business itself belongs to; one that is not named here belongs to its identity.
const _partOfBusinessField = <String, DeploymentEntity>{
  'billing_rules': DeploymentEntity.tariffs,
  'subscription_levels': DeploymentEntity.tariffs,
  'booking_rules': DeploymentEntity.bookingRules,
  'desk_opacity': DeploymentEntity.bookingRules,
  'branding': DeploymentEntity.branding,
  'business_kind': DeploymentEntity.businessKinds,
  'business_more_kinds': DeploymentEntity.businessKinds,
  'dunning_rules': DeploymentEntity.reminders,
  'feature_flags': DeploymentEntity.features,
  'invitation_template': DeploymentEntity.invitations,
  'invitation_templates': DeploymentEntity.invitations,
  'invoice_pdf_template': DeploymentEntity.documentDesign,
  'payment_instructions': DeploymentEntity.paymentInstructions,
  'role_permissions': DeploymentEntity.roles,
  'subscription_vat_rate': DeploymentEntity.vat,
};

/// A key the server made for a row, which no person knows it by.
final _madeKey = RegExp(r'^[0-9a-f]{12,}$|^[0-9a-f]{8}-[0-9a-f]{4}-');

/// One value of a configuration by where it stands.
class ConfigurationPath {
  const ConfigurationPath._({required this.wire, required this.part, required this.rows, required this.field, required this.wording});

  /// Reads [wire]; a path this app does not know keeps an unknown part, so nothing of a newer server is hidden.
  factory ConfigurationPath.of(String wire) {
    final (names, rows) = (<String>[], <String>[]);
    // a dot inside brackets belongs to the name of a row
    for (final m in RegExp(r'([^.\[\]]+)|\[([^\]]*)\]').allMatches(wire)) {
      final row = m.group(2);
      if (row == null) {
        names.add(m.group(1)!);
      } else if (row.isNotEmpty && !_madeKey.hasMatch(row)) {
        rows.add(row);
      }
    }
    final root = names.firstOrNull ?? '';
    final second = names.length > 1 ? names[1] : '';
    final wording = root == 'workspace' && second == 'lexicon';
    return ConfigurationPath._(
      wire: wire,
      part: switch (root) {
        'tables' => partOfConfigurationTable(second) ?? DeploymentEntity.unknown,
        'workspace' => _partOfBusinessField[second] ?? DeploymentEntity.identity,
        'template' => DeploymentEntity.identity,
        _ => partOfConfigurationTable(root) ?? DeploymentEntity.unknown,
      },
      rows: rows,
      field: names.lastOrNull ?? '',
      wording: wording,
    );
  }

  /// The path as the server wrote it.
  final String wire;

  /// The part it belongs to; unknown for one of a newer server.
  final DeploymentEntity part;

  /// The names of the rows it stands in, the outer one first: a floor, its room, its desk.
  final List<String> rows;

  /// The technical name of the field.
  final String field;

  /// Whether it is one of the business's own words, which are a page of their own in the settings.
  final bool wording;
}
