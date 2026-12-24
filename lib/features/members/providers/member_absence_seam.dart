// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The absences of somebody else, drawn on their record for whoever manages the members. The members feature names the
// place; the app fills it from the feature that keeps the absences, so this feature does not import it.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The absences of the member [memberId], called [name], in the business [workspaceId].
typedef MemberAbsenceSection = Widget Function(String workspaceId, String memberId, String name);

/// The part of the record, or null until the app gives it.
final memberAbsenceSectionProvider = Provider<MemberAbsenceSection?>((ref) => null, name: 'memberAbsenceSectionProvider');
