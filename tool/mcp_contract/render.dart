// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1609 — one operation contract, four renderings. `contracts/mcp/
// operations.json` is the only hand-written source; everything this
// returns is generated, committed, and compared by a drift test. The
// catalogue grants nothing: SQL stays the authority, and an operation
// appears as an MCP tool only once its handler exists (`handler: true`).
import 'dart:convert';

import 'package:deskilo/core/backend/backend_config.dart';

import '../contract_common/primitives.dart';

export '../contract_common/primitives.dart' show fieldSchema;

const generatedPaths = (
  tools: 'contracts/mcp/generated/tools.json',
  typescript: 'supabase/functions/_shared/mcp_contract.ts',
  dart: 'lib/core/mcp/mcp_operations.dart',
  openapi: 'contracts/mcp/generated/openapi.json',
  // #1629 — the same document, served beside the self-hosted Swagger UI.
  webOpenapi: 'web/api/openapi.json',
  // #2394 — each operation's label in the person's language, and the
  // function that reads it.
  labels: 'lib/features/mcp/presentation/mcp_operation_text.g.dart',
  // #2394 — the operation enum and the envelope model, beside the specs.
  dartTypes: 'lib/core/mcp/mcp_contract.g.dart',
  // #2504 — the same tools, as constants the web app registers with WebMCP.
  webmcp: 'lib/core/webmcp/webmcp_tools.g.dart',
);

/// #2394 — the languages every operation label is written in.
const mcpLabelLocales = ['en', 'fr', 'de', 'es', 'it'];

/// #2394 — the ARB fragment carrying the operation labels for [locale].
String mcpLabelFragmentPath(String locale) =>
    'lib/l10n/_fragments/mcp_operations_$locale.arb';

/// #4746 -- the file holding the specs of operation group [group].
String mcpOperationsGroupFile(String group) => 'mcp_operations_$group.dart';

/// #4746 -- `get_my_statement` -> `mcpOpGetMyStatement`, the constant holding its spec.
String mcpOperationConstName(String id) => 'mcpOp${camelCase(id)[0].toUpperCase()}${camelCase(id).substring(1)}';

/// `get_my_statement` -> `getMyStatement`, the generated enum value.
String mcpEnumName(String id) => camelCase(id);

/// #1610/#1612 — the catalogue as the database reads it: the statement a
/// migration carries verbatim (see mcp_contract_test), so the dispatcher
/// and the policy validator ask the same source as every other rendering.
/// #1644 — what an operation may put in `data` by default: its declared
/// outputs that are classified `operational`, plus the envelope's own
/// always-allowed fields. Sorted, so every rendering agrees.
List<String> mcpAllowedOutput(Map<String, dynamic> contract, Map<String, dynamic> op) {
  final classes = Map<String, dynamic>.from(contract['output_fields'] as Map? ?? const {});
  bool operational(Object? f) => (classes['$f'] as Map?)?['class'] == 'operational';
  return {
    for (final f in op['output'] as List? ?? const []) if (operational(f)) '$f',
    for (final f in contract['always_output'] as List? ?? const []) if (operational(f)) '$f',
  }.toList()
    ..sort();
}

/// #1645 — the display fields an operation may add to `data` only when the
/// installation maximum, the workspace policy and the person's consent for
/// this client and workspace all name them (and the native path returned
/// them). A finite list: a field is optional only when the contract says
/// `"disclosure": "optional"` on a `display` class. Sorted.
List<String> mcpOptionalOutput(Map<String, dynamic> contract, Map<String, dynamic> op) {
  final classes = Map<String, dynamic>.from(contract['output_fields'] as Map? ?? const {});
  bool optional(Object? f) {
    final c = classes['$f'] as Map?;
    return c?['class'] == 'display' && c?['disclosure'] == 'optional';
  }

  return {
    for (final f in op['output'] as List? ?? const []) if (optional(f)) '$f',
  }.toList()
    ..sort();
}

/// #2391 — the process group an operation belongs to: the contract's own
/// `group` when it names one, else the permission it needs (so an
/// operation with a new permission lands in a group of its own, never in
/// `own`), else `own`.
String mcpOperationGroupOf(Map<String, dynamic> op) =>
    op['group'] as String? ??
    (op['authority'] as Map?)?['permission'] as String? ??
    'own';

