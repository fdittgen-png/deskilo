-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release fills in the whole form and then reads its general sentence when the server takes no new business;
-- nothing else changes for it)
--
-- A server takes a set number of businesses, and its operator sees how full it is.
--   instance.max_businesses, instance.new_businesses   two settings of the installation: how many, and open or closed.
--   workspaces_room_here            before a business is written: refuses a signed-in person (DKR05, full or closed) and tells
--                                   the operators at 80 percent and when the server is full.
--   workspace_creation_open_v1      open, full or closed, for whoever is about to create a business; no number.
--   instance_capacity_v1            the figures for the operator: no business is named.
--   instance_capacity_set_v1        the operator changes the number and opens or closes the server, with the second factor.
-- A business and its test copy count as one, and the second of a pair always passes. What is there is never touched: a number
-- below it only stops new businesses.

-- ── settings ─────────────────────────────────────────────────────────────────
-- not editable among the other settings: those ask for no second factor
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('instance.max_businesses', 'int', '50'::jsonb, 1, 500, '', 'diagnostics', array['platform'], 'workspaceSettings', null, false, null, 'how many businesses one server holds, measured on 28 Dec 2026 (docs/domain/PERFORMANCE.md)', 'How many businesses this server takes; a business and its test copy count as one. A lower number than what is there only stops new ones. Changed by the installation''s operator with the second factor, on the Diagnostics page.'),
('instance.new_businesses', 'enum', '"open"'::jsonb, null, null, '', 'diagnostics', array['platform'], 'workspaceSettings', null, false, '["open","closed"]'::jsonb, 'how many businesses one server holds, measured on 28 Dec 2026 (docs/domain/PERFORMANCE.md)', 'Whether this server takes new businesses: open = until it is full, closed = none. What is there goes on. Changed by the installation''s operator with the second factor, on the Diagnostics page.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── the count ────────────────────────────────────────────────────────────────
-- How many businesses the server holds, a business and its test copy as one.
create function public.instance_business_count()
returns integer language sql stable security definer set search_path = public as $fn$
  select count(distinct coalesce(w.pair_id, w.id))::integer from public.workspaces w
$fn$;
revoke execute on function public.instance_business_count() from public, anon, authenticated;

-- a server that holds more than forty today keeps room for ten more: nothing stops working with the update
do $do$
declare
  v_there integer := public.instance_business_count();
begin
  if v_there > 40 then
    perform public.store_setting(null, 'instance.max_businesses', to_jsonb(least(v_there + 10, 500)),
      'This server already held ' || v_there || ' businesses when the number was introduced.', null);
  end if;
end $do$;

-- ── the refusal and the notice ───────────────────────────────────────────────
-- Before a business is written: whether the server takes it. Nobody signed in (a restore, a job of the server) is not refused.
create function public.workspaces_room_here()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_limit integer;
  v_businesses integer;
begin
  if new.pair_id is not null and exists (select 1 from public.workspaces w where w.pair_id = new.pair_id) then
    return new;
  end if;
  -- the lock comes before the count: of two creations at once, the second counts the first
  perform pg_advisory_xact_lock(hashtextextended('instance.max_businesses', 0));
  v_limit := (public.setting_value(null, 'instance.max_businesses') #>> '{}')::integer;
  v_businesses := public.instance_business_count() + 1;
  if auth.uid() is not null then
    if public.setting_value(null, 'instance.new_businesses') = '"closed"'::jsonb then
      perform public.refuse('DKR05', jsonb_build_object('reason', 'closed'), 'this server takes no new businesses');
    elsif v_businesses > v_limit then
      perform public.refuse('DKR05', jsonb_build_object('reason', 'full'), 'this server is full');
    end if;
  end if;
  if v_businesses >= v_limit or v_businesses * 100 >= v_limit * 80 then
    -- a notice that cannot be written never costs somebody the business
    begin
      perform public.instance_notify_operators(
        case when v_businesses >= v_limit then 'instance_businesses_full' else 'instance_businesses_nearly_full' end,
        -- one notice per operator and subject: the number in it lets a changed limit tell again
        format(case when v_businesses >= v_limit then '%s businesses: full' else '%s businesses: 80 percent' end, v_limit),
        jsonb_build_object('businesses', v_businesses, 'limit', v_limit));
    exception when others then
      raise warning 'the operators were not told how full the server is: %', sqlerrm;
    end;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.workspaces_room_here() from public, anon, authenticated;
create trigger workspaces_room_here
  before insert on public.workspaces
  for each row execute function public.workspaces_room_here();

-- ── who asks ─────────────────────────────────────────────────────────────────
-- Whether the server takes a new business, for a person about to create one: open, full or closed.
create function public.workspace_creation_open_v1()
returns text language plpgsql stable security definer set search_path = public as $fn$
begin
  if auth.uid() is null then
    raise exception 'not authenticated' using errcode = 'DKN01';
  end if;
  return case
    when public.setting_value(null, 'instance.new_businesses') = '"closed"'::jsonb then 'closed'
    when public.instance_business_count() >= (public.setting_value(null, 'instance.max_businesses') #>> '{}')::integer then 'full'
    else 'open'
  end;
end;
$fn$;
revoke execute on function public.workspace_creation_open_v1() from public, anon;
grant execute on function public.workspace_creation_open_v1() to authenticated;

-- How full the server is, for its operator: numbers and the names of tables, nothing of a business.
create function public.instance_capacity_v1()
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.instance_operator_require(false);
  return jsonb_build_object(
    'businesses', public.instance_business_count(),
    'limit', (public.setting_value(null, 'instance.max_businesses') #>> '{}')::integer,
    'limit_min', (select d.min_value::integer from public.setting_definitions d where d.key = 'instance.max_businesses'),
    'limit_max', (select d.max_value::integer from public.setting_definitions d where d.key = 'instance.max_businesses'),
    'new_businesses', public.setting_value(null, 'instance.new_businesses') #>> '{}',
    'database_bytes', pg_database_size(current_database()),
    'people', (select count(*) from auth.users u where u.deleted_at is null and not coalesce(u.is_anonymous, false)),
    'tables', (select jsonb_agg(jsonb_build_object('name', t.name, 'bytes', t.bytes) order by t.bytes desc, t.name)
                 from (select c.relname as name, pg_total_relation_size(c.oid) as bytes
                         from pg_class c
                        where c.relnamespace = 'public'::regnamespace and c.relkind = 'r'
                        order by pg_total_relation_size(c.oid) desc, c.relname
                        limit 10) t));
end;
$fn$;
revoke execute on function public.instance_capacity_v1() from public, anon;
grant execute on function public.instance_capacity_v1() to authenticated;

-- The operator says how many businesses the server takes and whether it takes new ones; answers with the figures as they are then.
create function public.instance_capacity_set_v1(p_limit integer, p_new_businesses text)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_set record;
  v_problem text;
begin
  perform public.instance_operator_require(true);
  for v_set in
    select d.*, x.value, x.reason
      from (values (1, 'instance.max_businesses', to_jsonb(p_limit), 'limit'),
                   (2, 'instance.new_businesses', to_jsonb(p_new_businesses), 'new_businesses')) x(place, key, value, reason)
      join public.setting_definitions d on d.key = x.key
     order by x.place
  loop
    v_problem := public.setting_value_problem(v_set.type, v_set.value, v_set.min_value, v_set.max_value, v_set.floor_value, v_set.choices);
    if v_problem is not null then
      perform public.refuse('DKS02', jsonb_build_object('reason', v_set.reason), v_set.key || ': ' || v_problem);
    end if;
    if public.store_setting(null, v_set.key, v_set.value, '', auth.uid()) then
      insert into public.database_authority_audit (installation_id, action, actor, detail)
      values (public.installation_id(), 'setting_set', 'instance_operator:' || auth.uid(),
              jsonb_build_object('key', v_set.key, 'workspace_id', null, 'value', v_set.value));
    end if;
  end loop;
  return public.instance_capacity_v1();
end;
$fn$;
revoke execute on function public.instance_capacity_set_v1(integer, text) from public, anon;
grant execute on function public.instance_capacity_set_v1(integer, text) to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1487);
