-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.period_check_till(p_section jsonb, p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date, p_tz text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_unassigned boolean := public.period_check_takes_unassigned(p_workspace_id, p_issuer_site_id);
  v_open jsonb;
  v_two jsonb;
begin
  with mine as materialized (
    select r.* from public.till_book_receipts(p_workspace_id, p_tz, p_from, p_to) r
     where r.kind = 'sale' and r.session_id is not null and r.day between p_from and p_to
       and (r.site_id = p_issuer_site_id or (r.site_id is null and v_unassigned))
  )
  select (select jsonb_agg(jsonb_build_object('reason', 'till_day_open', 'day', g.day, 'till', g.till_name, 'count', g.n, 'currency', g.currency, 'total_cents', g.total)
                           order by g.day, g.till_name collate "C", g.currency)
            from (select m.day, m.till_name, m.currency, count(*) as n, sum(m.total_minor)::bigint as total from mine m
                   where m.close_id is null and not public.till_day_left_out(p_workspace_id, m.day) group by 1, 2, 3) g),
         (select jsonb_agg(jsonb_build_object('reason', 'till_day_other_date', 'number', g.number, 'day', g.day, 'close_day', g.business_date) order by g.day, g.number collate "C")
            from (select distinct c.number, m.day, c.business_date from mine m join public.counter_day_closes c on c.id = m.close_id
                   where c.business_date <> m.day and not m.left_out) g)
    into v_open, v_two;
  if v_open is not null then
    p_section := p_section || jsonb_build_object('state', 'differences', 'differences', (p_section -> 'differences') || v_open);
  end if;
  if v_two is not null then
    p_section := p_section || jsonb_build_object('known', (p_section -> 'known') || v_two);
  end if;
  return p_section;
end;
$function$
