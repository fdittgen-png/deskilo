-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_vat_days_v1(p_workspace_id uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_out jsonb;
begin
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'exportData') then 'exportData' else 'viewFinances' end,
    null, 'you may not read the books');
  if p_from is null or p_to is null or p_to < p_from then
    raise exception 'a period runs from a day to a later one' using errcode = 'DKN02', detail = 'period';
  end if;
  with sold as materialized (
    select v.*, coalesce(v.till_name, '') as till, r.number, r.currency, r.finalized_at, o.number as reverses, s.day_close_id as close_id, c.number as close_number
      from public.till_vat_receipts(p_workspace_id, p_from, p_to) v
      join public.counter_receipts r on r.workspace_id = p_workspace_id and r.id = v.receipt_id
      left join public.counter_receipts o on o.workspace_id = r.workspace_id and o.id = r.corrects_receipt_id
      left join public.counter_till_sessions s on s.workspace_id = r.workspace_id and s.id = r.till_session_id
      left join public.counter_day_closes c on c.workspace_id = r.workspace_id and c.id = s.day_close_id
  ), keyed as materialized (
    -- a correction is an entry of its own; sales are one entry for each day of a till and each close
    select s.*, case when s.kind = 'correction' then s.receipt_id end as own, case when s.kind = 'correction' then null else s.close_id end as shut from sold s
  ), docs as (
    select k.own, k.shut, k.day, k.till, k.site_id, k.currency, k.day_open, k.left_out, count(distinct k.receipt_id) as receipts, max(k.reverses) as reverses,
           case when k.own is null and k.shut is not null then max(k.close_number)
                else (array_agg(k.number order by k.finalized_at, k.number collate "C"))[1] end as number
      from keyed k group by k.own, k.shut, k.day, k.till, k.site_id, k.currency, k.day_open, k.left_out
  ), listed as (
    select d.*, (select jsonb_agg(jsonb_build_object('percent', g.percent, 'category', g.category, 'net_cents', g.net, 'gross_cents', g.gross)
                                  order by g.percent desc, g.category collate "C")
                   from (select k.percent, k.category, sum(k.net_cents)::bigint as net, sum(k.gross_cents)::bigint as gross
                           from keyed k
                          where (k.own, k.shut, k.site_id) is not distinct from (d.own, d.shut, d.site_id)
                            and (k.day, k.till, k.currency, k.day_open, k.left_out) = (d.day, d.till, d.currency, d.day_open, d.left_out)
                          group by 1, 2 having sum(k.net_cents) <> 0 or sum(k.gross_cents) <> 0) g) as rates
      from docs d
  )
  select jsonb_build_object(
    'currency', (select upper(w.currency_code) from public.workspaces w where w.id = p_workspace_id),
    'days', coalesce((select jsonb_agg(jsonb_build_object('day', l.day, 'till', l.till, 'number', l.number, 'reverses', coalesce(l.reverses, ''), 'receipts', l.receipts,
                                                          'currency', l.currency, 'open', l.day_open, 'left_out', l.left_out, 'rates', l.rates)
                                       order by l.day, l.own is not null, public.document_number_key(l.number) collate "C", l.number collate "C", l.till collate "C", l.left_out, l.currency)
                        from listed l where l.rates is not null), '[]'::jsonb),
    'unsplit', coalesce((select jsonb_agg(jsonb_build_object('day', r.day, 'till', coalesce(r.till_name, ''), 'number', r.number, 'currency', r.currency,
                                                             'total_cents', case when r.kind = 'correction' then -r.total_minor else r.total_minor end)
                                          order by r.day, public.document_number_key(r.number) collate "C", r.number collate "C")
                           from public.till_return_receipts(p_workspace_id, p_from, p_to) r
                          where r.total_minor <> 0 and not exists (
                            select 1 from public.counter_receipt_lines l where l.workspace_id = p_workspace_id and l.receipt_id = r.id)), '[]'::jsonb))
    into v_out;
  return v_out;
end;
$function$
