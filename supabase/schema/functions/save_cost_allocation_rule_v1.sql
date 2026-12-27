-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_cost_allocation_rule_v1(p_workspace_id uuid, p_rule_id uuid, p_expected_revision integer, p_rule jsonb, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_done public.bi_cost_allocation_rules;
  v_latest int;
  v_line uuid := nullif(p_rule ->> 'purchase_line_id', '')::uuid;
  v_category text := btrim(coalesce(p_rule ->> 'category', ''));
  v_retired boolean := coalesce((p_rule ->> 'retired')::boolean, false);
  v_weights jsonb := coalesce(p_rule -> 'weights', '[]'::jsonb);
  v_w jsonb;
  v_seen text[] := '{}';
  v_key text;
  v_row public.bi_cost_allocation_rules;
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'not allowed to change the cost allocation' using errcode = '42501';
  end if;
  select mem.id into v_me from public.members mem
   where mem.workspace_id = p_workspace_id and mem.user_id = auth.uid() and mem.status = 'active';
  if v_me is null then raise exception 'not an active member' using errcode = '42501'; end if;
  if not public.feature_effective(p_workspace_id, 'purchaseAnalytics') then
    raise exception 'the purchase figures are not enabled for this workspace' using errcode = '42501';
  end if;
  if not (public.has_permission(p_workspace_id, 'manageBilling')
          and public.has_permission(p_workspace_id, 'viewAnalytics')) then
    raise exception 'you may not change the cost allocation' using errcode = '42501';
  end if;
  if p_request_id is null or p_rule is null or jsonb_typeof(p_rule) <> 'object' then
    raise exception 'a rule and a request id are required' using errcode = '22023';
  end if;

  select * into v_done from public.bi_cost_allocation_rules
   where workspace_id = p_workspace_id and request_id = p_request_id;
  if found then return public.cost_allocation_rule_json(v_done); end if;
  perform pg_advisory_xact_lock(hashtext('cost_allocation:' || p_workspace_id::text));

  if p_rule_id is null then
    if coalesce(p_expected_revision, 0) <> 0 then
      raise exception 'a new rule has no revision yet' using errcode = '40001';
    end if;
    v_latest := 0;
  else
    select max(revision) into v_latest from public.bi_cost_allocation_rules
     where workspace_id = p_workspace_id and rule_id = p_rule_id;
    if v_latest is null then raise exception 'unknown allocation rule' using errcode = '22023'; end if;
    if v_latest <> coalesce(p_expected_revision, -1) then
      raise exception 'the rule changed meanwhile: reload it' using errcode = '40001';
    end if;
  end if;

  if (v_line is null) = (v_category = '') then
    raise exception 'a rule scopes one purchase line or one category' using errcode = '22023';
  end if;
  if v_line is not null and not exists (
       select 1 from public.purchase_lines l
        where l.id = v_line and l.workspace_id = p_workspace_id and l.recognition_kind = 'operating') then
    raise exception 'the line is not an operating line of this workspace' using errcode = '22023';
  end if;
  if jsonb_typeof(v_weights) <> 'array' or jsonb_array_length(v_weights) > 100
     or (not v_retired and jsonb_array_length(v_weights) = 0) then
    raise exception 'a rule names between 1 and 100 resources' using errcode = '22023';
  end if;
  for v_w in select * from jsonb_array_elements(v_weights) loop
    if jsonb_typeof(v_w) <> 'object'
       or coalesce(v_w ->> 'resource_kind', '') not in ('site', 'level', 'office', 'desk', 'seat')
       or coalesce(v_w ->> 'weight', '') !~ '^[0-9]{1,7}$' then
      raise exception 'a weight names a site, level, office, desk or seat and a whole number from 0'
        using errcode = '22023';
    end if;
    v_key := (v_w ->> 'resource_kind') || ':' || (v_w ->> 'resource_id');
    if v_key = any(v_seen) then raise exception 'a resource is named twice' using errcode = '22023'; end if;
    v_seen := v_seen || v_key;
    if not exists (
         select 1 from public.sites x where v_w ->> 'resource_kind' = 'site'
            and x.id::text = v_w ->> 'resource_id' and x.workspace_id = p_workspace_id
         union all
         select 1 from public.levels x where v_w ->> 'resource_kind' = 'level'
            and x.id::text = v_w ->> 'resource_id' and x.workspace_id = p_workspace_id
         union all
         select 1 from public.offices x where v_w ->> 'resource_kind' = 'office'
            and x.id::text = v_w ->> 'resource_id' and x.workspace_id = p_workspace_id
         union all
         select 1 from public.desks x where v_w ->> 'resource_kind' = 'desk'
            and x.id::text = v_w ->> 'resource_id' and x.workspace_id = p_workspace_id
         union all
         select 1 from public.seats x where v_w ->> 'resource_kind' = 'seat'
            and x.id::text = v_w ->> 'resource_id' and x.workspace_id = p_workspace_id) then
      raise exception 'unknown resource %', v_key using errcode = '22023';
    end if;
  end loop;

  insert into public.bi_cost_allocation_rules
    (workspace_id, rule_id, revision, category, purchase_line_id, effective_from, effective_to,
     basis, weights, retired, author_member_id, request_id)
  values (p_workspace_id, coalesce(p_rule_id, gen_random_uuid()), v_latest + 1, v_category, v_line,
          (p_rule ->> 'effective_from')::date, nullif(p_rule ->> 'effective_to', '')::date,
          coalesce(p_rule ->> 'basis', ''),
          (select coalesce(jsonb_agg(jsonb_build_object(
              'resource_kind', e ->> 'resource_kind', 'resource_id', e ->> 'resource_id',
              'weight', (e ->> 'weight')::int)
              order by e ->> 'resource_kind', e ->> 'resource_id'), '[]'::jsonb)
             from jsonb_array_elements(v_weights) e),
          v_retired, v_me, p_request_id)
  returning * into v_row;
  return public.cost_allocation_rule_json(v_row);
end;
$function$
