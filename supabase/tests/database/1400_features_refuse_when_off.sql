-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A function that is switched off is refused by the server, not only hidden by the app. One table names every function a
-- person or a device calls for it, with a valid call, and says whether it refuses (works is null) or goes on working and
-- why. Each call runs alone and leaves nothing behind. With the switch on every call goes through; with it off a
-- refusing one answers DKG01 with the key of the switch, a working one still goes through, and somebody without the
-- right hears that first and learns nothing about the switch.
begin;
select plan(228);

create temp table door (n int primary key, feature text, name text, who text, call text, works text);
insert into door (n, feature, name, who, call, works) values
 (1, 'managedProfiles', 'create_managed_member', 'a1',
  $c$select public.create_managed_member('00000000-0000-4000-8000-0000005470b1', '{"first_name":"Ada","last_name":"New"}')$c$,
  null),
 (2, 'managedProfiles', 'update_managed_identity', 'a1',
  $c$select public.update_managed_identity('00000000-0000-4000-8000-0000005470c5', '{"first_name":"Ada","last_name":"Corrected"}')$c$,
  'it corrects a member who is there'),
 (3, 'managedProfileAccess', 'create_managed_member', 'a1',
  $c$select public.create_managed_member('00000000-0000-4000-8000-0000005470b1', '{"first_name":"Ada"}', '{"roles":["owner"]}')$c$,
  null),
 (4, 'managedProfileAccess', 'create_managed_member', 'a1',
  $c$select public.create_managed_member('00000000-0000-4000-8000-0000005470b1', '{"first_name":"Ada"}', '{"roles":null,"members":[]}')$c$,
  'a new profile that names nobody uses no list of names'),
 (5, 'managedProfileAccess', 'set_managed_access', 'a1',
  $c$select public.set_managed_access('00000000-0000-4000-8000-0000005470c5', '{"members":["00000000-0000-4000-8000-0000005470c2"]}')$c$,
  null),
 (6, 'managedProfileAccess', 'set_managed_access', 'a1',
  $c$select public.set_managed_access('00000000-0000-4000-8000-0000005470c5', '{}')$c$,
  'it takes every name away'),
 (7, 'coOwner', 'set_co_owner', 'a1',
  $c$select public.set_co_owner('00000000-0000-4000-8000-0000005470c3', 'active')$c$,
  null),
 (8, 'coOwner', 'set_co_owner', 'a1',
  $c$select public.set_co_owner('00000000-0000-4000-8000-0000005470c3', 'passive')$c$,
  null),
 (9, 'coOwner', 'set_co_owner', 'a1',
  $c$select public.set_co_owner('00000000-0000-4000-8000-0000005470c2', 'none')$c$,
  'it ends an appointment'),
 (10, 'coOwner', 'activate_co_owner', 'a1',
  $c$select public.activate_co_owner('00000000-0000-4000-8000-0000005470c2')$c$,
  'it acts on somebody who was appointed while the switch was on'),
 (11, 'nfcBadges', 'register_nfc_badge', 'a1',
  $c$select public.register_nfc_badge('00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470c3', '04a1b2c3d4')$c$,
  null),
 (12, 'nfcBadges', 'register_my_nfc_badge', 'a1',
  $c$select public.register_my_nfc_badge('00000000-0000-4000-8000-0000005470b1', '04a1b2c3d5')$c$,
  null),
 (13, 'qrBadges', 'issue_member_badge', 'a1',
  $c$select public.issue_member_badge('00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470c3')$c$,
  null),
 (14, 'qrBadges', 'issue_my_badge', 'a1',
  $c$select public.issue_my_badge('00000000-0000-4000-8000-0000005470b1')$c$,
  null),
 (15, 'nfcBadges', 'revoke_member_badge', 'a1',
  $c$select public.revoke_member_badge('00000000-0000-4000-8000-0000005470e1')$c$,
  'it ends a badge'),
 (16, 'qrBadges', 'revoke_my_badge', 'a1',
  $c$select public.revoke_my_badge('00000000-0000-4000-8000-0000005470e1')$c$,
  'it ends a badge'),
 (17, 'badgeSignIn', 'set_badge_auth_enabled', 'a1',
  $c$select public.set_badge_auth_enabled('00000000-0000-4000-8000-0000005470e1', true)$c$,
  null),
 (18, 'badgeSignIn', 'set_badge_auth_enabled', 'a1',
  $c$select public.set_badge_auth_enabled('00000000-0000-4000-8000-0000005470e1', false)$c$,
  'it takes the sign-in away from a badge'),
 (19, 'badgeSignIn', 'set_badge_pin', 'a1',
  $c$select public.set_badge_pin('483920')$c$,
  'the PIN belongs to the account, not to one business, and the second person at a till is asked for it too'),
 (20, 'badgeSignIn', 'clear_badge_pin', 'a1',
  $c$select public.clear_badge_pin()$c$,
  'it takes the PIN away'),
 (21, 'kioskMode', 'set_member_kiosk', 'a1',
  $c$select public.set_member_kiosk('00000000-0000-4000-8000-0000005470c3', true)$c$,
  null),
 (22, 'kioskMode', 'set_member_kiosk', 'a1',
  $c$select public.set_member_kiosk('00000000-0000-4000-8000-0000005470c4', false)$c$,
  'it ends a kiosk account'),
 (23, 'kioskMode', 'unset_my_kiosk', 'a4',
  $c$select public.unset_my_kiosk('00000000-0000-4000-8000-0000005470b1')$c$,
  'it ends a kiosk account'),
 (24, 'roleManagement', 'request_matrix_change', 'a1',
  $c$select public.request_matrix_change('00000000-0000-4000-8000-0000005470b1', 'member', array['makeReservations'])$c$,
  null),
 (25, 'roleManagement', 'request_matrix_permission', 'a1',
  $c$select public.request_matrix_permission('00000000-0000-4000-8000-0000005470b1', 'member', 'makeReservations', true)$c$,
  null),
 (26, 'memberNotifications', 'create_group_conversation', 'a1',
  $c$select public.create_group_conversation('00000000-0000-4000-8000-0000005470b1', 'New group', array['00000000-0000-4000-8000-0000005470c2']::uuid[])$c$,
  null),
 (27, 'memberNotifications', 'direct_conversation', 'a1',
  $c$select public.direct_conversation('00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470c3')$c$,
  null),
 (28, 'memberNotifications', 'direct_conversation', 'a1',
  $c$select public.direct_conversation('00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470c2')$c$,
  'it only finds the conversation these two have'),
 (29, 'memberNotifications', 'send_conversation_message', 'a1',
  $c$select public.send_conversation_message('00000000-0000-4000-8000-0000005470d2', 'An answer')$c$,
  null),
 (30, 'memberNotifications', 'send_conversation_message_v2', 'a1',
  $c$select public.send_conversation_message_v2('00000000-0000-4000-8000-0000005470d2', 'An answer', '00000000-0000-4000-8000-0000005470f1')$c$,
  null),
 (31, 'memberNotifications', 'add_conversation_participant', 'a1',
  $c$select public.add_conversation_participant('00000000-0000-4000-8000-0000005470d2', '00000000-0000-4000-8000-0000005470c3')$c$,
  null),
 (32, 'memberNotifications', 'send_member_note', 'a1',
  $c$select public.send_member_note('00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470c2', 'A note')$c$,
  null),
 (33, 'memberNotifications', 'forward_message', 'a1',
  $c$select public.forward_message('account_message', '00000000-0000-4000-8000-0000005470d4', 'conversation', '00000000-0000-4000-8000-0000005470d2')$c$,
  null),
 (34, 'memberNotifications', 'leave_conversation', 'a1',
  $c$select public.leave_conversation('00000000-0000-4000-8000-0000005470d2')$c$,
  'it ends a conversation for the one who leaves'),
 (35, 'messageForwarding', 'set_message_forward_lock', 'a1',
  $c$select public.set_message_forward_lock('member_note', '00000000-0000-4000-8000-0000005470d3', true)$c$,
  'it protects what its author wrote'),
 (36, 'memberDataExport', 'submit_rights_request', 'a1',
  $c$select public.submit_rights_request('00000000-0000-4000-8000-0000005470b1', 'access', 'All of it')$c$,
  'it is a legal right'),
 (37, 'multiSite', 'upsert_site', 'a1',
  $c$select public.upsert_site('00000000-0000-4000-8000-0000005470b1', null, 'New', '', '', '', 'FR', '')$c$,
  null),
 (38, 'multiSite', 'upsert_site', 'a1',
  $c$select public.upsert_site('00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-000000547041', 'Corrected', '', '', '', 'FR', '')$c$,
  'it corrects the site that is there'),
 (39, 'multiSite', 'set_level_site', 'a1',
  $c$select public.set_level_site('00000000-0000-4000-8000-000000547011', '00000000-0000-4000-8000-000000547041')$c$,
  null),
 (40, 'multiSite', 'set_level_site', 'a1',
  $c$select public.set_level_site('00000000-0000-4000-8000-000000547011', null)$c$,
  'it takes the site away'),
 (41, 'multiSite', 'set_member_home_site', 'a1',
  $c$select public.set_member_home_site('00000000-0000-4000-8000-0000005470c3', '00000000-0000-4000-8000-000000547041')$c$,
  null),
 (42, 'multiSite', 'set_member_home_site', 'a1',
  $c$select public.set_member_home_site('00000000-0000-4000-8000-0000005470c3', null)$c$,
  'it takes the site away'),
 (43, 'multiSite', 'delete_site', 'a1',
  $c$select public.delete_site('00000000-0000-4000-8000-000000547042')$c$,
  'it ends a site'),
 (44, 'workspaceBranding', 'set_workspace_branding', 'a1',
  $c$select public.set_workspace_branding('00000000-0000-4000-8000-0000005470b1', '{"seed_color":"#336699"}')$c$,
  'the file of a whole configuration ends by writing the colour it carries'),
 (45, 'workspaceBranding', 'set_workspace_branding', 'a1',
  $c$select public.set_workspace_branding('00000000-0000-4000-8000-0000005470b1', '{"seed_color":null}')$c$,
  'it takes the colour away'),
 (46, 'workspaceVocabulary', 'set_workspace_lexicon_term', 'a1',
  $c$select public.set_workspace_lexicon_term('00000000-0000-4000-8000-0000005470b1', 'en', 'legendFree', 'Open')$c$,
  null),
 (47, 'workspaceVocabulary', 'set_workspace_lexicon_term', 'a1',
  $c$select public.set_workspace_lexicon_term('00000000-0000-4000-8000-0000005470b1', 'en', 'legendFree', null)$c$,
  'it goes back to the product''s word'),
 (48, 'deployments', 'deploy_entities', 'a1',
  $c$select public.deploy_entities('00000000-0000-4000-8000-0000005470b2', '00000000-0000-4000-8000-0000005470b1', array['closure_days'])$c$,
  null),
 (49, 'deployments', 'preview_deployment', 'a1',
  $c$select public.preview_deployment('00000000-0000-4000-8000-0000005470b2', '00000000-0000-4000-8000-0000005470b1', array['closure_days'])$c$,
  'it only shows what would change'),
 (50, 'deployments', 'rollback_deployment', 'a1',
  $c$select public.rollback_deployment('00000000-0000-4000-8000-000000547061')$c$,
  'it takes a deployment back'),
 (51, 'environmentPairs', 'create_workspace_twin', 'a1',
  $c$select public.create_workspace_twin('00000000-0000-4000-8000-0000005470b3')$c$,
  null),
 (52, 'workspaceLibrary', 'save_workspace_as_template', 'a1',
  $c$select public.save_workspace_as_template('00000000-0000-4000-8000-0000005470b1', 'doors', 'Doors')$c$,
  null),
 (53, 'workspaceLibrary', 'save_workspace_as_template_once', 'a1',
  $c$select public.save_workspace_as_template_once('00000000-0000-4000-8000-0000005470b1', 'doors', 'Doors', '', 'private', '{}', null, '00000000-0000-4000-8000-0000005470f3')$c$,
  null),
 (54, 'workspaceLibrary', 'grant_workspace_template', 'a1',
  $c$select public.grant_workspace_template('00000000-0000-4000-8000-000000547052', 'new@refuse-off.test')$c$,
  null),
 (55, 'workspaceLibrary', 'set_workspace_template_visibility', 'a1',
  $c$select public.set_workspace_template_visibility('00000000-0000-4000-8000-000000547052', 'public')$c$,
  null),
 (56, 'workspaceLibrary', 'set_workspace_template_visibility', 'a1',
  $c$select public.set_workspace_template_visibility('00000000-0000-4000-8000-000000547052', 'private')$c$,
  'fewer people see it'),
 (57, 'workspaceLibrary', 'revoke_workspace_template_grant', 'a1',
  $c$select public.revoke_workspace_template_grant('00000000-0000-4000-8000-000000547052', 'old@refuse-off.test')$c$,
  'it takes a person off'),
 (58, 'workspaceLibrary', 'delete_workspace_template', 'a1',
  $c$select public.delete_workspace_template('00000000-0000-4000-8000-000000547052')$c$,
  'it ends a template'),
 (59, 'workspaceLibrary', 'apply_workspace_template', 'a1',
  $c$select public.apply_workspace_template('00000000-0000-4000-8000-0000005470b3', (select id from public.workspace_templates where key = 'tiny'))$c$,
  'a new business and the setup start from a template'),
 (60, 'configurationTransfer', 'import_workspace_configuration', 'a1',
  $c$select public.import_workspace_configuration('00000000-0000-4000-8000-0000005470b1', public.export_workspace_configuration('00000000-0000-4000-8000-0000005470b1'))$c$,
  'a template, a twin and a deployment are carried by it'),
 (61, 'seriesBooking', 'create_series', 'a1',
  $c$select public.create_series('00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-000000547014', pg_temp.today() + time '09:00' + interval '7 days', pg_temp.today() + time '10:00' + interval '7 days', 'daily', pg_temp.today() + interval '9 days')$c$,
  null),
 (62, 'seriesBooking', 'preview_series', 'a1',
  $c$select public.preview_series('00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-000000547014', pg_temp.today() + time '09:00' + interval '7 days', pg_temp.today() + time '10:00' + interval '7 days', 'daily', pg_temp.today() + interval '9 days')$c$,
  null),
 (63, 'seriesBooking', 'convert_to_series', 'a1',
  $c$select public.convert_to_series('00000000-0000-4000-8000-000000547021', 'daily', pg_temp.today() + interval '23 days')$c$,
  null),
 (64, 'seriesBooking', 'cancel_series', 'a1',
  $c$select public.cancel_series('00000000-0000-4000-8000-000000547031')$c$,
  'it ends what repeats already'),
 (65, 'seriesBooking', 'move_reservation', 'a1',
  $c$select public.move_reservation('00000000-0000-4000-8000-000000547022', '00000000-0000-4000-8000-0000005470f4', p_seat_id => '00000000-0000-4000-8000-000000547015')$c$,
  'it moves one of those that repeat already'),
 (66, 'bookForOthers', 'admin_create_reservation_for', 'a1',
  $c$select public.admin_create_reservation_for('00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470c3', '00000000-0000-4000-8000-000000547014', pg_temp.today() + time '09:00' + interval '7 days', pg_temp.today() + time '10:00' + interval '7 days')$c$,
  null),
 (67, 'bookForOthers', 'admin_create_reservation_for', 'a1',
  $c$select public.admin_create_reservation_for('00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470c1', '00000000-0000-4000-8000-000000547014', pg_temp.today() + time '09:00' + interval '7 days', pg_temp.today() + time '10:00' + interval '7 days')$c$,
  'the person books for themselves'),
 (68, 'bookForOthers', 'admin_create_reservation_for', 'a1',
  $c$select public.admin_create_reservation_for('00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470c3', null, pg_temp.today() + time '09:00' + interval '7 days', pg_temp.today() + time '10:00' + interval '7 days', '00000000-0000-4000-8000-000000547011')$c$,
  'a whole level is given under a switch of its own'),
 (69, 'bookForOthers', 'sell_guest_pass', 'a1',
  $c$select public.sell_guest_pass('00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-000000547081', '{"first_name":"Guest"}', '00000000-0000-4000-8000-000000547014', pg_temp.today() + time '09:00' + interval '7 days', pg_temp.today() + time '10:00' + interval '7 days', '00000000-0000-4000-8000-0000005470f5')$c$,
  'the guest of a pass has no account to book with'),
 (70, 'deletionRequests', 'request_reservation_deletion', 'a1',
  $c$select public.request_reservation_deletion('00000000-0000-4000-8000-000000547023')$c$,
  null),
 (71, 'deletionRequests', 'respond_to_event', 'a1',
  $c$select public.respond_to_event('00000000-0000-4000-8000-0000005470f6', true)$c$,
  'a request that waits is decided'),
 (72, 'levelBooking', 'set_member_level_permission', 'a1',
  $c$select public.set_member_level_permission('00000000-0000-4000-8000-0000005470c3', true)$c$,
  null),
 (73, 'levelBooking', 'set_member_level_permission', 'a1',
  $c$select public.set_member_level_permission('00000000-0000-4000-8000-0000005470c3', false)$c$,
  'it takes the right away'),
 (74, 'bookingPolicies', 'set_booking_rule', 'a1',
  $c$select public.set_booking_rule('00000000-0000-4000-8000-0000005470b1', 'allow_past_bookings', 'true')$c$,
  null),
 (75, 'bookingPolicies', 'set_booking_rule', 'a1',
  $c$select public.set_booking_rule('00000000-0000-4000-8000-0000005470b1', 'granularity', '"flexible"')$c$,
  'the step of a booking belongs to another section'),
 (76, 'workingHours', 'set_booking_rule', 'a1',
  $c$select public.set_booking_rule('00000000-0000-4000-8000-0000005470b1', 'work_start_minutes', '480')$c$,
  null),
 (77, 'workingHours', 'set_booking_rule', 'a1',
  $c$select public.set_booking_rule('00000000-0000-4000-8000-0000005470b1', 'open_weekdays', '[1,2,3]')$c$,
  'the open days belong to another section'),
 (78, 'workingHours', 'reset_work_hours', 'a1',
  $c$select public.reset_work_hours('00000000-0000-4000-8000-0000005470b1')$c$,
  'it goes back to the usual hours'),
 (79, 'publicHolidays', 'generate_closure_days', 'a1',
  $c$select public.generate_closure_days('00000000-0000-4000-8000-0000005470b1', 'FR', 2033, true)$c$,
  null),
 (80, 'publicHolidays', 'generate_closure_days', 'a1',
  $c$select public.generate_closure_days('00000000-0000-4000-8000-0000005470b1', 'FR', 2033, false)$c$,
  'it only shows the days'),
 (82, 'workspaceLibrary', 'grant_workspace_template_business', 'a1',
  $c$select public.grant_workspace_template_business('00000000-0000-4000-8000-000000547052', '00000000-0000-4000-8000-0000005470d1')$c$,
  null),
 (83, 'workspaceLibrary', 'grant_workspace_template_organisation', 'a1',
  $c$select public.grant_workspace_template_organisation('00000000-0000-4000-8000-000000547052', '00000000-0000-4000-8000-0000005470d2')$c$,
  null),
 (84, 'workspaceLibrary', 'revoke_workspace_template_audience', 'a1',
  $c$select public.revoke_workspace_template_audience('00000000-0000-4000-8000-000000547052', '00000000-0000-4000-8000-0000005470d3')$c$,
  'it takes a business off'),
 (81, 'publicHolidays', 'closure_days', 'a1',
  $c$delete from public.closure_days where id = '00000000-0000-4000-8000-000000547071'$c$,
  'a closed day is taken away');
