-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.former_member_stays_customer_v1(p_workspace uuid, p_member uuid, p_expected_revision integer, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_event uuid;
  v_member public.members;
  v_party public.billing_parties;
  v_known jsonb;
begin
  perform public.former_member_customer_guard(p_workspace);
  v_done := public.command_request_begin(p_workspace, p_request_id, 'former_member_stays_customer',
    md5(jsonb_build_array(p_member, p_expected_revision)::text));
  if v_done is not null then return v_done; end if;
  -- the request before the member's row, as its decision takes them, and the member's row before the billing record, as
  -- billing_party_save_v1 does: none of them waits for another
  select e.id into v_event from public.events e
   where e.workspace_id = p_workspace and e.subject_member_id = p_member and e.type = 'member_status_change'
     and e.status = 'pending' and e.payload ->> 'after' = 'exited'
   order by e.created_at desc limit 1 for update;
  select * into v_member from public.members m
   where m.id = p_member and m.workspace_id = p_workspace and not m.is_kiosk
   for update;
  if v_member.id is null then raise exception 'unknown billing subject' using errcode = 'DKU04'; end if;
  if v_member.status = 'exited' then
    if public.member_erased(v_member.id) then
      raise exception 'whoever had their data erased is not made a customer' using errcode = 'DKU21';
    end if;
    -- a class guest and an applicant who was refused never were members: answered as an unknown id
    if public.member_left_on(v_member.id) is null then
      raise exception 'unknown billing subject' using errcode = 'DKU04';
    end if;
  elsif v_event is null or v_member.status not in ('active', 'paused') then
    raise exception 'somebody who has not left is not kept as a former member' using errcode = 'DKU20';
  end if;
  select * into v_party from public.billing_parties b where b.member_id = v_member.id for update;
  if coalesce(v_party.revision, 0) is distinct from coalesce(p_expected_revision, 0) then
    raise exception 'the billing identity changed since it was read' using errcode = 'DKU05', detail = coalesce(v_party.revision, 0)::text;
  end if;
  -- asked before a decision too, so that the decision finds a name
  if v_party.member_id is null then
    v_known := public.former_member_known(v_member);
    if coalesce(v_known ->> 'first_name', v_known ->> 'last_name', v_known ->> 'company', '') = '' then
      raise exception 'a billing customer needs a name or a company' using errcode = 'DKU03';
    end if;
  end if;
  if v_member.status <> 'exited' then
    update public.events set payload = payload || '{"stays_customer": true}'::jsonb where id = v_event;
    return public.command_request_end(p_workspace, p_request_id,
      jsonb_build_object('subject_id', v_member.id, 'revision', coalesce(v_party.revision, 0), 'waits', true));
  end if;
  v_party := public.former_member_party_make(v_member);
  return public.command_request_end(p_workspace, p_request_id,
    jsonb_build_object('subject_id', v_member.id, 'revision', v_party.revision, 'waits', false));
end;
$function$
