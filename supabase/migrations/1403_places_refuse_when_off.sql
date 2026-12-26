-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (an app of the last release hides these pages while the function is off, so it does not call them)
--
-- A function that is switched off is refused by the server, not only hidden by the app: places, sites and looks. Each
-- function below asks after the right, so somebody without the right hears that first. Refused is what is new; reading,
-- correcting, taking away and ending what is there goes on. supabase/tests/database/1400_features_refuse_when_off.sql
-- names every function and its reason, also those that are not patched here: set_workspace_branding (the file of a whole
-- configuration ends by writing the colour it carries), import_workspace_configuration (a template, a twin and a
-- deployment are carried by it) and request_public_workspace_profile (the card of a business leaves the directory with
-- the switch, and a stranger then hears what they hear of any business without a card).

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

-- The definition p_def with the one place that matches p_pattern written as p_new; null unless there is exactly one.
-- Installations hold older functions with other line breaks and comments than these files, so a place is named by the
-- words of its code.
create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text)
returns text language plpgsql as $f$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end;
$f$;
revoke execute on function pg_temp.place_replace(text, text, text) from public, anon;

-- upsert_site: a new site; the one that is there is still corrected
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.upsert_site(uuid, uuid, text, text, text, text, text, text, integer, text, text, text)'::regprocedure),
    $o$  if p_id is null then$o$,
    $n$  if p_id is null then
    perform public.require_feature(p_workspace_id, 'multiSite');$n$);
  if v_def is null then
    raise exception '1403: the upsert_site anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- set_level_site: giving a level a site; taking it away goes on
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.set_level_site(uuid, uuid)'::regprocedure),
    $p$if\s+p_site_id\s+is\s+not\s+null\s+and\s+not\s+exists\s+\(\s*select\s+1\s+from\s+public\.sites\s+where\s+id\s+=\s+p_site_id\s+and\s+workspace_id\s+=\s+v_ws\s*\)\s+then\M$p$,
    $n$if p_site_id is not null then
    perform public.require_feature(v_ws, 'multiSite');
  end if;
  if p_site_id is not null and not exists (select 1 from public.sites where id = p_site_id and workspace_id = v_ws) then$n$);
  if v_def is null then
    raise exception '1403: the set_level_site place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- set_member_home_site: giving a member a site; taking it away goes on
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.set_member_home_site(uuid, uuid)'::regprocedure),
    $p$if\s+p_site_id\s+is\s+not\s+null\s+and\s+not\s+exists\s+\(\s*select\s+1\s+from\s+public\.sites\s+where\s+id\s+=\s+p_site_id\s+and\s+workspace_id\s+=\s+v_ws\s*\)\s+then\M$p$,
    $n$if p_site_id is not null then
    perform public.require_feature(v_ws, 'multiSite');
  end if;
  if p_site_id is not null and not exists (select 1 from public.sites where id = p_site_id and workspace_id = v_ws) then$n$);
  if v_def is null then
    raise exception '1403: the set_member_home_site place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- set_workspace_lexicon_term: a word of the business; going back to the product's word goes on
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.set_workspace_lexicon_term(uuid, text, text, text)'::regprocedure),
    $p$if\s+p_locale\s+not\s+in\s+\(\s*'en',\s*'fr',\s*'de',\s*'es',\s*'it'\s*\)\s+then\M$p$,
    $n$if p_text is not null then
    perform public.require_feature(p_workspace_id, 'workspaceVocabulary');
  end if;
  if p_locale not in ('en','fr','de','es','it') then$n$);
  if v_def is null then
    raise exception '1403: the set_workspace_lexicon_term place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- deploy_entities: the page deploys into the business it stands in, so that one is asked, not the one the configuration
