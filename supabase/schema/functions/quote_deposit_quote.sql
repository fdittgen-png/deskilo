-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.quote_deposit_quote(p_workspace_id uuid, p_quote_id uuid)
 RETURNS customer_quotes
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_q public.customer_quotes;
begin
  -- the order first, as invoicing it takes its row before the quote's
  perform 1 from public.customer_orders o
    where o.workspace_id = p_workspace_id and o.origin_quote_id = p_quote_id order by o.id for update;
  select * into v_q from public.customer_quotes
   where id = p_quote_id and workspace_id = p_workspace_id for update;
  if v_q.id is null then perform public.refuse('DKQ01', null, 'unknown quote'); end if;
  if not public.quote_deposit_supported(p_workspace_id) then
    perform public.refuse('DKQ18', jsonb_build_object('reason', case when public.received_deposit_supported(p_workspace_id) then 'received_only' else 'country' end, 'country',
      (select upper(btrim(coalesce(w.country_code, ''))) from public.workspaces w where w.id = p_workspace_id)),
      'a deposit invoice on a quote is not known in the country of this business');
  end if;
  if exists (select 1 from public.customer_quote_conversions c where c.quote_id = v_q.id)
     or exists (select 1 from public.customer_orders o where o.origin_quote_id = v_q.id and o.status = 'invoiced') then
    perform public.refuse('DKQ03', null, 'this quote was already invoiced');
  end if;
  if v_q.status <> 'accepted' then
    perform public.refuse('DKQ03', null, 'a deposit is asked on an accepted quote');
  end if;
  if (public.quote_deposit_standing(v_q.id)).id is not null then
    perform public.refuse('DKQ03', null, 'this quote has a deposit already');
  end if;
  return v_q;
end
$function$
