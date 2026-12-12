// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one server door of the projects: `project_work_v1(w, op, data)`. The
// Demo answers the same calls from memory.

/// One JSON object the projects door takes or answers.
typedef ProjectRow = Map<String, dynamic>;

/// Runs [operation] with [data] in [workspace] and answers the server's
/// object.
typedef ProjectCommand =
    Future<ProjectRow> Function(
      String workspace,
      String operation,
      ProjectRow data,
    );