/// #1629 — the security schemes the documented paths use.
const Map<String, Object?> mcpSecuritySchemes = {
  'nativeSession': {
    'type': 'http',
    'scheme': 'bearer',
    'bearerFormat': 'JWT',
    'description': 'A signed-in Deskilo session on this installation.',
  },
  'administratorAal2': {
    'type': 'http',
    'scheme': 'bearer',
    'bearerFormat': 'JWT',
    'description': 'A database administrator\'s session at AAL2 (a second '
        'factor completed); aal1 is refused.',
  },
  'mcpOAuth': {
    'type': 'oauth2',
    'description': 'A resource-bound token from the installation\'s own '
        'OAuth server (authorization code with PKCE). Its scopes name the '
        'identity; they grant no business operation.',
    'flows': {
      'authorizationCode': {
        // Absolute: a relative URL resolves against the docs page's own
        // origin, not the backend, and the flow lands nowhere.
        'authorizationUrl': '${BackendConfig.referenceUrl}/auth/v1/oauth/authorize',
        'tokenUrl': '${BackendConfig.referenceUrl}/auth/v1/oauth/token',
        'scopes': {
          'openid': 'Who is connecting',
          'email': 'The e-mail of that person',
          'profile': 'Their display name',
        },
      },
    },
  },
};

/// One tools/call answer, as the facade's McpEnvelope inside the MCP text
/// content — the envelope a parity test checks against McpEnvelope.
Map<String, Object?> mcpEnvelopeExample(
  String status, {
  Map<String, Object?>? data,
  String? eventId,
  String? errorCode,
}) => {
  'schema_version': 1,
  'request_id': '00000000-0000-4000-8000-000000000001',
  'operation': 'request_subscription_change',
  'workspace_id': '00000000-0000-4000-8000-0000000000a1',
  'status': status,
  'data': ?data,
  'event_id': ?eventId,
  if (errorCode != null) 'error': {'code': errorCode},
};

Map<String, Object?> _envelopeExample(Map<String, Object?> envelope) => {
  'summary': envelope['status'],
  'value': {
    'jsonrpc': '2.0',
    'id': 1,
    'result': {
      'content': [
        {'type': 'text', 'text': jsonEncode(envelope)},
      ],
    },
  },
};

/// #1629 — the answers the documentation shows: registered but not yet
/// approved, awaiting the app's confirmation, pending business validation,
/// and completed. Each is a real McpEnvelope.
final List<Map<String, Object?>> mcpDocumentedEnvelopes = [
  mcpEnvelopeExample('denied', errorCode: 'not_eligible'),
  mcpEnvelopeExample(
    'requires_confirmation',
    data: {
      'confirmation_id': '00000000-0000-4000-8000-0000000000c1',
      'expires_at': '2026-09-28T12:05:00Z',
    },
  ),
  mcpEnvelopeExample(
    'pending_validation',
    eventId: '00000000-0000-4000-8000-0000000000e1',
    data: {'member_id': '00000000-0000-4000-8000-0000000000d1'},
  ),
  mcpEnvelopeExample(
    'completed',
    data: {
      'member_id': '00000000-0000-4000-8000-0000000000d1',
      'subscription_pct': 50,
    },
  ),
];

String _sqlType(String t) => switch (t) {
  'uuid' => 'string',
  'text' => 'string',
  'boolean' => 'boolean',
  'integer' => 'integer',
  'jsonb' => 'object',
  'text[]' => 'array',
  _ => throw ArgumentError('unknown RPC parameter type $t'),
};

