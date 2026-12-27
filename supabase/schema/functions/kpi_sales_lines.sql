-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_sales_lines(p_workspace_id uuid, p_from text, p_to text)
 RETURNS TABLE(invoice_id uuid, member_id uuid, period text, currency text, kind text, label text, gross bigint, net bigint, charge_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select i.id, i.member_id, i.period, upper(coalesce(i.currency, w.currency_code)), coalesce(nullif(l ->> 'kind', ''), 'other'),
         btrim(coalesce(l ->> 'label', '')), (l ->> 'amount_cents')::bigint,
         coalesce((l ->> 'net_cents')::bigint,
                  case when (l ->> 'vat_percent') ~ '^[0-9]+(\.[0-9]+)?$'
                       then public.vat_split_net((l ->> 'amount_cents')::bigint, (l ->> 'vat_percent')::numeric) end),
         case when l ->> 'reservation_charge_id' ~ '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$'
              then (l ->> 'reservation_charge_id')::uuid end
    from public.invoices i
    join public.workspaces w on w.id = i.workspace_id
    cross join lateral jsonb_array_elements(case when jsonb_typeof(i.lines) = 'array' then i.lines else '[]'::jsonb end) l
   where i.workspace_id = p_workspace_id and i.voided_at is null and i.kind <> 'settlement' and i.period between p_from and p_to
     and coalesce(l ->> 'kind', '') not in ('payment', 'expense', 'settled_invoice')
$function$
