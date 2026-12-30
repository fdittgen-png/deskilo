-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_usage_correction(p_record_id uuid, p_reason text DEFAULT ''::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rec public.usage_records;
  v_me public.members;
  v_has_policy boolean;
  v_event uuid;
begin
  select * into v_rec from public.usage_records where id = p_record_id;
  if v_rec.id is null then raise exception 'unknown usage record'; end if;
  select m.* into v_me from public.members m
   where m.workspace_id = v_rec.workspace_id and m.user_id = auth.uid()
     and m.status = 'active';
  if v_me.id is null then raise exception 'not a member'; end if;
  -- Only the person who was there may ask for their own presence to
  -- count. An admin correcting somebody else's time is a different act
  -- and does not exist.
  if v_me.id <> v_rec.member_id then
    raise exception 'only the member concerned may ask for this';
  end if;
  if v_rec.basis = 'corrected' then
    raise exception 'already corrected';
  end if;
  if v_rec.checked_out_at is null or v_rec.actual_minutes is null then
    raise exception 'no check-out to correct to';
  end if;
  if v_rec.actual_minutes >= v_rec.reserved_minutes then
    raise exception 'nothing to reduce';
  end if;
  if exists (select 1 from public.events e
              where e.type = 'usage_correction' and e.status = 'pending'
                and (e.payload->>'record_id')::uuid = p_record_id) then
    raise exception 'already requested';
  end if;

  v_has_policy := exists (
    select 1 from public.validation_policies vp
     where vp.workspace_id = v_rec.workspace_id
       and (vp.event_type = 'usage_correction' or vp.event_type is null));

  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id,
     reservation_id, payload, status, decided_at)
  values
    (v_rec.workspace_id, 'usage_correction', 'submitted', v_me.id, v_me.id,
     null,
     jsonb_build_object(
       'record_id', p_record_id,
       'reservation_id', v_rec.reservation_id,
       'from_minutes', v_rec.counted_minutes,
       'to_minutes', v_rec.actual_minutes,
       'reason', btrim(coalesce(p_reason, ''))),
     case when v_has_policy then 'pending' else 'confirmed' end,
     case when v_has_policy then null else public.business_now(v_rec.workspace_id) end)
  returning id into v_event;

  -- No rule: the correction stands at once. #840 keeps the actor out of
  -- the decision either way — with a rule, somebody else decides.
  if not v_has_policy then
    perform public.apply_usage_correction(p_record_id, v_event);
  end if;
  return v_event;
end;
$function$
