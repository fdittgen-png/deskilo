// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:supabase_flutter/supabase_flutter.dart';

typedef ClassRow = Map<String, dynamic>;

abstract interface class ClassDirectory {
  Future<ClassRow> read(int offset, {String? booking});
  Future<void> publish(String workspace, String kind, String? id, String value);
  Future<void> reserve(String workspace, String id, String? cancel);
}

class HostedClassDirectory implements ClassDirectory {
  HostedClassDirectory(this.client, this.workspace);

  final SupabaseClient client;
  final String? workspace;

  @override
  Future<ClassRow> read(int offset, {String? booking}) async => await client.rpc<ClassRow>(
    'class_feed_v1',
    params: {'p_workspace': workspace, 'p_offset': offset, 'p_booking': booking},
  );

  @override
  Future<void> publish(String workspace, String kind, String? id, String value) async {
    await client.rpc<void>('class_publish_v1', params: {
      'p_workspace': workspace, 'p_kind': kind, 'p_id': id, 'p_value': value,
    });
  }

  @override
  Future<void> reserve(String workspace, String id, String? cancel) async {
    await client.rpc<String>('class_reserve_v1', params: {
      'p_workspace': workspace, 'p_id': id, 'p_cancel': cancel,
    });
  }
}