/// #1629 — the ACTUAL routes: one MCP endpoint and its metadata, then the
/// Supabase RPCs named in the contract's `native_rpcs`. Nothing else.
Map<String, Object?> mcpOpenApiPaths(Map<String, dynamic> contract) {
  final ops = [
    for (final o in contract['operations'] as List) Map<String, dynamic>.from(o as Map),
  ];
  final prefix = contract['tool_prefix'] as String? ?? '';
  final tools = [
    for (final op in ops)
      if (op['dispatch'] == true) '$prefix${op['id']}',
  ];
  final paths = <String, Object?>{
    '/functions/v1/deskilo-mcp': {
      'post': {
        'operationId': 'mcpJsonRpc',
        'summary': 'MCP over streamable HTTP: initialize, tools/list, tools/call',
        'security': [
          {'mcpOAuth': <String>[]},
        ],
        'requestBody': {
          'required': true,
          'content': {
            'application/json': {
              'schema': {
                'type': 'object',
                'required': ['jsonrpc', 'method'],
                'properties': {
                  'jsonrpc': {'const': '2.0'},
                  'id': {
                    'type': ['integer', 'string'],
                  },
                  'method': {
                    'enum': ['initialize', 'notifications/initialized', 'tools/list', 'tools/call'],
                  },
                  'params': {
                    'type': 'object',
                    'properties': {
                      'name': {'enum': tools},
                      'arguments': {'type': 'object'},
                    },
                  },
                },
              },
              'examples': {
                'toolsCall': {
                  'value': {
                    'jsonrpc': '2.0',
                    'id': 1,
                    'method': 'tools/call',
                    'params': {
                      'name': '${prefix}request_subscription_change',
                      'arguments': {
                        'workspace_id': '00000000-0000-4000-8000-0000000000a1',
                        'request_id': '00000000-0000-4000-8000-000000000001',
                      },
                    },
                  },
                },
              },
            },
          },
        },
        'responses': {
          '200': {
            'description': 'A JSON-RPC result; a tool answer is one McpEnvelope as text',
            'content': {
              'application/json': {
                'examples': {
                  for (final e in mcpDocumentedEnvelopes)
                    '${e['status']}': _envelopeExample(e),
                },
              },
            },
          },
          '401': {
            'description': 'No or invalid token; WWW-Authenticate names the '
                'protected-resource metadata',
          },
        },
      },
    },
    '/functions/v1/deskilo-mcp/.well-known/oauth-protected-resource': {
      'get': {
        'operationId': 'mcpResourceMetadata',
        'summary': 'OAuth protected-resource metadata (RFC 9728)',
        'security': <Object>[],
        'responses': {
          '200': {'description': 'The resource and its authorization server'},
        },
      },
    },
  };
  for (final raw in contract['native_rpcs'] as List? ?? const []) {
    final r = Map<String, dynamic>.from(raw as Map);
    final params = Map<String, dynamic>.from(r['params'] as Map);
    paths['/rest/v1/rpc/${r['rpc']}'] = {
      'post': {
        'operationId': r['rpc'],
        'summary': r['purpose'],
        'security': [
          {r['security']: <String>[]},
        ],
        'requestBody': {
          'required': params.isNotEmpty,
          'content': {
            'application/json': {
              'schema': {
                'type': 'object',
                'properties': {
                  for (final e in params.entries)
                    e.key: {
                      'type': _sqlType(e.value as String),
                      if (e.value == 'uuid') 'format': 'uuid',
                      'x-sql-type': e.value,
                    },
                },
              },
            },
          },
        },
        'responses': {
          '200': {'description': 'The RPC\'s jsonb answer'},
          '400': {'description': 'A refusal (PostgREST error body)'},
        },
      },
    };
  }
  return paths;
}

/// #1633 — the catalogue as the database answers it: the SQL rendering
/// below and the readiness check comparing a target both use this.
Map<String, Object?> mcpCatalogueJson(Map<String, dynamic> contract) {
  final ops = [
    for (final o in contract['operations'] as List) Map<String, dynamic>.from(o as Map),
  ];
  return {
    'version': contract['version'],
    'operations': {
      for (final op in ops)
        op['id']: {
          'rpc': op['rpc'],
          'dispatch': op['dispatch'] == true,
          'authority': (op['authority'] as Map)['kind'],
          'permission': (op['authority'] as Map)['permission'],
          'features': op['features'],
          'scope': op['scope'],
          'mutation': op['mutation'],
          'confirmation': op['confirmation'],
          'output': mcpAllowedOutput(contract, op),
          'optional': mcpOptionalOutput(contract, op),
        },
    },
  };
}

String renderMcpCatalogueSql(Map<String, dynamic> contract) {
  final catalogue = mcpCatalogueJson(contract);
  return '''create or replace function public.mcp_operation_catalogue()
returns jsonb
language sql
immutable
set search_path = public
as \$catalogue\$
  select \$json\$${jsonEncode(catalogue)}\$json\$::jsonb
\$catalogue\$;''';
}

const _header = 'GENERATED by `dart run tool/build_mcp_contract.dart` from '
    'contracts/mcp/operations.json (#1609). Do not edit.';

Map<String, Object?> inputSchema(Map<String, dynamic> op) {
  final input = Map<String, dynamic>.from(op['input'] as Map);
  return {
    'type': 'object',
    'additionalProperties': false,
    'properties': {
      for (final e in input.entries)
        e.key: {
          ...fieldSchema(Map<String, dynamic>.from(e.value as Map)),
          if ((e.value as Map)['description'] != null) 'description': (e.value as Map)['description'],
          if ((e.value as Map)['examples'] != null) 'examples': (e.value as Map)['examples'],
        },
    },
    'required': [
      for (final e in input.entries)
        if ((e.value as Map)['required'] == true) e.key,
    ],
  };
}

Map<String, Object?> envelopeSchema(Map<String, dynamic> contract) => {
      'type': 'object',
      'additionalProperties': false,
      'required': ['schema_version', 'request_id', 'operation', 'status'],
      'properties': {
        'schema_version': {'const': contract['version']},
        'request_id': {'type': 'string', 'format': 'uuid'},
        'operation': {
          'enum': [for (final o in contract['operations'] as List) (o as Map)['id']],
        },
        'workspace_id': {'type': 'string', 'format': 'uuid'},
        'status': {'enum': contract['statuses']},
        'data': {'type': 'object'},
        'event_id': {'type': 'string', 'format': 'uuid'},
        'error': {
          'type': 'object',
          'properties': {
            'code': {'type': 'string'},
            'fields': {'type': 'object', 'additionalProperties': {'type': 'string'}},
          },
        },
      },
    };

