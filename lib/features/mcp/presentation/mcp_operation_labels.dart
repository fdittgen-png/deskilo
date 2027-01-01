// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../l10n/app_localizations.dart';
import '../application/mcp_policy_editor.dart' show McpOperationGroups;

export 'mcp_operation_text.g.dart';

/// The name of a group of operations. The page where an owner ticks them and
/// the guides that send the owner there say the same words.
String mcpOperationGroupLabel(AppLocalizations l10n, String group) =>
    switch (group) {
      McpOperationGroups.own => l10n.mcpGroupOwn,
      McpOperationGroups.financial => l10n.mcpGroupFinancial,
      McpOperationGroups.membership => l10n.mcpGroupMembership,
      McpOperationGroups.validations => l10n.mcpGroupValidations,
      McpOperationGroups.setup => l10n.mcpGroupSetup,
      McpOperationGroups.sessions => l10n.mcpGroupSessions,
      _ => l10n.mcpGroupOther,
    };

/// #1809 — what each optional field discloses, in the person's language.
String mcpOptionalFieldLabel(AppLocalizations l10n, String field) =>
    switch (_OptionalField.values.asNameMap()[field]) {
      _OptionalField.name => l10n.mcpFieldName,
      null => field,
    };

/// #1809 — a fictional value for a field in the disclosure preview.
String mcpOptionalFieldSample(AppLocalizations l10n, String field) =>
    switch (_OptionalField.values.asNameMap()[field]) {
      _OptionalField.name => l10n.mcpFieldNameSample,
      null => '…',
    };

/// #4418 -- the optional fields this build words (mcpOptionalFields).
enum _OptionalField { name }
