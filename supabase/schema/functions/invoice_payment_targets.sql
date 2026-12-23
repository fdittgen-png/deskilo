-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_payment_targets(p_workspace_id uuid)
 RETURNS TABLE(payer_id uuid, grouped boolean, invoice_id uuid, owed_cents bigint, from_cents bigint, to_cents bigint, signed_from bigint, is_last boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select i.id, false, i.id, i.total_cents::bigint, 0::bigint, null::bigint, 0::bigint, true
    from public.invoices i
   where i.workspace_id = p_workspace_id and coalesce(i.kind, '') <> 'settlement' and i.voided_at is null
  union all
  select y.payer_id, true, y.invoice_id, y.total, y.upto - greatest(y.total, 0), y.upto, y.signed - y.total,
         y.total > 0 and y.n = max(y.n) filter (where y.total > 0) over (partition by y.payer_id)
    from (select st.id as payer_id, x.invoice_id, x.total, x.n,
                 (sum(greatest(x.total, 0)) over w)::bigint as upto, (sum(x.total) over w)::bigint as signed
            from public.invoices st
            cross join lateral (
              select nullif(e ->> 'invoice_id', '')::uuid as invoice_id, coalesce((e ->> 'total_cents')::numeric::bigint, 0) as total, n
                from jsonb_array_elements(case when jsonb_typeof(st.settles) = 'array' then st.settles else '[]'::jsonb end) with ordinality z(e, n)) x
           where st.workspace_id = p_workspace_id and st.kind = 'settlement' and st.voided_at is null and x.invoice_id is not null
          window w as (partition by st.id order by x.n rows between unbounded preceding and current row)) y;
$function$
