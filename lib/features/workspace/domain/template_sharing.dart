// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// A configuration a business used that has a newer version now.
class NewerTemplateVersion {
  const NewerTemplateVersion({required this.templateId, required this.name, required this.used, required this.version});

  /// Reads one entry of `newer_workspace_templates_v1`.
  factory NewerTemplateVersion.fromJson(JsonReader json) => NewerTemplateVersion(
    templateId: json.stringOr('template_id'),
    name: json.stringOr('name'),
    used: json.intOrNull('used_version') ?? 0,
    version: json.intOrNull('version') ?? 0,
  );

  final String templateId;

  /// Its name in the language of the business.
  final String name;

  /// The version the business used last.
  final int used;

  /// The version that is there now.
  final int version;
}

/// A business or an organisation a configuration can be shared with.
typedef TemplateShareTarget = ({String id, String name});

/// Somebody a configuration was given to: a linked business, or every house of an organisation.
class TemplateAudience {
  const TemplateAudience({required this.id, required this.organisation, required this.name, required this.holds});

  /// The id of the giving, which withdraws it.
  final String id;

  /// Whether it is an organisation; else it is a business.
  final bool organisation;
  final String name;

  /// Whether it opens the configuration now: the link stands, or the business is still in the organisation.
  final bool holds;
}

/// Whom a configuration is given to, and whom it can still be given to.
class TemplateAudiences {
  const TemplateAudiences({this.given = const [], this.businesses = const [], this.organisation});

  /// Reads the answer of `workspace_template_audiences_v1`.
  factory TemplateAudiences.fromJson(Map<Object?, Object?> json) {
    final r = JsonReader.of(json, context: 'template_audiences');
    final organisation = r.objectOrNull('organisation');
    return TemplateAudiences(
      given: [
        for (final raw in r.list('given'))
          if (raw is Map)
            if (JsonReader.of(raw, context: r.context) case final g)
              TemplateAudience(
                id: g.stringOr('id'),
                organisation: g.stringOr('kind') == 'organisation',
                name: g.stringOr('name'),
                holds: g.boolOr('holds', fallback: false),
              ),
      ],
      businesses: [for (final raw in r.list('businesses')) _target(JsonReader.of(raw, context: r.context))],
      organisation: organisation == null ? null : _target(organisation),
    );
  }

  static TemplateShareTarget _target(JsonReader row) => (id: row.stringOr('id'), name: row.stringOr('name'));

  final List<TemplateAudience> given;

  /// The linked businesses that do not have it yet.
  final List<TemplateShareTarget> businesses;

  /// The organisation of the business, where it does not have it yet; null also for a business without one.
  final TemplateShareTarget? organisation;
}

/// Whom a configuration is shared with besides the invited addresses, and what a business that used one is told later.
abstract interface class TemplateSharingRepository {
  /// The configurations [workspaceId] used that have a newer version now; empty where there is none.
  Future<List<NewerTemplateVersion>> newerVersions(String workspaceId);

  /// Whom [templateId] is given to and can be given to; for its owner only.
  Future<TemplateAudiences> audiences(String templateId);

  /// Gives [templateId] to the linked business [workspaceId].
  Future<void> shareWithBusiness(String templateId, String workspaceId);

  /// Gives [templateId] to every house of [organisationId].
  Future<void> shareWithOrganisation(String templateId, String organisationId);

  /// Takes the giving [audienceId] back.
  Future<void> withdraw(String templateId, String audienceId);
}
