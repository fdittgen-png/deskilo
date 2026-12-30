-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_sold(p_workspace_id uuid, p_since timestamp with time zone, p_until timestamp with time zone)
 RETURNS TABLE(sold_at timestamp with time zone, kind text, number text, currency text, readable boolean, goods bigint, services bigint, unsaid bigint, net bigint, total_minor bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select r.finalized_at, case r.kind when 'sale' then 'receipt' else 'correction' end, r.number, upper(r.currency), l.gross = r.total_minor,
         s.sign * l.goods, s.sign * l.services, s.sign * l.unsaid, s.sign * (l.goods + l.services + l.unsaid), s.sign * r.total_minor
    from public.counter_receipts r
    cross join lateral (select case r.kind when 'sale' then 1 else -1 end as sign) s
    -- at the till every catalogue item is goods or not, so a line that is not goods is a service there
    cross join lateral (
      select coalesce(sum(x.net) filter (where x.sold = 'goods'), 0)::bigint as goods, coalesce(sum(x.net) filter (where x.sold <> 'goods'), 0)::bigint as services,
             coalesce(sum(x.net) filter (where x.sold is null), 0)::bigint as unsaid, coalesce(sum(x.gross), 0)::bigint as gross
        from (select public.sold_line_kind(k.frozen) as sold, k.net_minor as net, k.gross_minor as gross from public.counter_receipt_lines k
               where k.workspace_id = r.workspace_id and k.receipt_id = r.id) x) l
   where r.workspace_id = p_workspace_id and r.state = 'finalized' and r.kind in ('sale', 'correction')
     and r.finalized_at >= p_since and r.finalized_at < p_until;
$function$
