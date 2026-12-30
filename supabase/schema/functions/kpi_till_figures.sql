-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_till_figures(p_workspace_id uuid, p_since timestamp with time zone, p_until timestamp with time zone, p_currency text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when not exists (select 1 from public.counter_receipts r where r.workspace_id = p_workspace_id and r.state = 'finalized' and r.kind = 'sale') then '{}'::jsonb
    else (
      with sold as materialized (
        select r.id, r.kind, r.total_minor from public.counter_receipts r
         where r.workspace_id = p_workspace_id and r.state = 'finalized' and r.kind in ('sale', 'correction') and upper(r.currency) = upper(p_currency)
           and r.finalized_at >= p_since and r.finalized_at < p_until)
      select jsonb_build_object(
        'till_sales_minor', (select coalesce(sum(case when s.kind = 'sale' then s.total_minor else -s.total_minor end), 0)::text from sold s),
        'till_corrections_minor', (select coalesce(sum(s.total_minor), 0)::text from sold s where s.kind = 'correction'),
        'till_sales', (select count(*) from sold s where s.kind = 'sale'),
        'till_received_minor', (
          (select coalesce(sum(t.amount_minor), 0) from sold s join public.counter_tenders t on t.workspace_id = p_workspace_id and t.receipt_id = s.id and t.state = 'accepted'
            where s.kind = 'sale')
          - (select coalesce(sum(f.amount_minor), 0) from public.counter_refunds f join public.counter_receipts k on k.id = f.receipt_id and upper(k.currency) = upper(p_currency)
              where f.workspace_id = p_workspace_id and coalesce(f.happened_at, f.created_datetime) >= p_since and coalesce(f.happened_at, f.created_datetime) < p_until))::text)) end;
$function$
