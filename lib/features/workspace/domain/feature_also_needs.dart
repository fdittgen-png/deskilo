// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a function needs beside the one its entry in the registry names. The registry knows one parent per function; the
// server asks for the second one itself, and the page of the function has to say so.
import 'workspace_feature.dart';

/// The second function a function needs, by the function. While it is off the function does nothing, though its own switch
/// is on.
const featureAlsoNeeds = <WorkspaceFeature, WorkspaceFeature>{
  // a customer's code stands for an article of the stock
  WorkspaceFeature.customerItemCodes: WorkspaceFeature.stockManagement,
};
