-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sales_contribution_draft_net(p_workspace_id uuid, p_line jsonb, p_currency text, p_on date)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when p_line ->> 'supply' <> 'goods' or nullif(p_line ->> 'item_id', '') is not null then
           (case when p_line ->> 'basis' = 'gross' then public.counter_line_compute(p_workspace_id, x.line, 1, p_currency, p_on)
                 else public.standalone_invoice_line_v1(x.line, 1, p_currency, 0, '', p_on) end
            #>> '{line,commercial,amounts,net_minor}')::bigint end
    -- the words of a line change nothing about its amount: one without a description still has a net sale
    from (select p_line || jsonb_build_object('description', '-',
                   'supply', case when p_line ->> 'supply' = 'goods' then 'general' else p_line ->> 'supply' end) as line) x;
$function$
