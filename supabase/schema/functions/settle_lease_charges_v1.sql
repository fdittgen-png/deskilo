-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.settle_lease_charges_v1(p_workspace_id uuid, p_lease_id uuid, p_revision integer, p_period_start date, p_period_end date, p_actual_cents bigint, p_due_on date, p_request_id uuid)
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
  v_advances bigint;
  v_balance bigint;
  v_name text;
  v_label text;
  v_schedule uuid;
  v_term uuid;
  v_result jsonb;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  v_me := public.lease_actor(p_workspace_id, true);
  v_digest := md5(v_me::text || coalesce(p_lease_id::text, '') || coalesce(p_revision, 0)::text
                  || coalesce(p_period_start::text, '') || coalesce(p_period_end::text, '')
                  || coalesce(p_actual_cents, -1)::text || coalesce(p_due_on::text, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'lease_settlement', v_digest);
  if v_done is not null then return v_done; end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));

  select * into l from public.premises_leases
   where id = p_lease_id and workspace_id = p_workspace_id for update;
  if l.id is null then raise exception 'unknown lease'; end if;
  if l.revision <> coalesce(p_revision, 0) then raise exception 'stale revision'; end if;
  if l.status = 'draft' then raise exception 'a lease with no term has nothing to settle'; end if;
  if p_period_start is null or p_period_end is null or p_period_end < p_period_start
     or p_period_end - p_period_start > 400 then
    raise exception 'the settled period is at most 400 days';
  end if;
  if p_period_end > public.workspace_today(p_workspace_id) then raise exception 'a period is settled once it is over'; end if;
  if coalesce(p_actual_cents, -1) < 0 then raise exception 'the billed amount cannot be negative'; end if;
  if p_due_on is null or p_due_on < p_period_end then
    raise exception 'the settlement is due on or after the end of the period';
  end if;
  if exists (select 1 from public.lease_settlements s
              where s.lease_id = l.id and daterange(s.period_start, s.period_end, '[]')
                    && daterange(p_period_start, p_period_end, '[]')) then
    raise exception 'that period is already settled';
  end if;

  -- The advances are the occurrences the schedules have produced: bring them up to date first.
  perform public.sweep_expense_schedules(p_workspace_id);
  select coalesce(sum(o.amount_cents), 0) into v_advances
    from public.expense_occurrences o
    join public.lease_terms t on t.schedule_id = o.schedule_id
   where t.lease_id = l.id and t.kind = 'service_charge_advance'
     and o.status <> 'rejected' and o.due_on between p_period_start and p_period_end;
  v_balance := p_actual_cents - v_advances;

  if v_balance > 0 then
    if v_balance > 2147483647 then raise exception 'the balance is too large'; end if;
    select s.name into v_name from public.suppliers s where s.id = l.supplier_id;
    v_label := 'Settlement ' || p_period_start::text || ' to ' || p_period_end::text;
    insert into public.expense_schedules
      (workspace_id, member_id, supplier_id, title, description, amount_cents, starts_on, ends_on,
       unit, every, repeat_count, status, next_due, origin, contract_id, text_facts)
    values (l.workspace_id, l.responsible_member_id, l.supplier_id,
            left('Service charge settlement — ' || v_name, 80), l.premises, v_balance::int,
            p_due_on, p_due_on, 'month', 1, 1, 'active', p_due_on, 'workspace_contract', l.id,
            -- #3813: the supplier as it was; the app prints it in its language.
            jsonb_build_object('kind', 'service_charge_settlement', 'version', 1,
              'values', jsonb_build_object('supplier', coalesce(v_name, ''))))
    returning id into v_schedule;
    perform public.expense_schedule_run(v_schedule, public.workspace_today(l.workspace_id));
    insert into public.lease_terms
      (workspace_id, lease_id, kind, label, amount_cents, every_months, effective_from, effective_to,
       schedule_id, created_by, text_facts)
    values (l.workspace_id, l.id, 'other', v_label, v_balance::int, 1, p_due_on, p_due_on, v_schedule, v_me,
            -- #3813: the period as it was; the app prints it in its language.
            jsonb_build_object('kind', 'settlement_period', 'version', 1,
              'values', jsonb_build_object('from', p_period_start::text, 'to', p_period_end::text)))
    returning id into v_term;
  end if;

  insert into public.lease_settlements
    (workspace_id, lease_id, period_start, period_end, advances_cents, actual_cents, balance_cents,
     due_on, term_id, created_by)
  values (l.workspace_id, l.id, p_period_start, p_period_end, v_advances, p_actual_cents, v_balance,
          p_due_on, v_term, v_me);
  update public.premises_leases set revision = revision + 1 where id = l.id returning * into l;

  v_result := public.premises_lease_json(l);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'lease_settlement', v_digest, v_result);
end;
$function$
