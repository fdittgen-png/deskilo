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
  v_transit jsonb;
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
         (select jsonb_agg(jsonb_build_object('reason', 'till_day_other_date', 'number', g.number, 'day', g.day, 'close_day', g.business_date) order by g.day, public.document_number_key(g.number) collate "C", g.number collate "C")
            from (select distinct c.number, m.day, c.business_date from mine m join public.counter_day_closes c on c.id = m.close_id
                   where c.business_date <> m.day and not m.left_out) g)
    into v_open, v_two;
  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('reason', 'till_in_transit', 'cash_reason', g.reason, 'name', r.name, 'waiting', case when g.reason is null then g.qualifier end,
                     'currency', (select w.currency_code from public.workspaces w where w.id = p_workspace_id), 'total_cents', g.total))
                   order by g.reason is null, coalesce(g.reason, g.qualifier) collate "C")
    into v_transit
    from (select m.reason, m.qualifier,
                 -- what arrived or was recorded for its bill is no longer open
                 (sum(m.amount) - case when m.reason is null then coalesce((select sum(x.amount)
                    from public.till_transit_matched(p_workspace_id, p_issuer_site_id, v_unassigned, p_to) x where x.qualifier = m.qualifier), 0) else 0 end)::bigint as total
            from public.till_session_moves(p_workspace_id, p_issuer_site_id, p_tz, v_unassigned) m
           where m.role = 'clearing' and m.day <= p_to and not public.till_day_left_out(p_workspace_id, m.day)
             and public.till_book_day(p_workspace_id, m.day, m.final_at, p_tz) <= p_to
             and (m.reason is null or not public.till_reason_has_account(p_issuer_site_id, m.reason, m.role, m.qualifier,
                                                                         public.till_book_day(p_workspace_id, m.day, m.final_at, p_tz)))
           group by 1, 2) g
    left join public.counter_cash_reasons r on r.workspace_id = p_workspace_id and r.code = g.reason and not r.builtin
   where g.total <> 0;
  if v_open is not null then
    p_section := p_section || jsonb_build_object('state', 'differences', 'differences', (p_section -> 'differences') || v_open);
  end if;
  if v_two is not null or v_transit is not null then
    p_section := p_section || jsonb_build_object('known', (p_section -> 'known') || coalesce(v_two, '[]') || coalesce(v_transit, '[]'));
  end if;
  return p_section || jsonb_build_object('known', (p_section -> 'known')
    || public.period_check_cards(p_workspace_id, p_issuer_site_id, v_unassigned, p_to));
end;
$function$
