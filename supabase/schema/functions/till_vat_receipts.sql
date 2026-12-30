-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_vat_receipts(p_workspace_id uuid, p_from date, p_to date)
 RETURNS TABLE(receipt_id uuid, kind text, day date, till_name text, site_id uuid, day_open boolean, left_out boolean, percent numeric, category text, gross_cents bigint, net_cents bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select x.id, x.kind, x.day, x.till_name, x.site_id, x.day_open, x.left_out, x.percent, x.category, sum(x.gross)::bigint, sum(x.net)::bigint
    from (select r.id, r.kind, r.day, r.till_name, r.site_id, r.day_open, r.left_out, k.percent,
                 coalesce(case when k.percent = 0 and public.vat_return_states_apart(w.country_code)
                               then nullif(public.vat_return_untaxed_category(l.frozen, '', w.country_code), '') end,
                          nullif(l.frozen ->> 'vat_category', ''),
                          case when k.percent > 0 then 'S' when w.vat_regime = 'vat_registered' then 'S' when w.vat_regime = 'exempt' then 'E' else 'O' end) as category,
                 case when r.kind = 'correction' then -l.gross_minor else l.gross_minor end as gross,
                 case when r.kind = 'correction' then -l.net_minor else l.net_minor end as net
            from public.workspaces w
            cross join lateral public.till_return_receipts(w.id, p_from, p_to) r
            join public.counter_receipt_lines l on l.workspace_id = w.id and l.receipt_id = r.id
            cross join lateral (select coalesce(trim_scale((l.frozen ->> 'vat_percent')::numeric), 0) as percent) k
           where w.id = p_workspace_id) x
   group by 1, 2, 3, 4, 5, 6, 7, 8, 9;
$function$
