-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.end_business_contract_v1(p_workspace_id uuid, p_schedule_id uuid, p_ends_on date, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_reason text := btrim(coalesce(p_reason, ''));
  v_digest text;
  v_done jsonb;
  s public.expense_schedules;
  es public.expense_schedules;
  v_dropped int;
  v_removed int := 0;
  v_ends date;
begin
  v_me := public.business_contract_actor(p_workspace_id);
  if p_request_id is null then
    raise exception 'an end is sent with its request id' using errcode = 'DKX13', detail = 'request';
  end if;
  if p_ends_on is null then
    raise exception 'a contract ends on a day' using errcode = 'DKX13', detail = 'ends_on';
  end if;
  if char_length(v_reason) > 300 then
    raise exception 'the reason is at most 300 characters' using errcode = 'DKX13', detail = 'reason';
  end if;
  v_digest := md5(v_me::text || coalesce(p_schedule_id::text, '') || p_ends_on::text || v_reason);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'business_contract_end', v_digest);
  if v_done is not null then return v_done; end if;

  s := public.business_contract_for_update(p_workspace_id, p_schedule_id);
  for es in
    select * from public.expense_schedules
     where contract_id = s.contract_id and workspace_id = p_workspace_id order by id for update
  loop
    delete from public.expense_occurrences o
     where o.schedule_id = es.id and o.due_on > p_ends_on
       and not exists (select 1 from public.purchase_commitment_matches x where x.occurrence_id = o.id);
    get diagnostics v_dropped = row_count;
    v_removed := v_removed + v_dropped;
    -- a period whose match was reversed keeps that history and is no longer expected
    update public.expense_occurrences o set status = 'rejected'
     where o.schedule_id = es.id and o.due_on > p_ends_on and o.status <> 'rejected'
       and public.expense_occurrence_matched_cents(o.id) = 0;
    get diagnostics v_dropped = row_count;
    v_removed := v_removed + v_dropped;
    update public.expense_schedules
       set ends_on = greatest(starts_on, least(coalesce(ends_on, p_ends_on), p_ends_on)),
           status = case when starts_on > p_ends_on then 'ended' else status end,
           next_due = case when starts_on > p_ends_on then null else next_due end,
           end_reason = case when es.status = 'active' or es.id = s.id then v_reason else end_reason end,
           ended_by_member_id = case when es.status = 'active' or es.id = s.id then v_me else ended_by_member_id end
     where id = es.id;
    perform public.expense_schedule_run(es.id, public.workspace_today(p_workspace_id));
    update public.expense_schedules
       set occurrences_done = (select count(*) from public.expense_occurrences o
                                where o.schedule_id = es.id and o.status <> 'rejected')
     where id = es.id and status = 'ended';
  end loop;
  select max(c.ends_on) into v_ends from public.expense_schedules c
   where c.contract_id = s.contract_id and c.workspace_id = p_workspace_id and c.starts_on <= greatest(p_ends_on, s.starts_on);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'business_contract_end', v_digest,
    jsonb_build_object('id', s.id, 'contract_id', s.contract_id, 'ends_on', least(v_ends, p_ends_on), 'removed', v_removed));
end;
$function$
