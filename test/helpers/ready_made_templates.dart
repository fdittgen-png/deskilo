// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The ready-made configurations as the server hands them out, read from the files the product ships.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/features/workspace/domain/workspace_template.dart';

/// The configuration of supabase/templates/ready_[kind].json as a stored row.
WorkspaceTemplate readyMade(String kind) => WorkspaceTemplate.fromRow(builtinTemplate('ready_$kind'));

/// The stored row of supabase/templates/[key].json.
Map<String, dynamic> builtinTemplate(String key) => {
  ...jsonDecode(File('supabase/templates/$key.json').readAsStringSync()) as Map<String, dynamic>,
  'id': 'tpl-$key',
};
