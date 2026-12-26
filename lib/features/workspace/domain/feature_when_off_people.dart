// SPDX-License-Identifier: AGPL-3.0-or-later
import 'feature_when_off_kind.dart';
import 'workspace_feature.dart';

/// What each switch does when it is off, for the members and their messages.
const Map<WorkspaceFeature, WhenOff> whenOffPeople = {
  WorkspaceFeature.clientRecords: Refuses(
    [
      'client_consent_record_v1', 'client_consents_of_v1', 'client_record_create_v1', 'client_record_disposal_run_v1',
      'client_record_export_v1', 'client_record_hold_place_v1', 'client_record_hold_release_v1',
      'client_record_note_write_v1',
    ],
    'the client record of a customer: notes, consents, export and disposal',
  ),
  WorkspaceFeature.employees: Refuses(
    ['employee_bank_save_v1', 'employment_end_v1', 'employment_term_save_v1'],
    'the pages of the employees with their terms and bank accounts',
  ),
  WorkspaceFeature.memberPage: ShownNoMore('the page of one member and the members found by the search'),
  WorkspaceFeature.dataAccessLog: ShownNoMore(
    'the row that shows a member who looked at their finances; the log is still written',
  ),
  WorkspaceFeature.memberDataExport: ShownNoMore(
    "the page where a member exports their data or leaves, and the business's page of these requests",
  ),
  WorkspaceFeature.richMessageRefs: ShownNoMore(
    'the links to an alert, an invoice or a payment that a message can carry',
  ),
  WorkspaceFeature.personalInfo: KeepsApplying(
    'the name, address and legal ids a member stored go on being printed; only the page that edits them goes',
  ),
  WorkspaceFeature.managedProfiles: Refuses(
    ['create_managed_member', 'billing_customer_becomes_member_v1'],
    'the page that creates members without an account and hands them over, and the way from a customer to a member',
  ),
  WorkspaceFeature.managedProfileAccess: KeepsApplying(
    'who was named to administer a managed profile stays the only one who may; only the editor of the names goes',
    functions: ['create_managed_member', 'set_managed_access'],
  ),
  WorkspaceFeature.memberOrigin: ShownNoMore('the line that says how a membership began'),
  WorkspaceFeature.eventsTab: ShownNoMore('the page of the notices with the confirmations that wait'),
  WorkspaceFeature.pushNotifications: ShownNoMore(
    'the notices on the devices of the members; they still stand in the app',
  ),
  WorkspaceFeature.membersDirectory: ShownNoMore('the community tab with who is here, and the page of a member'),
  WorkspaceFeature.whatsappIntegration: ShownNoMore(
    "the WhatsApp number of a member and the link to the community's group",
  ),
  WorkspaceFeature.coOwner: KeepsApplying(
    "an appointed co-owner keeps the owner's rights; only the tile that appoints one goes",
    functions: ['set_co_owner'],
  ),
  WorkspaceFeature.memberNotifications: Refuses(
    [
      'add_conversation_participant', 'create_group_conversation', 'direct_conversation', 'forward_message',
      'send_conversation_message', 'send_conversation_message_v2', 'send_member_note',
    ],
    'the conversations between members and the button that writes to who reserved',
  ),
  WorkspaceFeature.roleManagement: KeepsApplying(
    'the permissions stored for each role go on deciding who may do what; only the matrix that edits them goes',
    functions: ['request_matrix_change', 'request_matrix_permission'],
  ),
  WorkspaceFeature.notificationGrouping: ShownNoMore('the notices folded by type, day or member'),
  WorkspaceFeature.messageGestures: ShownNoMore('the swipe that quotes a message or takes it back'),
  WorkspaceFeature.uniqueMonograms: ShownNoMore(
    'the initials that belong to one member only; two members may show the same ones',
  ),
  WorkspaceFeature.messagesHub: ShownNoMore('the filters of the inbox, and pin, mute and archive on a conversation'),
  WorkspaceFeature.spaceInquiries: Refuses(
    ['forward_message', 'start_space_inquiry_v1'],
    'the questions of people who found the published page, for hosts and askers',
  ),
  WorkspaceFeature.messageForwarding: Refuses(
    ['forward_message'],
    'the action that forwards a message into another conversation',
  ),
  WorkspaceFeature.captureProtection: ShownNoMore(
    'the block on screenshots of a conversation and the notice of one',
    ownSentence: true,
  ),
  WorkspaceFeature.roleAssignment: ShownNoMore("the roles on a member's page and the page of what one can do here"),
  WorkspaceFeature.guestParticipation: Refuses(
    ['decide_guest_visit', 'request_guest_visit'],
    'nothing in the app yet; no visit can be asked for or admitted',
  ),
  WorkspaceFeature.messageMentions: ShownNoMore('the choice of a person by name in a group and the notice to them'),
};
