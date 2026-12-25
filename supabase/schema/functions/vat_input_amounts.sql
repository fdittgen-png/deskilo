-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_input_amounts(p_workspace_id uuid, p_start date, p_end date)
 RETURNS TABLE(expense_id uuid, tax_point date, percent numeric, category text, gross_cents bigint, net_cents bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with w as (
    select coalesce(nullif(ws.timezone, ''), 'UTC') as tz
      from public.workspaces ws where ws.id = p_workspace_id
  ), ev as (
    select e.id, e.workspace_id, e.actor_member_id, e.payload,
           (e.decided_at at time zone w.tz)::date as tax_point
      from public.events e cross join w
     where e.workspace_id = p_workspace_id
       and e.type = 'expense' and e.status = 'confirmed'
       and e.decided_at is not null
       and (e.decided_at at time zone w.tz)::date between p_start and p_end
       and public.feature_effective(p_workspace_id, 'inputVat')
  )
  , paid as (
    select ev.*,
           (ev.payload ->> 'amount_cents')::bigint as amount,
           (ev.payload #>> '{vat,percent}')::numeric as rate,
           coalesce((ev.payload #>> '{vat,deductible_pct}')::numeric, 100) as share,
           coalesce((ev.payload #>> '{vat,acquisition}')::boolean, false) as acquisition
      from ev
     where coalesce((ev.payload #>> '{vat,percent}')::numeric, 0) > 0
  )
  -- The deductible tax: of the VAT the amount included, or of the
  -- acquisition tax owed on an amount that is the base.
  select p.id, p.tax_point, trim_scale(p.rate),
         case when coalesce((p.payload #>> '{vat,asset}')::boolean, false)
              then 'asset' else 'S' end,
         s.net_cents + s.deductible_cents, s.net_cents
    from paid p
    cross join lateral (
      select v.net_cents, v.deductible_cents
        from public.vat_input_split(p.amount, p.rate, p.share) v
       where not p.acquisition
      union all
      select p.amount, q.deductible_cents
        from public.vat_acquisition_split(p.amount, p.rate, p.share) q
       where p.acquisition
    ) s
  union all
  -- The acquisition tax owed: the amount is its base (`vat_return_lines`
  -- files it among the tax due).
  select p.id, p.tax_point, trim_scale(p.rate), 'acquisition',
         p.amount + q.tax_cents, p.amount
    from paid p
    cross join lateral public.vat_acquisition_split(p.amount, p.rate, p.share) q
   where p.acquisition
  union all
  -- The receipt's own lines, once: the event that filed it states no rate.
  select ev.id, ev.tax_point, trim_scale(l.tax_rate_percent),
         case when l.recognition_kind = 'asset' then 'asset' else 'S' end,
         sum(l.net_cents + l.recoverable_tax_cents)::bigint, sum(l.net_cents)::bigint
    from ev
    join public.purchase_sources ps
      on ps.workspace_id = ev.workspace_id and ps.source_kind = 'expense_event'
     and ps.source_id = ev.id and ps.role = 'origin'
    join public.purchase_documents d
      on d.workspace_id = ps.workspace_id and d.id = ps.purchase_id
     and d.kind = 'member_receipt' and d.submitter_member_id = ev.actor_member_id
    join public.purchase_lines l on l.workspace_id = d.workspace_id and l.purchase_id = d.id
   where ev.payload #>> '{vat,source}' = 'lines'
     and l.tax_rate_percent > 0 and l.tax_cents > 0 and l.recoverable_tax_cents is not null
   group by ev.id, ev.tax_point, trim_scale(l.tax_rate_percent),
            case when l.recognition_kind = 'asset' then 'asset' else 'S' end
  union all
  -- The costs booked from the bank with a rate, on the bank's day; one taken back counts to zero.
  -- expense_id is the id of the entry here.
  select b.id, b.entry_day, trim_scale(b.vat_percent), 'S',
         case when b.undoes_entry_id is null then 1 else -1 end * (b.net_cents + b.deductible_cents),
         case when b.undoes_entry_id is null then 1 else -1 end * b.net_cents
    from public.bank_line_entries b
   where b.workspace_id = p_workspace_id and b.tax_cents > 0 and b.entry_day between p_start and p_end
     and public.feature_effective(p_workspace_id, 'inputVat')
  union all
  -- The approved bills and credit notes of suppliers, a credit note negative,
  -- on the day each part of their tax counts (`purchase_tax_points`).
  -- expense_id is the id of the purchase document here.
  select t.purchase_id, t.tax_point, t.percent, t.category,
         sum(t.net_cents + t.deductible_cents)::bigint, sum(t.net_cents)::bigint
    from public.purchase_tax_points(p_workspace_id) t
   where t.tax_point between p_start and p_end
     and public.feature_effective(p_workspace_id, 'inputVat')
   group by t.purchase_id, t.tax_point, t.percent, t.category
  having sum(t.net_cents) <> 0 or sum(t.deductible_cents) <> 0;
$function$
