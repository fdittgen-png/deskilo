-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_usage_record_delete(p_record_id uuid, p_reason text DEFAULT ''::text, p_request_id uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_rec public.usage_records; v_me public.members;
        v_has_policy boolean; v_event uuid; v_done jsonb;
        v_digest text := md5(jsonb_build_array(auth.uid(), p_record_id, btrim(coalesce(p_reason, '')))::text);
begin
  select * into v_rec from public.usage_records where id = p_record_id;
  if v_rec.id is null then
    -- without a rule the first press took the record out: the same person, asking the same under the same id, gets its answer
    select r.outcome into v_done from public.command_request r
      join public.members m on m.workspace_id = r.workspace_id and m.user_id = auth.uid() and m.status = 'active'
     where r.request_id = p_request_id and r.command = 'request_usage_record_delete' and r.digest = v_digest;
    if v_done is not null then return (v_done ->> 'id')::uuid; end if;
    raise exception 'unknown usage record' using errcode = 'DKN02', detail = 'record';
  end if;
  select m.* into v_me from public.members m
   where m.workspace_id = v_rec.workspace_id and m.user_id = auth.uid()
     and m.status = 'active';
  if v_me.id is null then raise exception 'not a member'; end if;
  -- #2137 -- or whoever holds issueInvoices, through a role.
  if not (v_me.is_owner or v_me.is_admin
          or public.has_permission(v_rec.workspace_id, 'issueInvoices')) then
    raise exception 'not allowed';
  end if;
  if p_request_id is not null then
    v_done := public.command_request_begin(v_rec.workspace_id, p_request_id, 'request_usage_record_delete', v_digest);
    if v_done is not null then return (v_done ->> 'id')::uuid; end if;
  else
    perform public.request_not_waiting(v_rec.workspace_id, 'usage_record_delete', v_rec.member_id,
      jsonb_build_object('record_id', p_record_id, 'reason', btrim(coalesce(p_reason, ''))));
  end if;
  v_has_policy := exists (
    select 1 from public.validation_policies vp
     where vp.workspace_id = v_rec.workspace_id
       and (vp.event_type = 'usage_record_delete' or vp.event_type is null));
  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id,
     payload, status, decided_at)
  values
    (v_rec.workspace_id, 'usage_record_delete', 'submitted', v_me.id,
     v_rec.member_id,
     jsonb_build_object('record_id', p_record_id,
       'reservation_id', v_rec.reservation_id,
       'counted_minutes', v_rec.counted_minutes,
       'reason', btrim(coalesce(p_reason, ''))),
     case when v_has_policy then 'pending' else 'confirmed' end,
     case when v_has_policy then null else public.business_now(v_rec.workspace_id) end)
  returning id into v_event;
  if not v_has_policy then
    delete from public.usage_records where id = p_record_id;
  end if;
  if p_request_id is not null then
    perform public.command_request_end(v_rec.workspace_id, p_request_id, jsonb_build_object('id', v_event));
  end if;
  return v_event;
end;
$function$
