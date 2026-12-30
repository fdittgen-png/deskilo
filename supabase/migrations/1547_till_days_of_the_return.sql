-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two new functions for apps, till_vat_days_v1 and till_sale_years_v1; one helper; till_vat_amounts restated with the same answer)
--
-- The till day by day, for the lists beside the VAT return.
--   * The return holds the till as one amount per day, rate and category, without a word of which till or which document. The list an
--     accountant checks the return with needs both. The return's amounts and the list now add up the same rows of one helper, so
--     they cannot disagree.
--   * A day bears the number the books give it: that of the close, or of its first receipt where nobody closes a day. A correction is an
--     entry of its own and names the receipt it corrects.
--   * Days not closed are in the return, so they are in the list, marked. What the return leaves out (a period declared before, another
--     currency) is there as well, marked, and a receipt that keeps no lines is named with its sum.

-- Every sale and correction of the days asked for, by rate and category, a correction below zero; what the returns leave out is marked.
create or replace function public.till_vat_receipts(p_workspace_id uuid, p_from date, p_to date)
returns table(receipt_id uuid, kind text, day date, till_name text, site_id uuid, day_open boolean, left_out boolean, percent numeric, category text,
              gross_cents bigint, net_cents bigint)
language sql stable security definer set search_path = public as $$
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
$$;

-- restates 1499
-- What the return takes of the till: the rows above that it does not leave out, one amount per day, rate and category.
create or replace function public.till_vat_amounts(p_workspace_id uuid, p_from date, p_to date)
returns table(tax_point date, percent numeric, category text, credit_note boolean, gross_cents bigint, net_cents bigint)
language sql stable security definer set search_path = public as $$
  select v.day, v.percent, v.category, v.kind = 'correction', sum(v.gross_cents)::bigint, sum(v.net_cents)::bigint
    from public.till_vat_receipts(p_workspace_id, p_from, p_to) v
   where not v.left_out
   group by 1, 2, 3, 4
  having sum(v.gross_cents) <> 0 or sum(v.net_cents) <> 0;
$$;

-- The same rows as the list beside the return shows them: one entry for each day of a till and for each correction, with its rates.
create or replace function public.till_vat_days_v1(p_workspace_id uuid, p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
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
                                       order by l.day, l.own is not null, l.number collate "C", l.till collate "C", l.left_out, l.currency)
                        from listed l where l.rates is not null), '[]'::jsonb),
    'unsplit', coalesce((select jsonb_agg(jsonb_build_object('day', r.day, 'till', coalesce(r.till_name, ''), 'number', r.number, 'currency', r.currency,
                                                             'total_cents', case when r.kind = 'correction' then -r.total_minor else r.total_minor end)
                                          order by r.day, r.number collate "C")
                           from public.till_return_receipts(p_workspace_id, p_from, p_to) r
                          where r.total_minor <> 0 and not exists (
                            select 1 from public.counter_receipt_lines l where l.workspace_id = p_workspace_id and l.receipt_id = r.id)), '[]'::jsonb))
    into v_out;
  return v_out;
end;
$$;

-- The years with a sale or a correction at the till, the newest first, on the days of the business.
create or replace function public.till_sale_years_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_tz text;
begin
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'exportData') then 'exportData' else 'viewFinances' end,
    null, 'you may not read the books');
  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz from public.workspaces w where w.id = p_workspace_id;
  return coalesce((
    with recursive sold as (
      -- from one year to the next one that has a receipt, so that a long history is not read whole
      select (select min(r.finalized_at) from public.counter_receipts r
               where r.workspace_id = p_workspace_id and r.state = 'finalized' and r.kind in ('sale', 'correction')) as at
      union all
      select (select min(r.finalized_at) from public.counter_receipts r
               where r.workspace_id = p_workspace_id and r.state = 'finalized' and r.kind in ('sale', 'correction')
                 and r.finalized_at >= (date_trunc('year', s.at at time zone v_tz) + make_interval(years => 1)) at time zone v_tz)
        from sold s where s.at is not null
    )
    select jsonb_agg(extract(year from s.at at time zone v_tz)::int order by s.at desc) from sold s where s.at is not null), '[]'::jsonb);
end;
$$;

revoke execute on function public.till_vat_receipts(uuid, date, date) from public, anon, authenticated;
revoke execute on function public.till_vat_amounts(uuid, date, date) from public, anon, authenticated;
revoke execute on function public.till_vat_days_v1(uuid, date, date) from public, anon;
grant execute on function public.till_vat_days_v1(uuid, date, date) to authenticated;
revoke execute on function public.till_sale_years_v1(uuid) from public, anon;
grant execute on function public.till_sale_years_v1(uuid) to authenticated;

select public.set_deskilo_schema_version(1547);
