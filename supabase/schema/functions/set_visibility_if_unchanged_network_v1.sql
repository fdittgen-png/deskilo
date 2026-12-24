-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_visibility_if_unchanged_network_v1(p_field text, p_audience text, p_workspace_refs text[], p_expected jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_audiences constant text[] := array['nobody', 'my_spaces', 'chosen_spaces', 'signed_in'];
  v_expected_refs text[];
  v_expected jsonb;
  v_current jsonb;
  v_refs text[];
begin
  perform public.mcp_require_native();
  v_me := auth.uid();
  if p_field is null or p_field not in
     ('identity', 'about', 'contact_channels', 'presence', 'reachability', 'busy_times') then
    raise exception 'unknown field' using errcode = '22023';
  end if;
  if p_audience is null or not (p_audience = any (v_audiences)) then
    raise exception 'unknown audience' using errcode = '22023';
  end if;
  if p_field in ('contact_channels', 'presence') and p_audience = 'signed_in' then
    raise exception 'this field never goes beyond your spaces' using errcode = '22023';
  end if;
  if p_field = 'busy_times' and p_audience in ('my_spaces', 'signed_in') then
    raise exception 'this part opens to chosen spaces only' using errcode = '22023';
  end if;

  -- The expected field: exactly {audience, workspace_refs}, well formed.
  if jsonb_typeof(p_expected) is distinct from 'object' then
    raise exception 'malformed expected visibility' using errcode = '22023';
  end if;
  if (select count(*) from jsonb_object_keys(p_expected)) <> 2
     or not (p_expected ? 'audience') or not (p_expected ? 'workspace_refs') then
    raise exception 'malformed expected visibility' using errcode = '22023';
  end if;
  if jsonb_typeof(p_expected->'audience') is distinct from 'string'
     or jsonb_typeof(p_expected->'workspace_refs') is distinct from 'array' then
    raise exception 'malformed expected visibility' using errcode = '22023';
  end if;
  if not ((p_expected->>'audience') = any (v_audiences))
     or jsonb_array_length(p_expected->'workspace_refs') > 200
     or exists (select 1 from jsonb_array_elements(p_expected->'workspace_refs') e
                 where jsonb_typeof(e) <> 'string') then
    raise exception 'malformed expected visibility' using errcode = '22023';
  end if;
  v_expected_refs := array(select distinct r collate "C"
                             from jsonb_array_elements_text(p_expected->'workspace_refs') r
                            order by 1);
  if exists (select 1 from unnest(v_expected_refs) r
              where not coalesce(public.workspace_network_ref_valid(r), false))
     or ((p_expected->>'audience') <> 'chosen_spaces' and cardinality(v_expected_refs) > 0) then
    raise exception 'malformed expected visibility' using errcode = '22023';
  end if;
  v_expected := jsonb_build_object('audience', p_expected->>'audience',
                                   'workspace_refs', to_jsonb(v_expected_refs));

  -- The intended chosen spaces: qualified references only, at least one.
  if p_audience = 'chosen_spaces' then
    if exists (select 1 from unnest(p_workspace_refs) r
                where r is null or not coalesce(public.workspace_network_ref_valid(r), false)) then
      raise exception 'malformed workspace reference' using errcode = '22023';
    end if;
    v_refs := array(select distinct r collate "C" from unnest(p_workspace_refs) r order by 1);
    if coalesce(cardinality(v_refs), 0) = 0 then
      raise exception 'choose at least one space' using errcode = '22023';
    end if;
    if cardinality(v_refs) > 200 then
      raise exception 'choose at most 200 spaces' using errcode = '22023';
    end if;
  elsif coalesce(cardinality(p_workspace_refs), 0) > 0 then
    raise exception 'spaces are chosen only with chosen spaces' using errcode = '22023';
  end if;

  perform public.account_visibility_lock(v_me);
  v_current := public.account_visibility_saved_field(v_me, p_field);
  if v_current is distinct from v_expected then
    raise exception 'visibility_conflict' using errcode = 'PT409', detail = v_current::text;
  end if;
  if p_audience = 'chosen_spaces' and exists (
       select 1 from unnest(v_refs) r
        where not ((v_current->>'audience') = 'chosen_spaces' and (v_current->'workspace_refs') ? r)
          and not public.account_space_eligible(v_me, r)) then
    raise exception 'choose spaces you belong to';
  end if;
  perform public.write_account_audience_refs(v_me, p_field, p_audience, v_refs);
  return jsonb_build_object('schema_version', 1,
                            'visibility', public.my_visibility_network_v1());
end;
$function$
