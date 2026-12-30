-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_personal_message_directory_v1(p_section text, p_workspace_network_id text DEFAULT NULL::text, p_after_key text DEFAULT NULL::text, p_query text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c_ref constant text := '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  c_uuid constant text := '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  v_me uuid;
  v_size int;
  v_longest int;
  v_query text := public.fold_for_search(btrim(coalesce(p_query, '')));
  v_like text;
  v_fresh boolean;
  v_status text := 'ready';
  v_rows jsonb;
  v_more boolean;
  v_key text;
begin
  perform public.mcp_require_native();
  v_me := auth.uid();
  if p_section is null or p_section not in ('workspaces', 'people', 'groups') then
    raise exception 'the section is workspaces, people or groups' using errcode = 'DKN02';
  end if;
  if (p_section = 'people') <> (p_workspace_network_id is not null) then
    raise exception 'people take one workspace reference, the other sections none'
      using errcode = 'DKN02';
  end if;
  if p_workspace_network_id is not null and p_workspace_network_id !~ c_ref then
    raise exception 'a workspace reference is installation:workspace' using errcode = 'DKN02';
  end if;
  if p_after_key is not null
     and p_after_key !~ (case when p_section = 'workspaces' then c_ref else c_uuid end) then
    raise exception 'the cursor does not belong to this section' using errcode = 'DKN02';
  end if;
  -- Resolved once, before the rows: a missing registry row raises here.
  v_size := (public.setting_value(null::uuid, 'personal.message_directory_page_size') #>> '{}')::int;
  v_longest := (public.setting_value(null::uuid, 'personal.message_directory_query_length') #>> '{}')::int;
  if length(btrim(coalesce(p_query, ''))) > v_longest then
    raise exception 'the search is longer than % characters', v_longest using errcode = 'DKN02';
  end if;
  v_like := '%' || replace(replace(replace(v_query, '\', '\\'), '%', '\%'), '_', '\_') || '%';

  if p_section = 'workspaces' then
    v_key := 'network_id';
    select coalesce(jsonb_agg(jsonb_build_object(
             'network_id', x.network_id,
             'installation_id', split_part(x.network_id, ':', 1),
             'workspace_id', split_part(x.network_id, ':', 2),
             'permitted_name', x.permitted_name,
             'environment', x.environment) order by x.network_id collate "C"), '[]'::jsonb)
      into v_rows
      from (select r.network_id, r.permitted_name, r.environment
              from public.personal_directory_relationships(v_me) r
             where r.fresh
               -- the test side of a business whose live side I share: the same people, listed once
               and not r.live_side_listed
               and (p_after_key is null or r.network_id collate "C" > p_after_key collate "C")
               and (v_query = '' or public.fold_for_search(coalesce(r.permitted_name, '')) like v_like escape '\')
             order by r.network_id collate "C"
             limit v_size + 1) x;
    select case when count(*) filter (where not r.fresh) = 0 then 'ready'
                when count(*) filter (where r.fresh) > 0 then 'partial'
                else 'unavailable' end
      into v_status
      from public.personal_directory_relationships(v_me) r;
  elsif p_section = 'people' then
    v_key := 'person_id';
    select bool_or(r.fresh) into v_fresh
      from public.personal_directory_relationships(v_me) r
     where r.network_id = p_workspace_network_id;
    if v_fresh is null then
      raise exception 'not a workspace of yours' using errcode = 'DKN01';
    end if;
    if not v_fresh then
      v_status := 'unavailable';
      v_rows := '[]'::jsonb;
    else
      select coalesce(jsonb_agg(jsonb_build_object(
               'person_id', y.id,
               'personal_home_id', public.installation_id(),
               'context_workspace_ref', p_workspace_network_id,
               'view', y.v - 'user_id') order by y.id), '[]'::jsonb)
        into v_rows
        from (select x.id, x.v
                from (select c.id, public.visible_account(c.id) as v
                        from (select m.user_id as id
                                from public.members m
                                join public.workspaces w on w.id = m.workspace_id
                               where w.network_id = p_workspace_network_id
                                 and m.status = 'active' and m.user_id is not null
                                 and public.feature_effective(w.id, 'membersDirectory')
                              union
                              select f.user_id
                                from public.membership_facts f
                               where f.network_id = p_workspace_network_id and f.status = 'active' and f.members_directory
                                 and public.membership_fact_in_force(f.user_id, f.network_id,
                                                                     array['active'])) c
                       where c.id <> v_me
                         and (p_after_key is null or c.id > p_after_key::uuid)) x
               where (x.v->>'can_message')::boolean
                 and (v_query = ''
                      or public.fold_for_search(coalesce(x.v->'identity'->>'name', '')) like v_like escape '\')
               order by x.id
               limit v_size + 1) y;
    end if;
  else
    v_key := 'group_id';
    select coalesce(jsonb_agg(jsonb_build_object(
             'group_id', x.id,
             'title', x.title,
             'announce_only', x.announce_only,
             'can_write', x.can_write) order by x.id), '[]'::jsonb)
      into v_rows
      from (select g.id, g.title, g.announce_only, (not g.announce_only or gm.is_admin) as can_write
              from public.account_groups g
              join public.account_group_members gm
                on gm.group_id = g.id and gm.user_id = v_me and gm.left_at is null
             where (p_after_key is null or g.id > p_after_key::uuid)
               and (v_query = '' or public.fold_for_search(g.title) like v_like escape '\')
             order by g.id
             limit v_size + 1) x;
  end if;

  v_more := jsonb_array_length(v_rows) > v_size;
  if v_more then
    v_rows := v_rows - v_size;
  end if;
  return jsonb_build_object(
    'schema_version', 1,
    'section', p_section,
    'items', v_rows,
    'next_key', case when v_more then v_rows->(v_size - 1)->>v_key end,
    'has_more', v_more,
    'relationship_status', v_status);
end;
$function$
