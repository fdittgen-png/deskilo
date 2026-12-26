-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new function that reads; no table, no right and no stored value changes, and an app of the last release never calls it)
--
-- How many sales at the till the books leave out.
--
-- The postings, the VAT return, the sales tax return and the French sales report are made from invoices. What is sold at the
-- till is in none of them. till_sales_left_out_v1 says how much that is for a period, so that each of those pages can say it.
-- It only counts: nothing is posted, and no figure of a return and no answer of the check of a period changes.
--
-- Refusals: DKN01 (no right), DKN02 (a period that ends before it begins), DKA03 (not a site of this business).

-- audience: whoever may see the finances or take the figures out, the two rights the pages that say it ask for; it tells the number
-- and the total for each currency and nothing about a single sale
--
-- One row for each currency that has a sale or a correction from p_from to p_to; no row when there is none.
--   * The days are the business's own, from midnight to midnight there.
--   * A sale counts when it was made, a correction when it was made. The total of a correction is what it takes back, above
--     zero, beside the sales and never subtracted here, as the day report states the two. Money given back is part of its
--     correction and no receipt of its own.
--   * An invoice paid at the till is left out of this count: it is in the books as the payment of that invoice.
--   * With p_issuer_site_id only the receipts of that site's tills: a correction belongs to the site of the sale it corrects.
--     A receipt without a till, or of a till without a site, goes where an invoice without a site goes.
--   * It answers also while the till is switched off: what was sold before is still missing.
create or replace function public.till_sales_left_out_v1(p_workspace_id uuid, p_from date, p_to date, p_issuer_site_id uuid default null)
returns table(currency text, sale_count bigint, sale_minor bigint, correction_count bigint, correction_minor bigint)
language plpgsql stable security definer set search_path to 'public' as $function$
#variable_conflict use_column
declare
  v_tz text;
  v_unassigned boolean;
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active')
     or not (public.has_permission(p_workspace_id, 'viewFinances') or public.has_permission(p_workspace_id, 'exportData')) then
    raise exception 'you may not read the books' using errcode = 'DKN01';
  end if;
  if p_from is null or p_to is null or p_to < p_from then
    raise exception 'a period runs from a day to a later one' using errcode = 'DKN02', detail = 'period';
  end if;
  if p_issuer_site_id is not null and not exists (select 1 from public.sites s where s.id = p_issuer_site_id and s.workspace_id = p_workspace_id) then
    raise exception 'unknown issuer' using errcode = 'DKA03', detail = 'issuer_unknown';
  end if;
  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz from public.workspaces w where w.id = p_workspace_id;
  v_unassigned := p_issuer_site_id is not null and public.period_check_takes_unassigned(p_workspace_id, p_issuer_site_id);
  return query
    select r.currency,
           count(*) filter (where r.kind = 'sale'), coalesce(sum(r.total_minor) filter (where r.kind = 'sale'), 0)::bigint,
           count(*) filter (where r.kind = 'correction'), coalesce(sum(r.total_minor) filter (where r.kind = 'correction'), 0)::bigint
      from public.counter_receipts r
      left join public.counter_receipts o on o.workspace_id = r.workspace_id and o.id = r.corrects_receipt_id
      left join public.counter_till_sessions s on s.workspace_id = r.workspace_id and s.id = coalesce(r.till_session_id, o.till_session_id)
      left join public.counter_tills t on t.workspace_id = r.workspace_id and t.id = s.till_id
     where r.workspace_id = p_workspace_id and r.state = 'finalized' and r.kind in ('sale', 'correction')
       and r.finalized_at >= p_from::timestamp at time zone v_tz
       and r.finalized_at < (p_to + 1)::timestamp at time zone v_tz
       and (p_issuer_site_id is null or t.site_id = p_issuer_site_id or (t.site_id is null and v_unassigned))
     group by r.currency
     order by r.currency;
end;
$function$;
revoke execute on function public.till_sales_left_out_v1(uuid, date, date, uuid) from public, anon;
grant execute on function public.till_sales_left_out_v1(uuid, date, date, uuid) to authenticated;
comment on function public.till_sales_left_out_v1(uuid, date, date, uuid) is
  'The sales and corrections at the till of a period, counted and added up for each currency: what the books and the returns made from invoices leave out.';

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1424);