grant select on door to authenticated;
-- the day it is in the business, which is not always the day of the server
create function pg_temp.today() returns date language sql as $$ select (now() at time zone 'Europe/Paris')::date $$;
grant execute on function pg_temp.today() to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select ('00000000-0000-4000-8000-0000005470' || s)::uuid, '00000000-0000-0000-0000-000000000000', 'authenticated',
       'authenticated', s || '@refuse-off.test', '', now(), now(), now()
  from unnest(array['a1', 'a2', 'a3', 'a4', 'a9']) s;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values
 ('00000000-0000-4000-8000-0000005470b1', 'Doors', 'FR', 'EUR', 'Europe/Paris', '00000000-0000-4000-8000-0000005470a1');
-- the owner, somebody appointed to co-own, a plain member, a wall tablet, and a member without an account
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, co_owner, is_kiosk, status) values
 ('00000000-0000-4000-8000-0000005470c1', '00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470a1', true, true, 'none', false, 'active'),
 ('00000000-0000-4000-8000-0000005470c2', '00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470a2', false, true, 'passive', false, 'active'),
 ('00000000-0000-4000-8000-0000005470c3', '00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470a3', false, false, 'none', false, 'active'),
 ('00000000-0000-4000-8000-0000005470c4', '00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470a4', false, false, 'none', true, 'active');
