-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release shares by address as before; what is shared with a business appears in its library as any
-- other configuration)
-- A configuration is shared with a linked business or with the houses of the own organisation, and a business is told
-- which of the configurations it used has a newer version. The link and the membership are read when somebody reads,
-- never kept: a link that ends takes the access with it.

-- ── whom it is shared with ──
create table if not exists public.workspace_template_audiences (
  id uuid primary key default gen_random_uuid(),
  template_id uuid not null references public.workspace_templates(id) on delete cascade,
  target_workspace_id uuid references public.workspaces(id) on delete cascade,
  organisation_id uuid references public.organisations(id) on delete cascade,
  check (num_nonnulls(target_workspace_id, organisation_id) = 1),
  unique (template_id, target_workspace_id),
  unique (template_id, organisation_id)
);
create index if not exists workspace_template_audiences_target on public.workspace_template_audiences (target_workspace_id);
create index if not exists workspace_template_audiences_organisation on public.workspace_template_audiences (organisation_id);
comment on table public.workspace_template_audiences is
  'Whom a configuration is shared with besides the addresses: a linked business, or every house of the own organisation. A row alone opens nothing: holds_template_audience asks for the link or the house at the moment of reading.';
select public.ensure_system_columns('workspace_template_audiences');
-- closed to every client: the functions below are the way in and out
select public.ensure_table_guards('public.workspace_template_audiences', null, null);

-- The real business behind a business: itself, or for a test copy the business it is a copy of. A copy without a real
-- one answers null.
create or replace function public.template_real_business(p_workspace_id uuid)
returns uuid language sql stable security definer set search_path = public as $fn$
  select case when w.pair_id is null or w.environment = 'prod' then w.id
              else (select r.id from public.workspaces r where r.pair_id = w.pair_id and r.environment = 'prod' order by r.id limit 1) end
    from public.workspaces w where w.id = p_workspace_id;
$fn$;
revoke execute on function public.template_real_business(uuid) from public, anon, authenticated;

-- The businesses that hold a confirmed link with [p_workspace_id] now, whichever side asked: as customer or as supplier,
-- through business_links_of. The links of the real business count, never those of a test copy, on either side.
create or replace function public.template_linked_businesses(p_workspace_id uuid)
returns setof uuid language sql stable security definer set search_path = public as $fn$
  with me as (select public.template_real_business(p_workspace_id) as id),
  others as (
    select l.target_id as id from me, unnest(array['customer', 'supplier']) k, public.business_links_of(k, me.id) l where l.state = 'confirmed'
    union
    select l.workspace_id from me join public.billing_party_links l on l.target_workspace_id = me.id where l.state = 'confirmed'
    union
    select l.workspace_id from me join public.party_links l on l.target_workspace_id = me.id
     where l.state = 'confirmed' and l.subject_kind = 'supplier')
  select o.id from others o where public.template_real_business(o.id) = o.id;
$fn$;
revoke execute on function public.template_linked_businesses(uuid) from public, anon, authenticated;