-- comes from. Stated whole from its live definition, which two earlier migrations patched already.
-- Its two refusals without a code get theirs with it.
-- restates 0188: 7 of 39 lines change
CREATE OR REPLACE FUNCTION public.deploy_entities(p_from uuid, p_to uuid, p_entities text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_direction text; v_preview jsonb; v_snapshot jsonb; v_before jsonb; v_id uuid; v_pair uuid; v_name text;
  v_jobs jsonb := '[]'::jsonb;
begin
  if p_entities is null or array_length(p_entities, 1) is null then
    perform public.refuse('DKG11', '{"field": "entities", "reason": "missing"}'::jsonb, 'nothing to deploy');
  end if;
  v_direction := public.deployment_direction(p_from, p_to);
  if not public.may_deploy(p_from, p_to) then
    perform public.refuse('DKN01', null, 'not allowed to deploy in this direction');
  end if;
  perform public.require_feature(p_to, 'deployments');
  perform set_config('deskilo.deploying', p_from::text || ':' || p_to::text, true);
  v_preview := public.preview_deployment(p_from, p_to, p_entities);
  v_before := public.export_entities(p_to, p_entities);
  v_snapshot := public.export_entities(p_from, p_entities);
  perform public.import_workspace_configuration(p_to, v_snapshot - 'tables' || jsonb_build_object('tables', (v_snapshot->'tables') - 'floor_plan'), 'mirror');
  if 'floor_plan' = any (p_entities) then
    v_jobs := public.merge_floor_plan(p_to, v_snapshot->'tables'->'floor_plan')->'copy_jobs';
  end if;
  -- #1010 — the designs' images: one copy job per file under report/.
  if 'document_design' = any (p_entities) then
    v_jobs := v_jobs || coalesce((select jsonb_agg(jsonb_build_object('from', o.name, 'to', regexp_replace(o.name, '^[^/]+', p_to::text)))
      from storage.objects o where o.bucket_id = 'floor-plans' and o.name like p_from::text || '/report/%'), '[]'::jsonb);
  end if;
  select pair_id into v_pair from public.workspaces where id = p_from;
  select coalesce(display_name, '') into v_name from public.profiles where id = auth.uid();
  insert into public.deployments (workspace_id, pair_id, from_workspace_id, to_workspace_id, direction, entities, snapshot, before, summary, actor_user_id, actor_name)
  values (p_to, v_pair, p_from, p_to, v_direction, p_entities, v_snapshot, v_before, v_preview->'entities', auth.uid(), v_name)
  returning id into v_id;
  return jsonb_build_object('id', v_id, 'direction', v_direction, 'entities', v_preview->'entities', 'copy_jobs', v_jobs);
end;
$function$;
revoke execute on function public.deploy_entities(uuid, uuid, text[]) from public, anon;

-- create_workspace_twin: a new twin
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.create_workspace_twin(uuid)'::regprocedure),
    $o$  select * into v_ws from public.workspaces where id = p_workspace_id;$o$,
    $n$  perform public.require_feature(p_workspace_id, 'environmentPairs');
  select * into v_ws from public.workspaces where id = p_workspace_id;$n$);
  if v_def is null then
    raise exception '1403: the create_workspace_twin anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- save_workspace_as_template: a new template, also through save_workspace_as_template_once, which calls it once it
-- knows that the request is not a repeated one
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.save_workspace_as_template(uuid, text, text, text, text, text[], text[])'::regprocedure),
    $p$if\s+p_visibility\s+not\s+in\s+\(\s*'private',\s*'shared',\s*'public'\s*\)\s+then\M$p$,
    $n$perform public.require_feature(p_workspace_id, 'workspaceLibrary');
  if p_visibility not in ('private', 'shared', 'public') then$n$);
  if v_def is null then
    raise exception '1403: the save_workspace_as_template place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- grant_workspace_template: one more person
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.grant_workspace_template(uuid, text)'::regprocedure),
    $p$v_email\s+:=\s+lower\(\s*trim\(\s*coalesce\(\s*p_email,\s*''\s*\)\s*\)\s*\);$p$,
    $n$perform public.require_feature((select t.owner_workspace_id from public.workspace_templates t where t.id = p_template_id),
                                 'workspaceLibrary');
  v_email := lower(trim(coalesce(p_email, '')));$n$);
  if v_def is null then
    raise exception '1403: the grant_workspace_template place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- set_workspace_template_visibility: more people; fewer people goes on
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.set_workspace_template_visibility(uuid, text)'::regprocedure),
    $p$update\s+public\.workspace_templates\M$p$,
    $n$if exists (select 1 from public.workspace_templates t
              where t.id = p_template_id
                and array_position(array['private', 'shared', 'public'], p_visibility)
                    > array_position(array['private', 'shared', 'public'], t.visibility)) then
    perform public.require_feature((select t.owner_workspace_id from public.workspace_templates t where t.id = p_template_id),
                                   'workspaceLibrary');
  end if;
  update public.workspace_templates$n$);
  if v_def is null then
    raise exception '1403: the set_workspace_template_visibility place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- create_series: a booking that repeats; preview_series shows what this one answers and refuses with it
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.create_series(uuid, uuid, timestamp with time zone, timestamp with time zone, text, timestamp with time zone, uuid, uuid, uuid)'::regprocedure),
    $o$  if p_pattern not in ('daily','weekdays','weekly') then$o$,
    $n$  perform public.require_feature(p_workspace_id, 'seriesBooking');
  if p_pattern not in ('daily','weekdays','weekly') then$n$);
  if v_def is null then
    raise exception '1403: the create_series anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- convert_to_series: a booking that begins to repeat
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.convert_to_series(uuid, text, timestamp with time zone, timestamp with time zone, timestamp with time zone)'::regprocedure),
    $p$if\s+v_res\.status\s+<>\s+'reserved'\s+then\M$p$,
    $n$perform public.require_feature(v_res.workspace_id, 'seriesBooking');
  if v_res.status <> 'reserved' then$n$);
  if v_def is null then
    raise exception '1403: the convert_to_series place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- admin_create_reservation_for: a place booked for somebody else. A whole level has a switch of its own