/// The MCP tool annotations (spec 2025-11-25) an operation is published
/// with: reads are read-only; a mutation states whether it may destroy or
/// overwrite (a reviewed `destructive` in the contract, never derived), and
/// every operation acts on DesKilo alone, never the open world.
Map<String, Object?> mcpToolAnnotations(Map<String, dynamic> op) {
  final read = op['mutation'] == 'read';
  return {
    'title': op['title'],
    'readOnlyHint': read,
    if (!read) 'destructiveHint': op['destructive'] == true,
    if (!read) 'idempotentHint': op['idempotency'] == 'request_id',
    'openWorldHint': false,
  };
}

/// What `structuredContent` carries for an operation: the facade's
/// envelope, except workspace discovery, which the endpoint answers itself.
Map<String, Object?> mcpToolOutputSchema(Map<String, dynamic> contract, Map<String, dynamic> op) {
  if (op['dispatch'] != true) {
    return {
      'type': 'object',
      'required': ['workspaces', 'has_more'],
      'properties': {
        'workspaces': {
          'type': 'array',
          'items': {
            'type': 'object',
            'required': ['workspace_id'],
            'properties': {
              'workspace_id': {'type': 'string', 'format': 'uuid'},
              'name': {'type': 'string'},
              'operations': {'type': 'array', 'items': {'type': 'string'}},
            },
          },
        },
        'has_more': {'type': 'boolean'},
      },
    };
  }
  return {
    'type': 'object',
    'required': ['status'],
    'properties': {
      'schema_version': {'const': contract['version']},
      'request_id': {'type': 'string', 'format': 'uuid'},
      'operation': {'const': op['id']},
      'workspace_id': {'type': 'string', 'format': 'uuid'},
      'status': {'enum': contract['statuses']},
      'data': {'type': 'object'},
      'event_id': {'type': 'string', 'format': 'uuid'},
      'error': {
        'type': 'object',
        'properties': {
          'code': {'type': 'string'},
          'fields': {'type': 'object', 'additionalProperties': {'type': 'string'}},
        },
      },
    },
  };
}

/// One tools/list entry, exactly as the endpoint publishes it.
Map<String, Object?> mcpTool(Map<String, dynamic> contract, Map<String, dynamic> op) => {
  'name': '${contract['tool_prefix']}${op['id']}',
  'title': op['title'],
  'description': op['description'],
  'inputSchema': inputSchema(op),
  'outputSchema': mcpToolOutputSchema(contract, op),
  'annotations': mcpToolAnnotations(op),
};

/// A Dart string literal for [value]: JSON escaping, plus `$` for Dart.
String _dartLiteral(String value) => jsonEncode(value).replaceAll(r'$', r'\$');

/// #2504 — the handled operations as `WebMcpToolSpec` constants.
String renderWebMcpTools(Map<String, dynamic> contract) {
  final out = StringBuffer()
    ..writeln('// SPDX-License-Identifier: AGPL-3.0-or-later')
    ..writeln('//')
    ..writeln('// $_header')
    ..writeln('// ignore_for_file: lines_longer_than_80_chars')
    ..writeln()
    ..writeln("import 'webmcp_tool_spec.dart';")
    ..writeln()
    ..writeln('/// Every operation with a handler, as a WebMCP tool.')
    ..writeln('const List<WebMcpToolSpec> webMcpTools = [');
  for (final o in contract['operations'] as List) {
    final op = Map<String, dynamic>.from(o as Map);
    if (op['handler'] != true) continue;
    final tool = mcpTool(contract, op);
    final features = [for (final f in op['features'] as List) _dartLiteral('$f')];
    out
      ..writeln('  WebMcpToolSpec(')
      ..writeln('    id: ${_dartLiteral(op['id'] as String)},')
      ..writeln('    name: ${_dartLiteral(tool['name'] as String)},')
      ..writeln('    title: ${_dartLiteral(op['title'] as String)},')
      ..writeln('    description: ${_dartLiteral(op['description'] as String)},')
      ..writeln('    inputSchema: ${_dartLiteral(jsonEncode(tool['inputSchema']))},')
      ..writeln('    mutation: ${_dartLiteral(op['mutation'] as String)},')
      ..writeln('    confirmation: ${_dartLiteral(op['confirmation'] as String)},')
      ..writeln('    scope: ${_dartLiteral(op['scope'] as String)},')
      ..writeln('    features: [${features.join(', ')}],')
      ..writeln('    readOnly: ${op['mutation'] == 'read'},')
      ..writeln('    destructive: ${op['destructive'] == true},')
      ..writeln('  ),');
  }
  out.writeln('];');
  return out.toString();
}

