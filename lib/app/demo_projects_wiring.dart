// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo answers the projects door from memory. The override is composed
// where the app is assembled, so the Demo's fake names no projects type.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/demo/data/demo_projects.dart';
import '../features/projects/providers/project_providers.dart';

/// The Demo's projects door, for the Demo scope's overrides.
final List<Override> demoProjectsFromApp = [
  projectCommandProvider.overrideWith(demoProjects),
];