insert into public.members (id, workspace_id, user_id, status, origin, managed_name, managed_by) values
 ('00000000-0000-4000-8000-0000005470c5', '00000000-0000-4000-8000-0000005470b1', null, 'active', 'delegated', 'Ada OLD', '00000000-0000-4000-8000-0000005470a1');
insert into public.account_badge_pins (user_id, pin_hash, pin_set_at, pin_length)
values ('00000000-0000-4000-8000-0000005470a1', extensions.crypt('483920', extensions.gen_salt('bf', 4)), now(), 6);
insert into public.member_badges (id, workspace_id, member_id, token_hash, label, kind)
values ('00000000-0000-4000-8000-0000005470e1', '00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470c1', public.badge_token_hash('04ffffffff'), '', 'nfc');
insert into public.conversations (id, workspace_id, kind, title, created_by) values
 ('00000000-0000-4000-8000-0000005470d1', '00000000-0000-4000-8000-0000005470b1', 'direct', null, '00000000-0000-4000-8000-0000005470c1'),
 ('00000000-0000-4000-8000-0000005470d2', '00000000-0000-4000-8000-0000005470b1', 'group', 'Old group', '00000000-0000-4000-8000-0000005470c1');
insert into public.conversation_participants (conversation_id, member_id, is_admin) values
 ('00000000-0000-4000-8000-0000005470d1', '00000000-0000-4000-8000-0000005470c1', false), ('00000000-0000-4000-8000-0000005470d1', '00000000-0000-4000-8000-0000005470c2', false),
 ('00000000-0000-4000-8000-0000005470d2', '00000000-0000-4000-8000-0000005470c1', true), ('00000000-0000-4000-8000-0000005470d2', '00000000-0000-4000-8000-0000005470c2', true);
