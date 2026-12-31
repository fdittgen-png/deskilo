-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_quota_extension(p_workspace_id uuid, p_period text, p_half_days integer, p_request_id uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_done jsonb;
  v_id uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = 'DKN01'; end if;
  select * into v_member from public.members
    where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_member.id is null then raise exception 'not an active member' using errcode = 'DKN01'; end if;
  if p_request_id is not null then
    v_done := public.command_request_begin(p_workspace_id, p_request_id, 'request_quota_extension',
      md5(jsonb_build_array(auth.uid(), p_period, p_half_days)::text));
    if v_done is not null then return (v_done ->> 'id')::uuid; end if;
  end if;
  if p_period is null or p_period !~ '^\d{4}-(0[1-9]|1[0-2])$' then
    raise exception 'period must be YYYY-MM' using errcode = 'DKG11', detail = '{"field": "period", "reason": "not_a_month"}';
  end if;
  if p_half_days is null or p_half_days < 1 or p_half_days > 100 then
    raise exception 'half_days must be between 1 and 100' using errcode = 'DKG11',
      detail = '{"field": "half_days", "reason": "out_of_range"}';
  end if;
  if p_request_id is null then
    -- Without an id the state alone tells a repeat: one at a time for this person, then the same request still waiting.
    perform pg_advisory_xact_lock(hashtextextended('request_quota_extension:' || v_member.id::text, 0));
    select e.id into v_id from public.events e
     where e.workspace_id = p_workspace_id and e.type = 'quota' and e.status = 'pending' and e.actor_member_id = v_member.id
       and e.payload ->> 'period' = p_period and (e.payload ->> 'half_days')::integer = p_half_days
     limit 1;
    if v_id is not null then
      raise exception 'a request for % half days in % already waits for a decision', p_half_days, p_period using errcode = 'DK409',
        detail = jsonb_build_object('reason', 'already_waiting', 'event_id', v_id)::text;
    end if;
  end if;
  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (
    p_workspace_id, 'quota', 'submitted', v_member.id, v_member.id,
    jsonb_build_object('period', p_period, 'half_days', p_half_days),
    'pending'
  )
  returning id into v_id;
  if p_request_id is not null then
    perform public.command_request_end(p_workspace_id, p_request_id, jsonb_build_object('id', v_id));
  end if;
  return v_id;
end;
$function$
