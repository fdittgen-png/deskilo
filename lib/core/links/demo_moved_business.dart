// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The business of the Demo that moved to another server: what its owner, its members and the operator read of it is the same everywhere.

/// The made-up new server.
const demoNewServerAddress = 'https://new-server.example.com';

/// How long ago the business moved, and how long after a no its owner is asked again.
const demoMovedAgo = Duration(days: 30);

/// When the owner is asked, for the operator who looks today.
const demoAskedIn = Duration(days: 10);

/// How long after a yes the records go.
const demoGoesAfter = Duration(days: 7);