insert into public.member_notes (id, workspace_id, from_member_id, to_member_id, body, conversation_id) values
 ('00000000-0000-4000-8000-0000005470d3', '00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470c1', '00000000-0000-4000-8000-0000005470c2', 'Hello', '00000000-0000-4000-8000-0000005470d1');
insert into public.account_conversations (id, user_a, user_b) values ('00000000-0000-4000-8000-0000005470d5', '00000000-0000-4000-8000-0000005470a1', '00000000-0000-4000-8000-0000005470a2');
insert into public.account_messages (id, conversation_id, author_id, body)
values ('00000000-0000-4000-8000-0000005470d4', '00000000-0000-4000-8000-0000005470d5', '00000000-0000-4000-8000-0000005470a2', 'From outside');

-- places, sites and looks: the business has places that are open at every hour, a second site and a side it is paired
-- with (00000000-0000-4000-8000-0000005470b2, where every switch is off); 00000000-0000-4000-8000-0000005470b3 has no twin
update public.workspaces
   set feature_flags = '{"placeBooking": true, "setupGuide": true, "levelBooking": true, "guestPasses": true, "invoicing": true}',
       pair_id = '00000000-0000-4000-8000-0000005470f7', environment = 'prod',
       booking_rules = '{"open_weekdays":[1,2,3,4,5,6,7],"granularity":"flexible","work_start_minutes":0,"work_end_minutes":1440,"min_duration_minutes":1}'
 where id = '00000000-0000-4000-8000-0000005470b1';
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, pair_id, feature_flags) values
 ('00000000-0000-4000-8000-0000005470b2', 'Doors', 'FR', 'EUR', 'Europe/Paris', '00000000-0000-4000-8000-0000005470a1', 'dev', '00000000-0000-4000-8000-0000005470f7', '{"environmentPairs": false, "deployments": false}'),
 ('00000000-0000-4000-8000-0000005470b3', 'Alone', 'FR', 'EUR', 'Europe/Paris', '00000000-0000-4000-8000-0000005470a1', 'dev', null, '{}');
