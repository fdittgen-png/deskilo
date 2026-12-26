-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_sales_left_out_v1(p_workspace_id uuid, p_from date, p_to date, p_issuer_site_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(currency text, sale_count bigint, sale_minor bigint, correction_count bigint, correction_minor bigint)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