-- (adminLevelAssign, asked below), and the guest of a pass that is sold has no account to book with: sell_guest_pass
-- names that guest for the length of its call
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.admin_create_reservation_for(uuid, uuid, uuid, timestamp with time zone, timestamp with time zone, uuid)'::regprocedure),
    $o$  if (p_seat_id is null) = (p_level_id is null) then$o$,
    $n$  if p_level_id is null and p_subject_member_id <> v_actor.id
     and p_subject_member_id::text is distinct from current_setting('deskilo.guest_pass_booking', true) then
    perform public.require_feature(p_workspace_id, 'bookForOthers');
  end if;
  if (p_seat_id is null) = (p_level_id is null) then$n$);
  if v_def is null then
    raise exception '1403: the admin_create_reservation_for anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- sell_guest_pass: the guest it books for, named for this call only
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.sell_guest_pass(uuid, uuid, jsonb, uuid, timestamp with time zone, timestamp with time zone, uuid, boolean, text, integer)'::regprocedure),
    $o$  for v_day in 0 .. p_days - 1 loop$o$,
    $n$  perform set_config('deskilo.guest_pass_booking', v_member::text, true);
  for v_day in 0 .. p_days - 1 loop$n$);
  if v_def is null then
    raise exception '1403: the sell_guest_pass anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- sell_guest_pass: and no longer once the places are booked
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.sell_guest_pass(uuid, uuid, jsonb, uuid, timestamp with time zone, timestamp with time zone, uuid, boolean, text, integer)'::regprocedure),
    $o$  -- the charge and its invoice$o$,
    $n$  perform set_config('deskilo.guest_pass_booking', '', true);

  -- the charge and its invoice$n$);
  if v_def is null then
    raise exception '1403: the sell_guest_pass anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- request_reservation_deletion: a new request; one that waits is still decided
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.request_reservation_deletion(uuid, text)'::regprocedure),
    $p$if\s+v_res\.status\s+not\s+in\s+\(\s*'reserved',\s*'checked_in',\s*'completed'\s*\)\s+then\M$p$,
    $n$perform public.require_feature(v_res.workspace_id, 'deletionRequests');
  if v_res.status not in ('reserved','checked_in','completed') then$n$);
  if v_def is null then
    raise exception '1403: the request_reservation_deletion place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- set_member_level_permission: the right to a whole level; taking it away goes on
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.set_member_level_permission(uuid, boolean)'::regprocedure),
    $p$if\s+v_actor\.id\s+=\s+v_subject\.id\s+then\M$p$,
    $n$if p_allowed then
    perform public.require_feature(v_subject.workspace_id, 'levelBooking');
  end if;
  if v_actor.id = v_subject.id then$n$);
  if v_def is null then
    raise exception '1403: the set_member_level_permission place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- set_booking_rule: the keys the sections "Booking rules" and "Working hours" of the app write (AvailabilityPolicies
-- with AvailabilityLimits, and WorkHours.toRules); every other key belongs to another section. The assistant sets the
-- opening hours through this function too (mcp_op_set_opening_hours)
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.set_booking_rule(uuid, text, jsonb)'::regprocedure),
    $p$if\s+p_key\s+!\~\s+'\^\[a-z\]\[a-z0-9_\]\{0,63\}\$'\s+then\M$p$,
    $n$if p_key in ('allow_past_bookings', 'admin_check_out', 'legend_profile', 'outside_hours_mode', 'simultaneous_reservations',
               'advance_horizon_days', 'max_series_days', 'min_duration_minutes', 'max_duration_minutes') then
    perform public.require_feature(p_workspace_id, 'bookingPolicies');
  elsif p_key in ('work_start_minutes', 'half_boundary_minutes', 'work_end_minutes', 'half_day_hours', 'full_day_hours') then
    perform public.require_feature(p_workspace_id, 'workingHours');
  end if;
  if p_key !~ '^[a-z][a-z0-9_]{0,63}$' then$n$);
  if v_def is null then
    raise exception '1403: the set_booking_rule place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- generate_closure_days: taking a year's holidays over; showing them goes on
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.generate_closure_days(uuid, text, integer, boolean)'::regprocedure),
    $p$select\s+coalesce\(\s*array_agg\(\s*distinct\s+i\.period\s*\),\s*'\{\}'\s*\)$p$,
    $n$if p_apply then
    perform public.require_feature(p_workspace_id, 'publicHolidays');
  end if;
  select coalesce(array_agg(distinct i.period), '{}')$n$);
  if v_def is null then
    raise exception '1403: the generate_closure_days place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

select public.set_deskilo_schema_version(1403);
