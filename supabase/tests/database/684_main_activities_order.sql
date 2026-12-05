-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4620 (1083): the main activity first. The feature is registered, asked for (off) and under no parent; its template
-- field is a literal flag of the operations; the two settings are enums set per workspace by whoever holds
-- workspaceSettings, their defaults each role's own order and their choices the activities that role has; the setup
-- levels place the feature in operations/insight and the builtin association template names it, off. Rolled back.
begin;
select plan(12);

select is(public.feature_registry() -> 'mainActivitiesOrder' ->> 'default', 'false', 'the feature is off by default');
select is(public.feature_registry() -> 'mainActivitiesOrder' ->> 'parent', null, 'and under no parent');
select is((select entry ->> 'process' from public.template_field_entries
            where field_id = 'workspace.feature_flags.mainActivitiesOrder'),
          'operations', 'its template field is a flag of the operations');

select is((select type || ' ' || default_value::text || ' ' || choices::text from public.setting_definitions
            where key = 'menu.staff_first_activity'),
          'enum "calendar" ["calendar", "reserve", "classes", "till"]',
          'the staff''s first activity: the calendar, among the staff''s activities');
select is((select type || ' ' || default_value::text || ' ' || choices::text from public.setting_definitions
            where key = 'menu.member_first_activity'),
          'enum "reserve" ["reserve", "calendar", "classes"]',
          'a member''s first activity: Reserve, among a member''s activities');
select is((select count(*)::int from public.setting_definitions
            where key in ('menu.staff_first_activity', 'menu.member_first_activity')
              and edit_permission = 'workspaceSettings' and scopes = array['workspace'] and group_key = 'business'
              and editable),
          2, 'both are set per workspace by whoever holds workspaceSettings');

select is(public.setting_value_problem('enum', '"till"'::jsonb, null, null, null,
            (select choices from public.setting_definitions where key = 'menu.staff_first_activity')),
          null, 'the till may lead for the staff');
select isnt(public.setting_value_problem('enum', '"till"'::jsonb, null, null, null,
            (select choices from public.setting_definitions where key = 'menu.member_first_activity')),
          null, 'but not for a member, who has no till');
select isnt(public.setting_value_problem('enum', '"overview"'::jsonb, null, null, null,
            (select choices from public.setting_definitions where key = 'menu.staff_first_activity')),
          null, 'the overview is never chosen: it stays the owners'' first');

select ok(exists (
    select 1
      from jsonb_array_elements(public.setup_level_catalogue() -> 'processes') p,
           jsonb_array_elements(p -> 'levels') l
     where p ->> 'process' = 'operations' and l ->> 'level' = 'insight'
       and l -> 'features' ? 'mainActivitiesOrder'),
  'the setup levels place it in operations/insight');
select is((select configuration -> 'workspace' -> 'feature_flags' -> 'mainActivitiesOrder' from public.workspace_templates
            where key = 'association_fr' and owner_workspace_id is null),
          'false'::jsonb, 'the builtin association template names it, off');

select ok(public.deskilo_schema_version() >= 1083, 'the version marker reaches 1083');

select * from finish();
rollback;
