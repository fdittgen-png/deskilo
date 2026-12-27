-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.give_lease_notice_v1(p_workspace_id uuid, p_lease_id uuid, p_revision integer, p_notice_given_on date, p_effective_end date, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  l public.premises_leases;
  v_result jsonb;
  v_applier uuid := public.lease_apply_actor(p_workspace_id);
  v_apply boolean := v_applier is not null;
  v_event uuid;
begin
  if auth.uid() is null then perform public.refuse('DKN01', null, 'not signed in'); end if;
  if v_apply then
    v_me := v_applier;
  else
    v_me := public.lease_actor(p_workspace_id, true);
  end if;
  v_digest := md5(v_me::text || p_lease_id::text || coalesce(p_revision, 0)::text
                  || coalesce(p_notice_given_on::text, '') || coalesce(p_effective_end::text, '')
                  || btrim(coalesce(p_reason, '')));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'lease_notice', v_digest);
  if v_done is not null then return v_done; end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));

  select * into l from public.premises_leases
   where id = p_lease_id and workspace_id = p_workspace_id for update;
  if l.id is null then perform public.refuse('DKG11', '{"field": "lease", "reason": "unknown"}'::jsonb, 'unknown lease'); end if;
  if l.revision <> coalesce(p_revision, 0) then raise exception 'stale revision' using errcode = 'DK409', detail = jsonb_build_object('revision', l.revision)::text; end if;
  if l.status <> 'active' then perform public.refuse('DKG11', '{"field": "lease", "reason": "not_active"}'::jsonb, 'only an active lease is terminated'); end if;
  if p_notice_given_on is null or p_effective_end is null then
    perform public.refuse('DKG11', '{"field": "effective_end", "reason": "missing"}'::jsonb, 'state the day notice was given and the day the lease ends');
  end if;
  if p_effective_end < p_notice_given_on or p_effective_end < l.starts_on then
    perform public.refuse('DKG11', '{"field": "effective_end", "reason": "before_start"}'::jsonb, 'the lease cannot end before notice is given');
  end if;
  if btrim(coalesce(p_reason, '')) = '' then perform public.refuse('DKG11', '{"field": "reason", "reason": "missing"}'::jsonb, 'state why the lease ends'); end if;
  if exists (select 1 from public.lease_terms t where t.lease_id = l.id and t.effective_from > p_effective_end) then
    perform public.refuse('DKG11', '{"field": "effective_end", "reason": "before_term"}'::jsonb, 'a term starts after that end; the lease cannot end before its last term begins');
  end if;

  if not v_apply and public.lease_notice_held(p_workspace_id) then
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (p_workspace_id, 'lease_change', 'submitted', v_me, v_me,
            jsonb_build_object('fn', 'notice', 'lease_id', l.id, 'premises', l.premises,
                               'notice_given_on', p_notice_given_on, 'effective_end', p_effective_end,
                               'reason', left(btrim(p_reason), 500), 'amount_cents', 0),
            'pending')
    returning id into v_event;
    -- the end is only asked for: what would end with it is worked out on the lease as it would then be, and nothing is written
    l.effective_end := p_effective_end;
    v_result := jsonb_build_object('pending', true, 'event_id', v_event, 'after', public.lease_after_json(l));
    return public.purchase_request_end(p_workspace_id, p_request_id, 'lease_notice', v_digest, v_result);
  end if;
  update public.expense_schedules es
     set ends_on = least(coalesce(es.ends_on, p_effective_end), p_effective_end)
   where es.id in (select t.schedule_id from public.lease_terms t where t.lease_id = l.id);
  perform public.expense_schedule_cut(t.schedule_id, p_effective_end) from public.lease_terms t where t.lease_id = l.id;
  update public.lease_terms
     set effective_to = least(coalesce(effective_to, p_effective_end), p_effective_end)
   where lease_id = l.id and effective_from <= p_effective_end;
  update public.premises_leases
     set status = case when p_effective_end <= public.workspace_today(p_workspace_id) then 'ended' else 'notice_given' end,
         notice_given_on = p_notice_given_on, effective_end = p_effective_end,
         termination_reason = left(btrim(p_reason), 500), terminated_by_member_id = v_me,
         revision = revision + 1
   where id = l.id
  returning * into l;

  v_result := public.premises_lease_json(l) || jsonb_build_object('after', public.lease_after_json(l));
  return public.purchase_request_end(p_workspace_id, p_request_id, 'lease_notice', v_digest, v_result);
end;
$function$
