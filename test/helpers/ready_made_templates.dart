// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The ready-made configurations as the server hands them out, read from the files the product ships.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/features/workspace/domain/workspace_template.dart';

/// The configuration of supabase/templates/ready_[kind].json as a stored row.
WorkspaceTemplate readyMade(String kind) => WorkspaceTemplate.fromRow({
  ...jsonDecode(File('supabase/templates/ready_$kind.json').readAsStringSync()) as Map<String, dynamic>,
  'id': 'tpl-ready_$kind',
});