-- Whether the reader has [p_template_id] through a business or an organisation it is shared with: who configures the
-- business, while the link stands; who configures a house of the organisation, while that house and the owner's are in it.
-- Asked by workspace_template_readable only, and only where the owner says 'shared'.
create or replace function public.holds_template_audience(p_template_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (
    select 1 from public.workspace_template_audiences a
      join public.workspace_templates t on t.id = a.template_id
      join public.workspaces o on o.id = t.owner_workspace_id
     where a.template_id = p_template_id
       and case when a.target_workspace_id is not null
             then public.has_permission(a.target_workspace_id, 'manageConfiguration')
                  and a.target_workspace_id in (select public.template_linked_businesses(o.id))
             else o.organisation_id = a.organisation_id
                  and exists (select 1 from public.workspaces w
                               where w.organisation_id = a.organisation_id
                                 and not (w.pair_id is not null and w.environment <> 'prod')
                                 and public.has_permission(w.id, 'manageConfiguration')) end);
$fn$;
revoke execute on function public.holds_template_audience(uuid) from public, anon, authenticated;

-- restates 0199: 2 of 20 lines change
create or replace function public.workspace_template_readable(p_template_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (
    select 1 from public.workspace_templates t
     where t.id = p_template_id
       and auth.uid() is not null
       and (
         t.visibility in ('builtin', 'public')
         or (t.owner_workspace_id is not null
             and public.is_owner_of(t.owner_workspace_id))
         or (t.visibility = 'shared'
             and (public.holds_template_grant(t.id) or public.holds_template_audience(t.id)))
       ));
$fn$;
revoke execute on function public.workspace_template_readable(uuid) from public, anon;
grant execute on function public.workspace_template_readable(uuid) to authenticated;

-- Shares a configuration with a business that holds a confirmed link with the owner's now. Any other business is unknown,
-- whether it exists or not. Given again it changes nothing.
create or replace function public.grant_workspace_template_business(p_template_id uuid, p_workspace_id uuid)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare v_owner uuid; v_id uuid;
begin
  if not public.owns_workspace_template(p_template_id) then
    raise exception 'only the owner of a configuration shares it' using errcode = 'DKN01';
  end if;
  select t.owner_workspace_id into v_owner from public.workspace_templates t where t.id = p_template_id;
  perform public.require_feature(v_owner, 'workspaceLibrary');
  if not exists (select 1 from public.template_linked_businesses(v_owner) l where l = p_workspace_id) then
    raise exception 'unknown business' using errcode = 'DKN02', detail = 'business';
  end if;
  insert into public.workspace_template_audiences (template_id, target_workspace_id) values (p_template_id, p_workspace_id)
  on conflict (template_id, target_workspace_id) do update set target_workspace_id = excluded.target_workspace_id
  returning id into v_id;
  return v_id;
end;
$fn$;
revoke execute on function public.grant_workspace_template_business(uuid, uuid) from public, anon;
grant execute on function public.grant_workspace_template_business(uuid, uuid) to authenticated;

-- Shares a configuration with every house of the organisation the owner's business is in; any other one is unknown.
create or replace function public.grant_workspace_template_organisation(p_template_id uuid, p_organisation_id uuid)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare v_owner uuid; v_id uuid;
begin
  if not public.owns_workspace_template(p_template_id) then
    raise exception 'only the owner of a configuration shares it' using errcode = 'DKN01';
  end if;
  select t.owner_workspace_id into v_owner from public.workspace_templates t where t.id = p_template_id;
  perform public.require_feature(v_owner, 'workspaceLibrary');
  if not exists (select 1 from public.workspaces w where w.id = v_owner and w.organisation_id = p_organisation_id) then
    raise exception 'unknown organisation' using errcode = 'DKN02', detail = 'organisation';
  end if;
  insert into public.workspace_template_audiences (template_id, organisation_id) values (p_template_id, p_organisation_id)
  on conflict (template_id, organisation_id) do update set organisation_id = excluded.organisation_id
  returning id into v_id;
  return v_id;
end;
$fn$;
revoke execute on function public.grant_workspace_template_organisation(uuid, uuid) from public, anon;
grant execute on function public.grant_workspace_template_organisation(uuid, uuid) to authenticated;

-- Takes a business or an organisation off a configuration; also while the library is off. What is gone already stays gone.
create or replace function public.revoke_workspace_template_audience(p_template_id uuid, p_audience_id uuid)
returns void language plpgsql security definer set search_path = public as $fn$
begin
  if not public.owns_workspace_template(p_template_id) then
    raise exception 'only the owner of a configuration withdraws it' using errcode = 'DKN01';
  end if;
  delete from public.workspace_template_audiences where template_id = p_template_id and id = p_audience_id;
end;
$fn$;
revoke execute on function public.revoke_workspace_template_audience(uuid, uuid) from public, anon;
grant execute on function public.revoke_workspace_template_audience(uuid, uuid) to authenticated;

-- What the sheet that shares a configuration shows its owner: whom it was given to and whether that holds now, and the
-- linked businesses and the organisation that are left to choose. Names only, nothing else about the other business.
create or replace function public.workspace_template_audiences_v1(p_template_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare v_owner uuid; v_linked uuid[];
begin
  if not public.owns_workspace_template(p_template_id) then
    raise exception 'only the owner of a configuration sees who it is shared with' using errcode = 'DKN01';
  end if;
  select t.owner_workspace_id into v_owner from public.workspace_templates t where t.id = p_template_id;
  v_linked := array(select public.template_linked_businesses(v_owner));
  return jsonb_build_object(
    'given', coalesce((
      select jsonb_agg(jsonb_build_object('id', a.id, 'kind', case when a.organisation_id is null then 'business' else 'organisation' end,
               'name', coalesce(w.name, o.name),
               'holds', case when a.organisation_id is null then a.target_workspace_id = any (v_linked)
                             else exists (select 1 from public.workspaces h where h.id = v_owner and h.organisation_id = a.organisation_id) end)
             order by a.organisation_id is null, lower(coalesce(w.name, o.name)), a.id)
        from public.workspace_template_audiences a
        left join public.workspaces w on w.id = a.target_workspace_id
        left join public.organisations o on o.id = a.organisation_id
       where a.template_id = p_template_id), '[]'::jsonb),
    'businesses', coalesce((
      select jsonb_agg(jsonb_build_object('id', w.id, 'name', w.name) order by lower(w.name), w.id)
        from public.workspaces w
       where w.id = any (v_linked)
         and not exists (select 1 from public.workspace_template_audiences a where a.template_id = p_template_id and a.target_workspace_id = w.id)), '[]'::jsonb),
    'organisation', (
      select jsonb_build_object('id', o.id, 'name', o.name)
        from public.workspaces w join public.organisations o on o.id = w.organisation_id
       where w.id = v_owner
         and not exists (select 1 from public.workspace_template_audiences a where a.template_id = p_template_id and a.organisation_id = o.id)));
end;
$fn$;
revoke execute on function public.workspace_template_audiences_v1(uuid) from public, anon;
grant execute on function public.workspace_template_audiences_v1(uuid) to authenticated;

-- ── a newer version is there ──
-- The configurations [p_workspace_id] used whose version now is higher than the one it used last, by name in the language
-- of the business. One the reader may no longer read is left out. It changes nothing and tells nobody.
create or replace function public.newer_workspace_templates_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only someone who configures this workspace sees the versions it uses' using errcode = 'DKN01';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('template_id', q.id, 'name', q.name, 'used_version', q.used, 'version', q.version)
                     order by lower(q.name), q.id)
      from (select t.id, t.template_version as version, u.template_version as used,
                   (public.workspace_template_read(t.id, p_workspace_id)).name as name
              from (select distinct on (a.template_id) a.template_id, a.template_version
                      from public.workspace_template_applications a
                     where a.workspace_id = p_workspace_id and a.template_id is not null
                     order by a.template_id, a.applied_at desc, a.template_version desc) u
              join public.workspace_templates t on t.id = u.template_id and t.template_version > u.template_version
             where public.workspace_template_readable(t.id)) q), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.newer_workspace_templates_v1(uuid) from public, anon;
grant execute on function public.newer_workspace_templates_v1(uuid) to authenticated;

-- ── what was changed here ──
-- Whether [p_here] no longer says what [p_set] wrote. An object is compared setting by setting, so that a setting the
-- configuration never named does not count as a change of this business.
create or replace function public.configuration_value_changed(p_set jsonb, p_here jsonb)
returns boolean language sql immutable set search_path = public as $fn$
  select case when jsonb_typeof(p_set) = 'object' and jsonb_typeof(p_here) = 'object'
    then exists (select 1 from jsonb_each(p_set) e
                  where nullif(e.value, 'null'::jsonb) is distinct from nullif(p_here -> e.key, 'null'::jsonb))
    else nullif(p_set, 'null'::jsonb) is distinct from nullif(p_here, 'null'::jsonb) end;
$fn$;
revoke execute on function public.configuration_value_changed(jsonb, jsonb) from public, anon, authenticated;

-- The rows of [p_tables] that an earlier configuration brought and this business changed, put away or deleted since, as
-- 'entity|title' with the title the change set gives them. The key of the row finds it under whatever name it has now.
create or replace function public.configuration_rows_changed_here(p_workspace_id uuid, p_tables jsonb)
returns text[] language plpgsql stable security definer set search_path = public as $fn$
declare
  v_o record; v_out text[] := '{}'; v_id uuid; v_row jsonb; v_local jsonb; v_missing jsonb; v_gone text;
begin
  for v_o in
    select s.value as spec, e.value as data, o.applied
      from jsonb_array_elements(public.configuration_row_spec()) s
      cross join lateral jsonb_array_elements(case when jsonb_typeof(p_tables -> (s.value->>'table')) = 'array'
                                                   then p_tables -> (s.value->>'table') else '[]'::jsonb end) e
      join public.configuration_row_origins o on o.workspace_id = p_workspace_id and o.row_table = s.value->>'table'
                                             and o.row_key = e.value->>'row_key' and o.brought
  loop
    v_id := public.configuration_row_find(p_workspace_id, v_o.spec->>'table', v_o.data->>'row_key');
    if v_id is not null then
      execute format('select to_jsonb(t) from public.%I t where t.id = $1', v_o.spec->>'table') into v_row using v_id;
      v_gone := v_row ->> (v_o.spec->>'gone');
      v_local := public.configuration_row_local(p_workspace_id, v_o.spec->>'table', v_id);
      v_missing := public.configuration_row_here(p_workspace_id, v_o.spec->>'table', v_o.data) -> 'missing';
      -- what could not arrive (a price in another currency) and the offer it keeps closed are open work, not a change
      continue when coalesce(v_gone, 'false') = 'false' and not public.configuration_value_changed(
        case when jsonb_array_length(coalesce(v_missing, '[]'::jsonb)) = 0 then v_o.applied
             else v_o.applied - array(select jsonb_array_elements_text(v_missing)) - 'active' - coalesce(v_o.spec->>'price', '') end, v_local);
    end if;
    v_out := v_out || ((v_o.spec->>'entity') || '|' || coalesce(nullif(v_o.data->>(v_o.spec->>'name'), ''), v_o.data->>'code',
      public.configuration_row_title(p_workspace_id, v_o.spec, v_o.data, p_tables), ''));
  end loop;
  return v_out;
end;
$fn$;
revoke execute on function public.configuration_rows_changed_here(uuid, jsonb) from public, anon, authenticated;

-- The places of [p_plan] that stand where an earlier configuration put a place this business renamed or removed, and that
-- the configuration names differently now: a plan knows its places only by name, so the position says which one it is.
-- [p_set] is what was set so far, by 'floor_plan|key'.
create or replace function public.configuration_places_changed_here(p_workspace_id uuid, p_plan jsonb, p_set jsonb)
returns text[] language sql stable security definer set search_path = public as $fn$
  with now_there as (select r.key, r.data from public.floor_plan_rows(p_plan) r where r.key !~ '^I:'),
  here as (select r.key from public.floor_plan_rows(public.export_entities(p_workspace_id, array['floor_plan']) -> 'tables' -> 'floor_plan') r),
  lost as (select substr(e.key, 12) as key, e.value as data from jsonb_each(p_set) e
            where e.key like 'floor\_plan|%' and e.key !~ '^floor_plan[|]I:'
              and not exists (select 1 from here h where h.key = substr(e.key, 12))
              and not exists (select 1 from now_there n where n.key = substr(e.key, 12))),
  moved as (
    select n.key from now_there n join lost l on left(l.key, 2) = left(n.key, 2)
       -- a level has no position: it is the same one where all but its name is the same
       and case when n.key like 'L:%' then l.data - 'name' - 'background' = n.data - 'name' - 'background'
                else regexp_replace(l.key, '/[^/]*$', '') = regexp_replace(n.key, '/[^/]*$', '')
                     and l.data->'x' = n.data->'x' and l.data->'y' = n.data->'y' end
     where not (p_set ? ('floor_plan|' || n.key)) and not exists (select 1 from here h where h.key = n.key))
  select coalesce(array_agg(distinct 'floor_plan|' || n.key), '{}') from now_there n join moved m
    on n.key = m.key or starts_with(substr(n.key, 3), substr(m.key, 3) || '/');
$fn$;
revoke execute on function public.configuration_places_changed_here(uuid, jsonb, jsonb) from public, anon, authenticated;

-- restates 0232: 17 of 54 lines change
-- Marks in [p_groups] what this business changed since a configuration set it: compared with everything its applications
-- of [p_template] ever set, not only with the last one, which says nothing of what was already in place by then.
create or replace function public.template_customizations(p_workspace_id uuid, p_template public.workspace_templates, p_groups jsonb)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_set jsonb;
  v_changed text[];
  v_group jsonb;
  v_item jsonb;
  v_items jsonb;
  v_out jsonb := '[]'::jsonb;
  v_any boolean;
  v_key text;
begin
  -- What the applications set: entity + key → after, the later one last. What stayed out was never set.
  select jsonb_object_agg((i.value->>'entity') || '|' || coalesce(i.value->>'key', ''), i.value->'after'
                          order by a.applied_at, a.template_version, a.id)
    into v_set
    from public.workspace_template_applications a
    cross join lateral jsonb_array_elements(a.change_set) g
    cross join lateral jsonb_array_elements(coalesce(g.value->'items', '[]'::jsonb)) i
   where a.workspace_id = p_workspace_id
     and (a.template_id = p_template.id or a.template_key = p_template.key)
     and jsonb_typeof(a.change_set) = 'array'
     and coalesce(i.value->>'reason', '') not in ('clash', 'unlinked', 'currency', 'changed_here')
     and not exists (select 1 from jsonb_path_query(a.result, 'lax $.refused[*] ? (@.code == "feature")') r where r->>'entity' = i.value->>'entity');
  if v_set is null then
    return p_groups;
  end if;
  v_changed := public.configuration_rows_changed_here(p_workspace_id, p_template.configuration->'tables');
  if jsonb_path_exists(p_groups, '$[*].items[*] ? (@.entity == "floor_plan" && @.op == "add")') then
    v_changed := v_changed || public.configuration_places_changed_here(p_workspace_id, public.strip_template_plan(p_template.floor_plan), v_set);
  end if;

  for v_group in select value from jsonb_array_elements(p_groups) loop
    v_items := '[]'::jsonb;
    v_any := false;
    for v_item in select value from jsonb_array_elements(coalesce(v_group->'items', '[]'::jsonb)) loop
      v_key := (v_item->>'entity') || '|' || coalesce(v_item->>'key', '');
      if v_key = any (v_changed) or v_item->>'reason' = 'changed_here'
         or v_set ? v_key and public.configuration_value_changed(v_set->v_key, v_item->'before') then
        v_item := v_item || jsonb_build_object('customized', true);
        v_any := true;
      end if;
      v_items := v_items || v_item;
    end loop;
    v_out := v_out || (v_group || jsonb_build_object('items', v_items, 'customized', v_any));
  end loop;
  return v_out;
end;
$fn$;
revoke execute on function public.template_customizations(uuid, public.workspace_templates, jsonb) from public, anon, authenticated;

select public.set_deskilo_schema_version(1479);