/// Every generated file, by path.
Map<String, String> renderMcpContract(Map<String, dynamic> contract) {
  final ops = [
    for (final o in contract['operations'] as List) Map<String, dynamic>.from(o as Map),
  ];
  final prefix = contract['tool_prefix'] as String;

  final tools = {
    'x-generated': _header,
    'version': contract['version'],
    'tools': [
      for (final op in ops)
        if (op['handler'] == true) mcpTool(contract, op),
    ],
  };

  final ts = StringBuffer()
    ..writeln('// SPDX-License-Identifier: AGPL-3.0-or-later')
    ..writeln('// $_header')
    ..writeln()
    ..writeln('export const MCP_CONTRACT_VERSION = ${contract['version']};')
    ..writeln('export const MCP_TOOL_PREFIX = "$prefix";')
    ..writeln('export type McpStatus =')
    ..writeln('${[for (final s in contract['statuses'] as List) '  | "$s"'].join('\n')};')
    ..writeln('export type McpOperationId =')
    ..writeln('${[for (final op in ops) '  | "${op['id']}"'].join('\n')};')
    ..writeln()
    ..writeln('export interface McpEnvelope<T = Record<string, unknown>> {')
    ..writeln('  schema_version: ${contract['version']};')
    ..writeln('  request_id: string;')
    ..writeln('  operation: McpOperationId;')
    ..writeln('  workspace_id?: string;')
    ..writeln('  status: McpStatus;')
    ..writeln('  data?: T;')
    ..writeln('  event_id?: string;')
    ..writeln('  error?: { code: string; fields?: Record<string, string> };')
    ..writeln('}')
    ..writeln()
    ..writeln('export interface McpOperation {')
    ..writeln('  id: McpOperationId;')
    ..writeln('  rpc: string | null;')
    ..writeln('  handler: boolean;')
    ..writeln('  dispatch: boolean;')
    ..writeln('  authority: { kind: "self" | "member" | "permission"; permission?: string };')
    ..writeln('  features: string[];')
    ..writeln('  scope: "discovery" | "own" | "workspace";')
    ..writeln('  mutation: "read" | "write" | "request" | "decision";')
    ..writeln('  idempotency: "none" | "request_id";')
    ..writeln('  confirmation: "none" | "native";')
    ..writeln('  params: Record<string, string>;')
    ..writeln('  fixed: Record<string, unknown>;')
    ..writeln('  output: string[];')
    ..writeln('}')
    ..writeln()
    ..writeln('export const MCP_OPERATIONS: Record<McpOperationId, McpOperation> = {');
  for (final op in ops) {
    final input = Map<String, dynamic>.from(op['input'] as Map);
    final params = {
      for (final e in input.entries)
        if ((e.value as Map)['param'] != null) e.key: (e.value as Map)['param'],
    };
    ts.writeln('  ${op['id']}: ${jsonEncode({
      'id': op['id'],
      'rpc': op['rpc'],
      'handler': op['handler'] == true,
      'dispatch': op['dispatch'] == true,
      'authority': op['authority'],
      'features': op['features'],
      'scope': op['scope'],
      'mutation': op['mutation'],
      'idempotency': op['idempotency'],
      'confirmation': op['confirmation'],
      'params': params,
      'fixed': op['fixed'] ?? const <String, Object?>{},
      'output': op['output'],
    })},');
  }
  ts
    ..writeln('};')
    ..writeln()
    ..writeln('export const MCP_INPUT_SCHEMAS: Record<McpOperationId, unknown> = {');
  for (final op in ops) {
    ts.writeln('  ${op['id']}: ${jsonEncode(inputSchema(op))},');
  }
  ts
    ..writeln('};')
    ..writeln()
    ..writeln('/** #1644 — what each operation may return in `data` by default. */')
    ..writeln('export const MCP_OUTPUT_ALLOWED: Record<McpOperationId, readonly string[]> = {');
  for (final op in ops) {
    ts.writeln('  ${op['id']}: ${jsonEncode(mcpAllowedOutput(contract, op))},');
  }
  ts
    ..writeln('};')
    ..writeln()
    ..writeln('/** #1645 — display fields the database may add after its four-layer consent check. */')
    ..writeln('export const MCP_OUTPUT_OPTIONAL: Record<McpOperationId, readonly string[]> = {');
  for (final op in ops) {
    ts.writeln('  ${op['id']}: ${jsonEncode(mcpOptionalOutput(contract, op))},');
  }
  ts
    ..writeln('};')
    ..writeln()
    ..writeln('export const MCP_FORBIDDEN_INPUTS: readonly string[] = ${jsonEncode(contract['forbidden_inputs'])};')
    ..writeln()
    ..writeln('/** What tools/list publishes per operation: title, description, schemas, annotations. */')
    ..writeln('export const MCP_TOOLS: Record<McpOperationId, Record<string, unknown>> = {');
  for (final op in ops) {
    ts.writeln('  ${op['id']}: ${jsonEncode(mcpTool(contract, op))},');
  }
  ts.writeln('};');

  // #4746 -- the catalogue in its groups: each operation's spec is a constant in its group's file
  // (mcp_operations_<group>.dart), and mcpOperations names them in the contract's order, so the
  // map reads as before while no file grows past its length with the catalogue.
  final dart = StringBuffer()
    ..writeln('// SPDX-License-Identifier: AGPL-3.0-or-later')
    ..writeln('//')
    ..writeln('// $_header')
    ..writeln('// ignore_for_file: lines_longer_than_80_chars')
    ..writeln();
  final groups = <String, StringBuffer>{};
  for (final op in ops) {
    groups.putIfAbsent(mcpOperationGroupOf(op), StringBuffer.new);
  }
  final groupNames = groups.keys.toList()..sort();
  for (final g in groupNames) {
    dart.writeln("import '${mcpOperationsGroupFile(g)}';");
  }
  dart
    ..writeln("import 'mcp_spec.dart';")
    ..writeln()
    ..writeln("export 'mcp_contract.g.dart';")
    ..writeln()
    ..writeln('/// The contract version these specs were generated from.')
    ..writeln('const int mcpContractVersion = ${contract['version']};')
    ..writeln()
    ..writeln('/// Every catalogued operation, handler or not, in the contract\'s order.')
    ..writeln('const Map<String, McpOperationSpec> mcpOperations = {');
  for (final op in ops) {
    dart.writeln("  '${op['id']}': ${mcpOperationConstName(op['id'] as String)},");
    final input = Map<String, dynamic>.from(op['input'] as Map);
    final authority = Map<String, dynamic>.from(op['authority'] as Map);
    // The scalar properties three to a line: one block per
    // operation still, a third of the length.
    final g = groups[mcpOperationGroupOf(op)]!
      ..writeln()
      ..writeln('const McpOperationSpec ${mcpOperationConstName(op['id'] as String)} = McpOperationSpec(')
      ..writeln("  id: '${op['id']}', rpc: ${op['rpc'] == null ? 'null' : "'${op['rpc']}'"}, "
          'handler: ${op['handler'] == true}, dispatch: ${op['dispatch'] == true},')
      ..writeln('  authority: McpAuthority.${authority['kind']}, '
          'permission: ${authority['permission'] == null ? 'null' : "'${authority['permission']}'"}, '
          'features: [${[for (final f in op['features'] as List) "'$f'"].join(', ')}],')
      ..writeln('  scope: McpScope.${op['scope']}, mutation: McpMutation.${op['mutation']}, '
          "idempotent: ${op['idempotency'] == 'request_id'}, nativeConfirmation: ${op['confirmation'] == 'native'},")
      ..writeln('  fields: {');
    for (final e in input.entries) {
      final f = Map<String, dynamic>.from(e.value as Map);
      final type = f['type'] == 'enum' ? 'enum_' : camelCase(f['type'] as String);
      g.writeln("    '${e.key}': McpField(McpFieldType.$type"
          "${f['required'] == true ? ', required: true' : ''}"
          "${f['min'] != null ? ', min: ${f['min']}' : ''}"
          "${f['max'] != null ? ', max: ${f['max']}' : ''}"
          "${f['maxLength'] != null ? ', maxLength: ${f['maxLength']}' : ''}"
          "${f['values'] != null ? ', values: [${[for (final v in f['values'] as List) "'$v'"].join(', ')}]' : ''}"
          "${f['param'] != null ? ", param: '${f['param']}'" : ''}),");
    }
    g
      ..writeln('  },')
      ..writeln('  output: [${[for (final o in op['output'] as List) "'$o'"].join(', ')}], '
          "group: '${mcpOperationGroupOf(op)}',")
      ..writeln(');');
  }
  dart.writeln('};');
  final groupFiles = {
    for (final g in groupNames)
      'lib/core/mcp/${mcpOperationsGroupFile(g)}': (StringBuffer()
            ..writeln('// SPDX-License-Identifier: AGPL-3.0-or-later')
            ..writeln('//')
            ..writeln('// $_header')
            ..writeln('//')
            ..writeln("// The operations of the '$g' group; mcp_operations.dart names them in the contract's order.")
            ..writeln()
            ..writeln("import 'mcp_spec.dart';")
            ..write(groups[g]))
          .toString(),
  };

  // The three shared constants live with the contract types: the catalogue
  // grows by an entry per operation and this file must stay under its budget.
  final shared = StringBuffer()
    ..writeln('/// #1801 — every status an MCP envelope may carry.')
    ..writeln('const List<String> mcpStatuses = [')
    ..writeln([for (final s in contract['statuses'] as List) "  '$s',"].join('\n'))
    ..writeln('];')
    ..writeln()
    ..writeln('/// Names no input may carry: identity, role, SQL, targets, approval state.')
    ..writeln('const Set<String> mcpForbiddenInputs = {')
    ..writeln([for (final f in contract['forbidden_inputs'] as List) "  '$f',"].join('\n'))
    ..writeln('};')
    ..writeln()
    ..writeln('/// #1809 — every field an answer discloses only when the installation')
    ..writeln('/// maximum, the workspace policy and the person\'s consent all name it')
    ..writeln('/// (#1645). The app offers exactly these, never a hand-written list.')
    ..writeln('const List<String> mcpOptionalFields = [')
    ..writeln([
      for (final f in {for (final op in ops) ...mcpOptionalOutput(contract, op)}.toList()..sort()) "  '$f',",
    ].join('\n'))
    ..writeln('];')
    ..writeln();

  final types = StringBuffer()
    ..writeln('// SPDX-License-Identifier: AGPL-3.0-or-later')
    ..writeln('//')
    ..writeln('// $_header')
    ..writeln()
    ..writeln("import 'mcp_operations.dart';")
    ..writeln("import 'mcp_spec.dart';")
    ..writeln()
    ..writeln('/// #2394 — every catalogued operation by name; `id` is its wire name.')
    ..writeln('enum McpOperationId {');
  for (final op in ops) {
    types.writeln("  ${mcpEnumName(op['id'] as String)}('${op['id']}'),");
  }
  types
    ..writeln('  ;')
    ..writeln()
    ..writeln('  const McpOperationId(this.id);')
    ..writeln()
    ..writeln('  /// The operation\'s wire name, as the facade and the policy store it.')
    ..writeln('  final String id;')
    ..writeln()
    ..writeln('  /// Its catalogue entry.')
    ..writeln('  McpOperationSpec get spec => mcpOperations[id]!;')
    ..writeln()
    ..writeln('  /// The operation named [id], or null for a name the contract lacks.')
    ..writeln('  static McpOperationId? of(String id) => _byId[id];')
    ..writeln()
    ..writeln('  static final Map<String, McpOperationId> _byId = {')
    ..writeln('    for (final o in McpOperationId.values) o.id: o,')
    ..writeln('  };')
    ..writeln('}')
    ..writeln()
    ..writeln('/// #2394 — one answer of the facade, read the way the contract defines')
    ..writeln('/// it: schema version ${contract['version']}, a known status and operation, and pending')
    ..writeln('/// never mistaken for done. Anything else is refused, never guessed at.')
    ..writeln('class McpEnvelope {')
    ..writeln('  const McpEnvelope._({')
    ..writeln('    required this.status,')
    ..writeln('    required this.operation,')
    ..writeln('    required this.requestId,')
    ..writeln('    this.workspaceId,')
    ..writeln('    this.eventId,')
    ..writeln('    this.data = const {},')
    ..writeln('    this.errorCode,')
    ..writeln('    this.errorFields = const {},')
    ..writeln('  });')
    ..writeln()
    ..writeln('  final String status;')
    ..writeln('  final McpOperationId operation;')
    ..writeln('  final String requestId;')
    ..writeln('  final String? workspaceId;')
    ..writeln('  final String? eventId;')
    ..writeln('  final Map<String, Object?> data;')
    ..writeln('  final String? errorCode;')
    ..writeln('  final Map<String, String> errorFields;')
    ..writeln()
    ..writeln('  /// The effect happened.')
    ..writeln("  bool get completed => status == 'completed';")
    ..writeln()
    ..writeln('  /// Recorded, but the people the workspace named still have to decide:')
    ..writeln('  /// NOT an effect.')
    ..writeln("  bool get pendingValidation => status == 'pending_validation';")
    ..writeln()
    ..writeln('  /// Waiting for the person to confirm in the DesKilo app.')
    ..writeln("  bool get needsConfirmation => status == 'requires_confirmation';")
    ..writeln()
    ..writeln('  /// Parses [json]; throws [FormatException] for an unknown schema')
    ..writeln('  /// version, status or operation, or a missing required field.')
    ..writeln('  static McpEnvelope parse(Map<String, Object?> json) {')
    ..writeln("    if (json['schema_version'] != mcpContractVersion) {")
    ..writeln("      throw FormatException('unsupported MCP envelope version \${json['schema_version']}');")
    ..writeln('    }')
    ..writeln("    final status = json['status'];")
    ..writeln('    if (status is! String || !mcpStatuses.contains(status)) {')
    ..writeln("      throw FormatException('unknown MCP status \$status');")
    ..writeln('    }')
    ..writeln("    final operation = McpOperationId.of('\${json['operation']}');")
    ..writeln("    final requestId = json['request_id'];")
    ..writeln('    if (operation == null || requestId is! String) {')
    ..writeln("      throw const FormatException('an MCP envelope names its operation and request');")
    ..writeln('    }')
    ..writeln("    final error = json['error'];")
    ..writeln("    final fields = error is Map ? error['fields'] : null;")
    ..writeln('    return McpEnvelope._(')
    ..writeln('      status: status,')
    ..writeln('      operation: operation,')
    ..writeln('      requestId: requestId,')
    ..writeln("      workspaceId: json['workspace_id'] as String?,")
    ..writeln("      eventId: json['event_id'] as String?,")
    ..writeln("      data: json['data'] is Map ? Map<String, Object?>.from(json['data'] as Map) : const {},")
    ..writeln("      errorCode: error is Map ? error['code'] as String? : null,")
    ..writeln('      errorFields: fields is Map ? {for (final e in fields.entries) \'\${e.key}\': \'\${e.value}\'} : const {},')
    ..writeln('    );')
    ..writeln('  }')
    ..writeln('}');

  // #2394 — the labels: one ARB fragment per language, and their reader.
  final arb = <String, String>{};
  for (final locale in mcpLabelLocales) {
    final m = <String, Object?>{};
    for (final op in ops) {
      final label = Map<String, dynamic>.from(op['label'] as Map);
      m[label['key'] as String] = label[locale];
      if (locale == 'en') {
        m['@${label['key']}'] = {'description': '#2394 generated from contracts/mcp/operations.json (${op['id']})'};
      }
    }
    arb[mcpLabelFragmentPath(locale)] = prettyJson(m);
  }
  final labels = StringBuffer()
    ..writeln('// SPDX-License-Identifier: AGPL-3.0-or-later')
    ..writeln('//')
    ..writeln('// $_header')
    ..writeln()
    ..writeln("import '../../../core/mcp/mcp_operations.dart';")
    ..writeln("import '../../../l10n/app_localizations.dart';")
    ..writeln()
    ..writeln('/// What each MCP operation does, in the person\'s language: the consent')
    ..writeln('/// screen lists them, the confirmation screen names the one asked.')
    ..writeln('String mcpOperationLabel(AppLocalizations l10n, String op) =>')
    ..writeln('    switch (McpOperationId.of(op)) {');
  for (final op in ops) {
    final label = Map<String, dynamic>.from(op['label'] as Map);
    labels
      ..writeln('      McpOperationId.${mcpEnumName(op['id'] as String)} =>')
      ..writeln('        l10n.${label['key']},');
  }
  labels
    ..writeln('      null => op,')
    ..writeln('    };');

  final openapi = {
    'x-generated': _header,
    'openapi': '3.1.0',
    'info': {
      'title': 'Deskilo MCP operation payloads',
      'version': '${contract['version']}',
      'description': 'MCP is JSON-RPC over ONE HTTP endpoint '
          '(/functions/v1/deskilo-mcp): initialize, tools/list and tools/call. '
          'There is no route per tool. The REST paths below are the actual '
          'Supabase RPCs behind it and the native management RPCs the app '
          'calls. OAuth identity scopes are not business grants: the facade '
          're-checks the live role, the workspace policy, database '
          'eligibility and, for writes, a confirmation in the Deskilo app.',
    },
    'servers': [
      {
        'url': '{supabase_url}',
        'variables': {
          // The app's own backend (BackendConfig): the page works against
          // the real project out of the box; a self-hoster's build-time
          // SUPABASE_URL lands here too when the contract is rebuilt.
          'supabase_url': {'default': BackendConfig.referenceUrl},
        },
      },
    ],
    'paths': mcpOpenApiPaths(contract),
    'components': {
      'securitySchemes': mcpSecuritySchemes,
      'schemas': {
        'McpEnvelope': envelopeSchema(contract),
        for (final op in ops)
          '${camelCase(op['id'] as String)[0].toUpperCase()}${camelCase(op['id'] as String).substring(1)}Input': {
            ...inputSchema(op),
            'x-operation': op['id'],
            'x-rpc': op['rpc'],
            'x-handler': op['handler'] == true,
          },
      },
    },
  };

  return {
    generatedPaths.tools: prettyJson(tools),
    generatedPaths.typescript: ts.toString(),
    generatedPaths.dart: dart.toString(),
    ...groupFiles,
    generatedPaths.openapi: prettyJson(openapi),
    generatedPaths.webOpenapi: prettyJson(openapi),
    generatedPaths.labels: labels.toString(),
    generatedPaths.dartTypes: '${types.toString()}\n${shared.toString().trimRight()}\n',
    generatedPaths.webmcp: renderWebMcpTools(contract),
    ...arb,
  };
}
