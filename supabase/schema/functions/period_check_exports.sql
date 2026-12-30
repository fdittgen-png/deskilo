-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.period_check_exports(p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date, p_tz text, p_utc_days datemultirange)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_unassigned boolean := public.period_check_takes_unassigned(p_workspace_id, p_issuer_site_id);
begin
  -- a business that keeps neither periods nor transfers logs no export: whether one was made is not known
  if not (public.feature_effective(p_workspace_id, 'accountingPeriods') or public.feature_effective(p_workspace_id, 'accountingConnectors')) then
    return jsonb_build_object('state', 'unavailable', 'reason', 'exports_not_logged', 'code', 'exports_not_logged');
  end if;
  return (with docs as materialized (
    select i.id, i.number, i.issued_at, i.voided_at from public.invoices i
     where i.workspace_id = p_workspace_id and coalesce(i.kind, '') <> 'settlement' and i.total_cents <> 0
       and (i.site_id = p_issuer_site_id or (i.site_id is null and v_unassigned))
  ), facts (id, day, changed_at) as (
    select d.id, public.posting_day(d.issued_at, p_tz, p_utc_days), greatest(d.issued_at, d.voided_at) from docs d
    union all
    select d.id, public.posting_day(p.matched_at, p_tz, p_utc_days), greatest(p.matched_at, e.decided_at)
      from public.invoice_match_payments p join docs d on d.id = p.invoice_id left join public.events e on e.id = p.event_id
     where p.workspace_id = p_workspace_id and e.status is distinct from 'pending'
    union all
    select d.id, public.posting_day(r.paid_at, p_tz, p_utc_days), greatest(r.paid_at, e.decided_at)
      from public.credit_note_refunds r join docs d on d.id = r.invoice_id left join public.events e on e.id = r.event_id
     where r.workspace_id = p_workspace_id and r.status = 'confirmed'
    union all
    select d.id, public.posting_day(m.matched_at, p_tz, p_utc_days), m.matched_at
      from public.invoice_matches m join docs d on d.id = m.invoice_id where m.workspace_id = p_workspace_id and m.status = 'confirmed'
       and m.resolution is distinct from 'refunded'
    union all
    select d.id, public.posting_day(m.writeoff_at, p_tz, p_utc_days), m.writeoff_at
      from public.invoice_matches m join docs d on d.id = m.invoice_id where m.workspace_id = p_workspace_id and m.writeoff_at is not null
    union all
    -- an undone payment leaves the day it was booked on: that day changed when it was undone
    select d.id, public.posting_day(u.matched_at, p_tz, p_utc_days), coalesce(u.happened_at, u.created_datetime)
      from public.bank_line_unmatches u join docs d on d.id = u.invoice_id where u.workspace_id = p_workspace_id and u.matched_at is not null
    union all
    select d.id, public.posting_day(le.created_at, p_tz, p_utc_days), r.reversed_at
      from public.counter_payment_reversals r join docs d on d.id = r.invoice_id join public.ledger_entries le on le.id = r.payment_ledger_id
     where r.workspace_id = p_workspace_id
  ), files as materialized (
    select x.period_from, x.period_to, x.exported_at from public.book_exports x
     where x.workspace_id = p_workspace_id and x.period_from <= p_to and x.period_to >= p_from
  ), transfers as materialized (
    select t.document_id, coalesce(t.acknowledged_at, t.sent_at) as at from public.accounting_deliveries t
     where t.workspace_id = p_workspace_id and t.issuer_site_id = p_issuer_site_id and t.connection_id is not null
       and t.status in ('sent', 'acknowledged') and coalesce(t.acknowledged_at, t.sent_at) is not null
  ), judged as (
    select f.id, max(f.changed_at) as changed_at, max(c.at) as carried_at
      from facts f
      cross join lateral (
        select max(y.at) as at from (select x.exported_at as at from files x where f.day between x.period_from and x.period_to
                                     union all select t.at from transfers t where t.document_id = f.id) y) c
     where f.day between p_from and p_to and (c.at is null or c.at <= f.changed_at)
     group by 1
  ), open_docs as (
    -- a cancelled document that was in no file is in none: nothing is missing
    select d.*, j.changed_at, j.carried_at from judged j join docs d on d.id = j.id
     where d.voided_at is null or (j.carried_at is not null and j.carried_at > d.issued_at)
  )
  select jsonb_build_object('state', case when exists (select 1 from open_docs) then 'differences' else 'clean' end,
    'last_export_at', (select max(z.at) from (select x.exported_at as at from files x union all select t.at from transfers t) z),
    'differences', coalesce((select jsonb_agg(jsonb_build_object('reason', case when o.carried_at is null then 'never_exported' else 'changed_after_export' end,
        'document_id', o.id, 'number', o.number, 'changed_at', o.changed_at, 'exported_at', o.carried_at) order by o.issued_at, o.number) from open_docs o), '[]'::jsonb),
    'known', '[]'::jsonb));
end
$function$
