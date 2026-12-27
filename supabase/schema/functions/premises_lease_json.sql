-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.premises_lease_json(l premises_leases)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'id', l.id, 'revision', l.revision,
    'supplier_id', l.supplier_id,
    'supplier_name', (select s.name from public.suppliers s
                       where s.workspace_id = l.workspace_id and s.id = l.supplier_id),
    'responsible_member_id', l.responsible_member_id,
    'premises', l.premises, 'site_id', l.site_id, 'area_m2', l.area_m2,
    'covered_levels', l.covered_levels, 'places', public.lease_places_json(l.id),
    'first_amount_cents', l.first_amount_cents, 'first_every_months', l.first_every_months,
    'starts_on', l.starts_on, 'fixed_until', l.fixed_until,
    'notice_months', l.notice_months,
    'notice_deadline', case when l.fixed_until is null then null
                            else (l.fixed_until - make_interval(months => l.notice_months))::date end,
    'indexation_note', l.indexation_note, 'deposit_cents', l.deposit_cents,
    'contract_document_id', l.contract_document_id,
    'status', case when l.status = 'notice_given' and l.effective_end <= public.workspace_today(l.workspace_id)
                   then 'ended' else l.status end,
    'notice_given_on', l.notice_given_on, 'effective_end', l.effective_end,
    'termination_reason', l.termination_reason,
    'terminated_by_member_id', l.terminated_by_member_id,
    'deposit_due_back_cents', case when l.status in ('notice_given', 'ended') then l.deposit_cents else 0 end,
    'terms', coalesce((select jsonb_agg(jsonb_build_object(
        'id', t.id, 'kind', t.kind, 'label', t.label, 'text', t.text_facts, 'amount_cents', t.amount_cents,
        'every_months', t.every_months, 'effective_from', t.effective_from,
        'effective_to', t.effective_to,
        'occurrences_done', (select es.occurrences_done from public.expense_schedules es
                              where es.id = t.schedule_id))
        order by t.kind, t.label, t.effective_from)
        from public.lease_terms t where t.lease_id = l.id), '[]'::jsonb),
    'settlements', coalesce((select jsonb_agg(jsonb_build_object(
        'id', s.id, 'period_start', s.period_start, 'period_end', s.period_end,
        'advances_cents', s.advances_cents, 'actual_cents', s.actual_cents,
        'balance_cents', s.balance_cents, 'credit_cents', greatest(-s.balance_cents, 0),
        'due_on', s.due_on) order by s.period_start)
        from public.lease_settlements s where s.lease_id = l.id), '[]'::jsonb),
    'occurrences_after_end', case when l.effective_end is null then 0 else
      (select count(*)::int from public.expense_occurrences o
        join public.lease_terms t on t.schedule_id = o.schedule_id
       where t.lease_id = l.id and o.due_on > l.effective_end) end);
$function$