insert into public.members (workspace_id, user_id, is_owner, is_admin, status) values
 ('00000000-0000-4000-8000-0000005470b2', '00000000-0000-4000-8000-0000005470a1', true, true, 'active'), ('00000000-0000-4000-8000-0000005470b3', '00000000-0000-4000-8000-0000005470a1', true, true, 'active');
insert into public.sites (id, workspace_id, name, is_default) values
 ('00000000-0000-4000-8000-000000547041', '00000000-0000-4000-8000-0000005470b1', 'First', true), ('00000000-0000-4000-8000-000000547042', '00000000-0000-4000-8000-0000005470b1', 'Second', false);
insert into public.levels (id, workspace_id, name, bookable_as_whole) values ('00000000-0000-4000-8000-000000547011', '00000000-0000-4000-8000-0000005470b1', 'Ground', true);
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values ('00000000-0000-4000-8000-000000547012', '00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-000000547011', 'Room', 0, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h) values ('00000000-0000-4000-8000-000000547013', '00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-000000547012', 1, 1, 4, 2);
insert into public.seats (id, workspace_id, desk_id, x, y) values ('00000000-0000-4000-8000-000000547014', '00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-000000547013', 1, 1), ('00000000-0000-4000-8000-000000547015', '00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-000000547013', 3, 1);
-- a booking of the owner that could repeat, two that repeat already, one that has begun, and one of the member
insert into public.reservations (id, workspace_id, member_id, seat_id, starts_at, ends_at, status, series_id) values
 ('00000000-0000-4000-8000-000000547021', '00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470c1', '00000000-0000-4000-8000-000000547014', pg_temp.today() + time '09:00' + interval '21 days', pg_temp.today() + time '10:00' + interval '21 days', 'reserved', null),
 ('00000000-0000-4000-8000-000000547022', '00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470c1', '00000000-0000-4000-8000-000000547014', pg_temp.today() + time '09:00' + interval '14 days', pg_temp.today() + time '10:00' + interval '14 days', 'reserved', '00000000-0000-4000-8000-000000547031'),
 ('00000000-0000-4000-8000-000000547024', '00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470c1', '00000000-0000-4000-8000-000000547014', pg_temp.today() + time '09:00' + interval '15 days', pg_temp.today() + time '10:00' + interval '15 days', 'reserved', '00000000-0000-4000-8000-000000547031'),
 ('00000000-0000-4000-8000-000000547023', '00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470c1', '00000000-0000-4000-8000-000000547014', now() - interval '2 hours', now() - interval '1 hour', 'completed', null),
 ('00000000-0000-4000-8000-000000547025', '00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470c3', '00000000-0000-4000-8000-000000547015', now() - interval '2 hours', now() - interval '1 hour', 'completed', null);
insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status) values
 ('00000000-0000-4000-8000-0000005470f6', '00000000-0000-4000-8000-0000005470b1', 'reservation_delete', 'submitted', '00000000-0000-4000-8000-0000005470c3', '00000000-0000-4000-8000-0000005470c3', '{"reservation_id": "00000000-0000-4000-8000-000000547025"}', 'pending');
insert into public.guest_pass_offers (id, workspace_id, name, unit, price_cents) values ('00000000-0000-4000-8000-000000547081', '00000000-0000-4000-8000-0000005470b1', 'Hour', 'hour', 0);
insert into public.closure_days (id, workspace_id, day, reason) values ('00000000-0000-4000-8000-000000547071', '00000000-0000-4000-8000-0000005470b1', '2033-12-24', 'Closed');
insert into public.workspace_templates (id, key, name, visibility, owner_workspace_id) values ('00000000-0000-4000-8000-000000547052', 'old_doors', 'Old doors', 'shared', '00000000-0000-4000-8000-0000005470b1');
insert into public.workspace_template_grants (template_id, grantee_email) values ('00000000-0000-4000-8000-000000547052', 'old@refuse-off.test');
-- a linked business and an organisation to share it with
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values
 ('00000000-0000-4000-8000-0000005470d1', 'Linked', 'FR', 'EUR', 'Europe/Paris', '00000000-0000-4000-8000-0000005470a1');
insert into public.suppliers (id, workspace_id, supplier_number, name) values ('00000000-0000-4000-8000-0000005470d4', '00000000-0000-4000-8000-0000005470b1', 'L-1', 'Linked');
insert into public.party_links (workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id, decided_at) values
 ('00000000-0000-4000-8000-0000005470b1', 'supplier', '00000000-0000-4000-8000-0000005470d4', '00000000-0000-4000-8000-0000005470d1', 'confirmed', gen_random_uuid(), now());
insert into public.organisations (id, name, head_workspace_id) values ('00000000-0000-4000-8000-0000005470d2', 'Doors and more', '00000000-0000-4000-8000-0000005470b1');
update public.workspaces set organisation_id = '00000000-0000-4000-8000-0000005470d2' where id = '00000000-0000-4000-8000-0000005470b1';
insert into public.deployments (id, workspace_id, pair_id, from_workspace_id, to_workspace_id, direction, entities, snapshot, before)
select '00000000-0000-4000-8000-000000547061', '00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470f7', '00000000-0000-4000-8000-0000005470b2', '00000000-0000-4000-8000-0000005470b1', 'dev_to_prod', array['closure_days'], '{"tables": {}}', '{"tables": {}}';

-- Switches [p_feature] on with everything it rests on, or off alone.
create function pg_temp.switch(p_feature text, p_on boolean) returns void language sql as $$
  with recursive up(key) as (
    select p_feature
    union
    select e.parent from up join public.feature_registry_entries e on e.feature_key = up.key where e.parent is not null
  )
  update public.workspaces
     set feature_flags = coalesce(feature_flags, '{}'::jsonb)
                         || (select jsonb_object_agg(key, true) from up) || jsonb_build_object(p_feature, p_on)
   where id in ('00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470b3');
$$;

