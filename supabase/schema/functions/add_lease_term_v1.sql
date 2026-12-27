-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.add_lease_term_v1(p_workspace_id uuid, p_lease_id uuid, p_revision integer, p_kind text, p_label text, p_amount_cents integer, p_every_months integer, p_effective_from date, p_request_id uuid)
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
  v_prev public.lease_terms;
  v_name text;
  v_title text;
  v_label text := btrim(coalesce(p_label, ''));
  v_schedule uuid;
  v_result jsonb;
  v_applier uuid := public.lease_apply_actor(p_workspace_id);
  v_apply boolean := v_applier is not null;
  v_event uuid;
begin
  if auth.uid() is null then perform public.refuse('DKN01', null, 'not signed in'); end if;
  -- Applying a confirmed change acts as the member who asked for it.
  if v_apply then
    v_me := v_applier;
  else
    v_me := public.lease_actor(p_workspace_id, true);
  end if;
  v_digest := md5(v_me::text || p_lease_id::text || coalesce(p_revision, 0)::text || coalesce(p_kind, '')
                  || v_label || coalesce(p_amount_cents, 0)::text || coalesce(p_every_months, 1)::text
                  || coalesce(p_effective_from::text, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'lease_term', v_digest);
  if v_done is not null then return v_done; end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));

  select * into l from public.premises_leases
   where id = p_lease_id and workspace_id = p_workspace_id for update;
  if l.id is null then perform public.refuse('DKG11', '{"field": "lease", "reason": "unknown"}'::jsonb, 'unknown lease'); end if;
  if l.revision <> coalesce(p_revision, 0) then raise exception 'stale revision' using errcode = 'DK409', detail = jsonb_build_object('revision', l.revision)::text; end if;
  if l.status in ('notice_given', 'ended') then
    perform public.refuse('DKG11', '{"field": "lease", "reason": "terminated"}'::jsonb, 'a lease that has been terminated takes no new term');
  end if;
  if p_kind not in ('rent', 'service_charge_advance', 'other') then perform public.refuse('DKG11', '{"field": "kind", "reason": "unknown"}'::jsonb, 'unknown term kind'); end if;
  if p_kind = 'other' and v_label = '' then perform public.refuse('DKG11', '{"field": "label", "reason": "missing"}'::jsonb, 'name the other charge'); end if;
  if p_kind <> 'other' then v_label := ''; end if;
  if coalesce(p_amount_cents, 0) <= 0 then perform public.refuse('DKG11', '{"field": "amount_cents", "reason": "out_of_range"}'::jsonb, 'the amount must be positive'); end if;
  if coalesce(p_every_months, 1) not in (1, 3, 6, 12) then perform public.refuse('DKG11', '{"field": "every_months", "reason": "out_of_range"}'::jsonb, 'a term is paid every 1, 3, 6 or 12 months'); end if;
  if p_effective_from is null or p_effective_from < l.starts_on then
    perform public.refuse('DKG11', '{"field": "effective_from", "reason": "before_start"}'::jsonb, 'a term cannot start before the lease');
  end if;
  -- the first term makes a draft active, and from then on it covers its places
  if l.status = 'draft' then perform public.lease_places_check(l); end if;

  select * into v_prev from public.lease_terms t
   where t.lease_id = l.id and t.kind = p_kind and t.label = v_label and t.effective_to is null
   order by t.effective_from desc limit 1 for update;
  if v_prev.id is not null then
    if p_effective_from <= v_prev.effective_from then
      perform public.refuse('DKG11', '{"field": "effective_from", "reason": "before_term"}'::jsonb, 'a new term starts after the one in force');
    end if;
    if not v_apply and p_kind = 'rent'
       and public.validation_requires(p_workspace_id, 'lease_change', abs(p_amount_cents - v_prev.amount_cents)) then
      insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
      values (p_workspace_id, 'lease_change', 'submitted', v_me, v_me,
              jsonb_build_object('fn', 'add_term', 'lease_id', l.id, 'premises', l.premises, 'kind', p_kind,
                                 'label', v_label, 'amount_cents', abs(p_amount_cents - v_prev.amount_cents),
                                 'new_amount_cents', p_amount_cents, 'previous_amount_cents', v_prev.amount_cents,
                                 'every_months', coalesce(p_every_months, 1), 'effective_from', p_effective_from),
              'pending')
      returning id into v_event;
      v_result := jsonb_build_object('pending', true, 'event_id', v_event);
      return public.purchase_request_end(p_workspace_id, p_request_id, 'lease_term', v_digest, v_result);
    end if;
    update public.lease_terms set effective_to = p_effective_from - 1 where id = v_prev.id;
    update public.expense_schedules set ends_on = p_effective_from - 1 where id = v_prev.schedule_id;
    perform public.expense_schedule_cut(v_prev.schedule_id, p_effective_from - 1);
  end if;

  select s.name into v_name from public.suppliers s where s.id = l.supplier_id;
  v_title := left(case p_kind when 'rent' then 'Rent' when 'service_charge_advance' then 'Service charges'
                     else v_label end || ' — ' || v_name, 80);
  insert into public.expense_schedules
    (workspace_id, member_id, supplier_id, title, description, amount_cents, starts_on, ends_on,
     unit, every, status, next_due, origin, contract_id)
  values (l.workspace_id, l.responsible_member_id, l.supplier_id, v_title, l.premises, p_amount_cents,
          p_effective_from, null, 'month', coalesce(p_every_months, 1), 'active', p_effective_from,
          'workspace_contract', l.id)
  returning id into v_schedule;
  insert into public.lease_terms
    (workspace_id, lease_id, kind, label, amount_cents, every_months, effective_from, schedule_id, created_by)
  values (l.workspace_id, l.id, p_kind, v_label, p_amount_cents, coalesce(p_every_months, 1),
          p_effective_from, v_schedule, v_me);
  if public.feature_effective(l.workspace_id, 'scheduledExpenses') then
    perform public.expense_schedule_run(v_prev.schedule_id, public.workspace_today(l.workspace_id));
    perform public.expense_schedule_run(v_schedule, public.workspace_today(l.workspace_id));
  end if;
  update public.premises_leases
     set status = case when status = 'draft' then 'active' else status end, revision = revision + 1,
         -- the terms say from now on what the draft kept
         first_amount_cents = null, first_every_months = null
   where id = l.id
  returning * into l;

  v_result := public.premises_lease_json(l);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'lease_term', v_digest, v_result);
end;
$function$
