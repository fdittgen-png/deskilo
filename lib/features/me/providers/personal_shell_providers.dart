// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether Me is the five-destination personal shell: ONE evaluation point.
//
// The `personalShell` flag is a platform-tier WorkspaceFeature, and the
// person's layer is an installation's decision, never a selected space's: it
// is read from the registry the installation serves, exactly as the server
// choice reads its features before any space exists — never from the
// workspace the person happens to be in. Entering or leaving a space
// therefore never flips the shell (app/routes/me_routes.dart). #4735: the
// installation serves its own flags (installation_features_v1); this line
// reads them, and the built-in default stands until they are read.
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/instance_providers.dart';

part 'personal_shell_providers.g.dart';

@Riverpod(keepAlive: true)
bool personalShellEnabled(Ref ref) =>
    ref.watch(installationFeatureOnProvider(WorkspaceFeature.personalShell));
