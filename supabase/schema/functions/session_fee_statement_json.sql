-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_statement_json(t session_fee_statements)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('id', t.id, 'supplier_id', t.supplier_id,
    'supplier_name', (select s.name from public.suppliers s where s.id = t.supplier_id),
    'period_start', t.period_start, 'period_end', t.period_end, 'currency', t.currency, 'state', t.state, 'revision', t.revision,
    'confirmed_at', t.confirmed_at, 'confirmed_by', t.confirmed_by,
    'lines', coalesce((select jsonb_agg(public.session_fee_line_json(l) order by l.kind = 'session' desc, l.starts_at, l.created_datetime, l.id)
                         from public.session_fee_lines l where l.statement_id = t.id), '[]'::jsonb),
    'total_minor', public.session_fee_total(t.id),
    'to_settle', coalesce((
      select jsonb_agg(jsonb_build_object('session_id', f.session_id, 'revision', f.revision, 'practitioner_id', f.practitioner_id,
               'practitioner_name', (select p.display_name from public.session_practitioners p where p.id = f.practitioner_id),
               'service_id', f.service_id, 'service_name', (select s.name from public.services s where s.id = f.service_id),
               'engagement_id', f.engagement_id, 'day', f.day, 'starts_at', f.starts_at, 'minutes', f.minutes, 'reason', f.settle,
               'worth_missing', case when f.settle = 'worth_open' then f.worth_missing end,
               'choices', case when f.settle = 'no_engagement' then coalesce((
                 select jsonb_agg(jsonb_build_object('id', e.id, 'kind', e.kind) order by e.kind, e.id)
                   from public.session_practitioner_engagements e
                  where e.kind <> 'unstated'
                    and e.id = any (public.session_engagements_in_force(t.workspace_id, f.practitioner_id, f.service_id, f.day))),
                 '[]'::jsonb) end) order by f.starts_at, f.session_id)
        from public.session_fee_sessions(t) f where f.settle is not null), '[]'::jsonb),
    'worth_changed', public.session_fee_worth_changed(t),
    'document', public.session_fee_bill(t.document_id) || jsonb_build_object('origin', t.document_origin),
    'invoice', public.session_fee_bill(t.invoice_id),
    'difference_minor', case when t.invoice_id is not null
      then (public.session_fee_bill(t.invoice_id) ->> 'gross_minor')::bigint - public.session_fee_total(t.id) end,
    'accepted_difference_minor', t.accepted_difference_minor,
    'on_confirm', public.session_fee_on_confirm(t.workspace_id, t.supplier_id));
$function$
