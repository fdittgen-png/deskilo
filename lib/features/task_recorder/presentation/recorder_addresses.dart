// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The addresses of the recorder's pages. They stand by themselves, so a menu
// or the router can lead to the recorder without bringing it along.
import '../../../core/navigation/routes.dart';

/// The recorder's own screen.
const String taskRecorderRoute = '/task-recorder';

/// The task wizard: guides, recordings and tools in one place.
const String taskWizardRoute = Routes.taskWizard;

/// The task wizard as a page of the business whose sidebar opened it.
const String businessTaskWizardRoute = '/business-task-wizard';

/// The local task workbench.
const String taskWorkbenchRoute = '/task-workbench';