-- What [p_call] answers to the person [p_who]: ok, or the code and the detail. Whatever it did is taken back.
create function pg_temp.answer(p_call text, p_who text) returns text language plpgsql as $$
declare v_code text; v_detail text; v_message text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', '00000000-0000-4000-8000-0000005470' || p_who,
    'role', 'authenticated')::text, true);
  begin
    set local role authenticated;
    execute p_call;
    raise exception 'taken back' using errcode = 'ZZ001';
  exception when others then
    get stacked diagnostics v_code = returned_sqlstate, v_detail = pg_exception_detail, v_message = message_text;
  end;
  if v_code = 'ZZ001' then return 'ok'; end if;
  return v_code || ' ' || case when v_code = 'DKG01' then v_detail else v_message end;
end;
$$;

-- The answer of the row [p_n] with its switch on or off, to the one it is meant for or to [p_who].
create function pg_temp.door_answer(p_n int, p_on boolean, p_who text default null) returns text language plpgsql as $$
declare d door; v_answer text;
begin
  select * into d from door where n = p_n;
  perform pg_temp.switch(d.feature, p_on);
  v_answer := pg_temp.answer(d.call, coalesce(p_who, d.who));
  perform pg_temp.switch(d.feature, true);
  return v_answer;
end;
$$;

select ok(not exists (select 1 from door d
                       where not exists (select 1 from public.feature_registry_entries e where e.feature_key = d.feature)),
  'every switch of the table is a switch');

-- the control: a valid call goes through while the switch is on
select is(pg_temp.door_answer(n, true), 'ok', feature || ' on: ' || name || ' goes through (' || n || ')') from door order by n;

-- switched off
select is(pg_temp.door_answer(n, false),
          case when works is null then 'DKG01 ' || jsonb_build_object('feature', feature)::text else 'ok' end,
          feature || ' off: ' || name || case when works is null then ' refuses' else ' works: ' || works end
            || ' (' || n || ')')
  from door order by n;

-- somebody from outside hears what they heard before, never that the function is off
select ok(pg_temp.door_answer(n, false, 'a9') not like 'ok%' and pg_temp.door_answer(n, false, 'a9') not like 'DKG01%',
          feature || ' off: ' || name || ' says nothing about the switch to somebody from outside (' || n || ')')
  from door where works is null order by n;

-- a booking rule asks for the switch of the section that writes it: every key of the two sections, and no other
create function pg_temp.rules_refused(p_feature text, p_keys text[]) returns text[] language plpgsql as $$
declare v text[];
begin
  perform pg_temp.switch('bookingPolicies', p_feature <> 'bookingPolicies');
  perform pg_temp.switch('workingHours', p_feature <> 'workingHours');
  select array_agg(k order by o) into v from unnest(p_keys) with ordinality u(k, o)
   where pg_temp.answer(format('select public.set_booking_rule(%L, %L, ''1'')', '00000000-0000-4000-8000-0000005470b1', k), 'a1')
         = 'DKG01 ' || jsonb_build_object('feature', p_feature)::text;
  perform pg_temp.switch('bookingPolicies', true);
  perform pg_temp.switch('workingHours', true);
  return v;
end;
$$;
create temp table rule_keys as
  select array['allow_past_bookings', 'admin_check_out', 'legend_profile', 'outside_hours_mode', 'simultaneous_reservations', 'advance_horizon_days',
               'max_series_days', 'min_duration_minutes', 'max_duration_minutes'] as policies,
         array['work_start_minutes', 'half_boundary_minutes', 'work_end_minutes', 'half_day_hours', 'full_day_hours'] as hours,
         array['open_weekdays', 'granularity', 'default_period'] as others;
select is(pg_temp.rules_refused('bookingPolicies', policies || hours || others), policies, 'bookingPolicies off: its nine keys refuse and no other')
  from rule_keys;
select is(pg_temp.rules_refused('workingHours', policies || hours || others), hours, 'workingHours off: its five keys refuse and no other')
  from rule_keys;

-- the assistant sets the opening hours through the same function: the hours refuse, the open days go on
create function pg_temp.assistant_hours(p_args text) returns text language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-0000005470a1","role":"authenticated"}', true);
  return public.mcp_op_set_opening_hours(
    jsonb_populate_record(null::public.mcp_call_context, '{"workspace_id":"00000000-0000-4000-8000-0000005470b1"}'), p_args::jsonb) ->> 'status';
exception when others then
  return sqlstate;
end;
$$;
select pg_temp.switch('workingHours', false);
select is(pg_temp.assistant_hours('{"work_start_minutes": "60"}'), 'DKG01', 'workingHours off: the assistant changes no hours');
select is(pg_temp.assistant_hours('{"open_weekdays": "1,2,3"}'), 'completed', 'workingHours off: the assistant still sets the open days');
select pg_temp.switch('workingHours', true);
select is(pg_temp.assistant_hours('{"work_start_minutes": "60"}'), 'completed', 'workingHours on: the assistant changes the hours');
update public.workspaces set booking_rules = booking_rules || '{"open_weekdays":[1,2,3,4,5,6,7],"work_start_minutes":0}' where id = '00000000-0000-4000-8000-0000005470b1';

