-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.people_tell_apart_v1(p_workspace uuid, p_kind text, p_id uuid, p_others jsonb, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text := md5(coalesce(p_workspace::text, '') || '|' || coalesce(p_kind, '') || '|' || coalesce(p_id::text, '') || '|'
                       || coalesce(p_others::text, ''));
  v_done jsonb;
  -- a customer, a client and somebody who left are rows of the members
  v_members constant text[] := array['member', 'customer', 'client', 'former_member'];
  v_kind text := case when p_kind = any (v_members) then 'member' else p_kind end;
  v_other jsonb;
  v_other_kind text;
  v_other_id uuid;
begin
  perform public.same_person_guard(p_workspace);
  v_done := public.request_begin(p_workspace, p_request_id, 'people_tell_apart', v_digest);
  if v_done is not null then return v_done || jsonb_build_object('replayed', true); end if;
  if jsonb_typeof(p_others) is distinct from 'array' then
    raise exception 'the records told apart are a list' using errcode = 'DKQ06', detail = 'others';
  end if;
  if jsonb_array_length(p_others) not between 1 and public.same_person_hit_limit() then
    raise exception 'one answer tells apart the records it was asked about' using errcode = 'DKQ06', detail = 'others';
  end if;
  if public.person_record_readable(p_workspace, v_kind, p_id) is not true then
    raise exception 'unknown record' using errcode = 'DKQ06', detail = 'record_id';
  end if;
  for v_other in select value from jsonb_array_elements(p_others) loop
    v_other_kind := case when v_other ->> 'kind' = any (v_members) then 'member' else v_other ->> 'kind' end;
    v_other_id := case when pg_input_is_valid(coalesce(v_other ->> 'id', ''), 'uuid') then (v_other ->> 'id')::uuid end;
    if v_other_id = p_id or public.person_record_readable(p_workspace, v_other_kind, v_other_id) is not true then
      raise exception 'unknown record' using errcode = 'DKQ06', detail = 'others';
    end if;
    insert into public.people_told_apart (workspace_id, one_kind, one_id, other_kind, other_id)
    values (p_workspace, case when p_id < v_other_id then v_kind else v_other_kind end, least(p_id, v_other_id),
            case when p_id < v_other_id then v_other_kind else v_kind end, greatest(p_id, v_other_id))
    on conflict (workspace_id, one_id, other_id) do nothing;
  end loop;
  return public.request_finish(p_workspace, p_request_id, 'people_tell_apart', v_digest,
                               jsonb_build_object('id', p_id, 'told_apart', jsonb_array_length(p_others)));
end;
$function$
