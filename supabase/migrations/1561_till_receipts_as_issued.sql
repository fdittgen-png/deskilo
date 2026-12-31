-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new function for apps, till_receipts_issued_v1; nothing restated)
--
-- The receipts of a till as issued, for the registers beside the VAT return.
--   * till_vat_days_v1 tells the till by its closed days, with the number of the close. A register of issued documents asks for the numbers
--     of the receipts: the first and the last of a day, and no number between them that is not one of them.
--   * A run is the sales of one day of the business with consecutive numbers of one series. A number that a correction, a payment of an
--     invoice, a sale the return leaves out or a receipt without its lines took ends it. A correction is an entry of its own.
--   * The amounts are the rows of till_vat_receipts, which the return adds up as well, so the registers and the return cannot disagree.

-- The sales of the days asked for as runs of consecutive numbers, each correction by itself with the receipt it corrects, with base and total at each
-- rate; what the return leaves out is marked, and a receipt that keeps no lines is named with its sum.
create or replace function public.till_receipts_issued_v1(p_workspace_id uuid, p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_out jsonb;
  v_tz text;
  v_suffix text;
begin
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'exportData') then 'exportData' else 'viewFinances' end,
    null, 'you may not read the books');
  if p_from is null or p_to is null or p_to < p_from then
    raise exception 'a period runs from a day to a later one' using errcode = 'DKN02', detail = 'period';
  end if;
  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz from public.workspaces w where w.id = p_workspace_id;
  -- a suffix may hold digits of its own, which count nothing
  select coalesce((select s.suffix from public.number_sequences s where s.workspace_id = p_workspace_id and s.journal = 'receipt'), '') into v_suffix;
  with sold as materialized (
    select v.receipt_id, v.kind = 'correction' as correction, v.day, v.left_out, v.percent, v.category, v.gross_cents, v.net_cents, r.number, r.currency,
           coalesce(o.number, '') as corrects, (o.finalized_at at time zone v_tz)::date as corrected_on
      from public.till_vat_receipts(p_workspace_id, p_from, p_to) v
      join public.counter_receipts r on r.workspace_id = p_workspace_id and r.id = v.receipt_id
      left join public.counter_receipts o on o.workspace_id = r.workspace_id and o.id = r.corrects_receipt_id
  ), counted as (
    -- the last digits of a number count, everything else in it is its series
    select d.*, substring(d.bare from '([0-9]+)[^0-9]*$')::numeric as place, regexp_replace(d.bare, '[0-9]+([^0-9]*)$', '#\1') as series
      from (select distinct s.receipt_id, s.correction, s.day, s.left_out, s.currency, s.number, s.corrects, s.corrected_on,
                   case when v_suffix <> '' and right(s.number, length(v_suffix)) = v_suffix then left(s.number, -length(v_suffix)) else s.number end as bare
              from sold s) d
  ), run as (
    -- in a run without a gap the number less its rank stays the same
    select c.*, case when c.correction or c.place is null then c.receipt_id::text
                     else (c.place - row_number() over (partition by c.correction, c.day, c.left_out, c.currency, c.series order by c.place, c.number collate "C"))::text
                end as island
      from counted c
  ), entries as (
    select r.day, r.left_out, r.currency, r.series, r.island, min(r.place) as place, count(*) as receipts, max(r.corrects) as corrects, max(r.corrected_on) as corrected_on,
           (array_agg(r.number order by r.place, r.number collate "C"))[1] as first,
           (array_agg(r.number order by r.place desc, r.number collate "C" desc))[1] as last
      from run r group by 1, 2, 3, 4, 5
  ), rated as (
    select r.day, r.left_out, r.currency, r.series, r.island, s.percent, s.category, sum(s.net_cents)::bigint as net, sum(s.gross_cents)::bigint as gross
      from run r join sold s on s.receipt_id = r.receipt_id
     group by 1, 2, 3, 4, 5, 6, 7 having sum(s.net_cents) <> 0 or sum(s.gross_cents) <> 0
  ), told as (
    select x.day, x.left_out, x.currency, x.series, x.island,
           jsonb_agg(jsonb_build_object('percent', x.percent, 'category', x.category, 'net_cents', x.net, 'gross_cents', x.gross)
                     order by x.percent desc, x.category collate "C") as rates
      from rated x group by 1, 2, 3, 4, 5
  )
  select jsonb_build_object(
    'currency', (select upper(w.currency_code) from public.workspaces w where w.id = p_workspace_id),
    'entries', coalesce((
      select jsonb_agg(jsonb_build_object('day', e.day, 'first', e.first, 'last', e.last, 'receipts', e.receipts, 'currency', e.currency, 'left_out', e.left_out,
                                          'corrects', e.corrects, 'corrected_on', e.corrected_on, 'rates', t.rates)
                       order by e.day, e.series collate "C", e.place, e.first collate "C")
        from entries e
        join told t on (t.day, t.left_out, t.currency, t.series, t.island) = (e.day, e.left_out, e.currency, e.series, e.island)), '[]'::jsonb),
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

revoke execute on function public.till_receipts_issued_v1(uuid, date, date) from public, anon;
grant execute on function public.till_receipts_issued_v1(uuid, date, date) to authenticated;

select public.set_deskilo_schema_version(1561);