-- the public card goes with its switch: a stranger hears what they hear of any business without a card, not that a function is off
select pg_temp.switch('publicListings', true);
update public.workspaces set visibility = 'public', visibility_set_at = now() where id = '00000000-0000-4000-8000-0000005470b1';
select is(pg_temp.answer($$select public.request_public_workspace_profile('00000000-0000-4000-8000-0000005470b1')$$, 'a9'), 'ok', 'publicListings on: a stranger can ask to join');
select pg_temp.switch('publicListings', false);
select is(pg_temp.answer($$select public.request_public_workspace_profile('00000000-0000-4000-8000-0000005470b1')$$, 'a9'), 'P0001 workspace not published',
  'publicListings off: the business has no card to answer from');
select pg_temp.switch('publicListings', true);

-- the guest of a pass is exempt for the call that sells it, not for what follows in the same transaction
create function pg_temp.guest_then_member() returns text language plpgsql as $$
declare v_guest uuid;
begin
  perform pg_temp.switch('bookForOthers', false);
  perform set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-0000005470a1","role":"authenticated"}', true);
  v_guest := (public.sell_guest_pass('00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-000000547081', '{"first_name":"Guest"}', '00000000-0000-4000-8000-000000547014', pg_temp.today() + time '09:00' + interval '7 days',
                pg_temp.today() + time '10:00' + interval '7 days', '00000000-0000-4000-8000-0000005470f5') ->> 'member_id')::uuid;
  perform public.admin_create_reservation_for('00000000-0000-4000-8000-0000005470b1', v_guest, '00000000-0000-4000-8000-000000547014', pg_temp.today() + time '11:00' + interval '7 days', pg_temp.today() + time '12:00' + interval '7 days');
  return 'ok';
exception when others then
  return sqlstate;
end;
$$;
select is(pg_temp.guest_then_member(), 'DKG01', 'bookForOthers off: once the pass is sold, a further booking for its guest refuses');
select pg_temp.switch('bookForOthers', true);

-- the one place that decides it
select throws_ok(format('select public.require_feature(%L, %L)', '00000000-0000-4000-8000-0000005470b1', 'noSuchSwitch'), 'XX000', null,
  'an unknown key is a mistake of the caller');
select is(array(select r from unnest(array['anon', 'authenticated']) r
                 where has_function_privilege(r, 'public.require_feature(uuid, text)', 'execute')), '{}'::text[],
  'only functions of the server ask it');
select is(array(select r from unnest(array['anon', 'authenticated']) r
                 where has_function_privilege(r, 'public.managed_access_names_somebody(jsonb)', 'execute')), '{}'::text[],
  'who is named is asked by functions of the server only');

-- the rights of a role are written by the two functions that ask who validates, and by nothing a person can call
select is(array(select r || ' ' || f from unnest(array['anon', 'authenticated']) r,
                       unnest(array['public.set_role_permissions(uuid, text, text[])', 'public.set_role_permission(uuid, text, text, boolean)']) f
                 where has_function_privilege(r, f, 'execute')), '{}'::text[],
  'the rights of a role are written by functions of the server only');

-- a change of the rights that was asked for while the switch was on is still decided, and applied
select pg_temp.switch('roleManagement', false);
insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
values ('00000000-0000-4000-8000-0000005470f2', '00000000-0000-4000-8000-0000005470b1', 'matrix_change', 'submitted', '00000000-0000-4000-8000-0000005470c1', '00000000-0000-4000-8000-0000005470c1',
        '{"role": "member", "permission": "manageMembers", "enabled": true, "before": null}', 'pending');
select lives_ok($$update public.events set status = 'confirmed' where id = '00000000-0000-4000-8000-0000005470f2'$$,
  'off: a change that waits can be decided');
select ok((select role_permissions->'member' ? 'manageMembers' from public.workspaces where id = '00000000-0000-4000-8000-0000005470b1'),
  'off: the decided change is applied');
select pg_temp.switch('roleManagement', true);

-- the assistant reads a refusal, not an error
select is(public.mcp_outcome_of('DKG01', 'this function is off in this business'),
  public.mcp_outcome('conflict', '{"reason": "this function is off in this business"}', 'refused'),
  'the assistant is told why');

-- a deployment that the switch does not refuse says by a code why it is refused
select is(pg_temp.answer($c$select public.deploy_entities('00000000-0000-4000-8000-0000005470b2', '00000000-0000-4000-8000-0000005470b1', '{}')$c$, 'a1')
    || ', ' || pg_temp.answer((select call from door where n = 48), 'a2'),
  'DKG11 nothing to deploy, DKN01 not allowed to deploy in this direction', 'a deployment names what it carries and who may make it');

-- guest visits have no page yet: no level switches them on, a lower one still ends them
update public.workspaces set feature_flags = '{"placeBooking": true, "guestParticipation": false}' where id = '00000000-0000-4000-8000-0000005470b1';
select ok(not (public.setup_levels_plan('00000000-0000-4000-8000-0000005470b1', '{"bookings": "resources"}')->'switch_on' ? 'guestParticipation'),
  'a level does not switch guest visits on');
update public.workspaces
   set feature_flags = (select jsonb_object_agg(feature_key, true) from public.feature_registry_entries) where id = '00000000-0000-4000-8000-0000005470b1';
select ok(public.setup_levels_plan('00000000-0000-4000-8000-0000005470b1', '{"bookings": "simple"}')->'switch_off' ? 'guestParticipation',
  'a lower level switches guest visits off where they are on');

select * from finish();
rollback;
