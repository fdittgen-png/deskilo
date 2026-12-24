-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_own_limit_in_document(p_purchase_id uuid, p_member_id uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
      when d.currency = w.currency_code or m.minor = 0 then m.minor
      when x.rate is null then 0
      -- the division is cut after some decimals, so the amount found and the one before it are asked again; an app
      -- counts exactly up to the number at the end
      else least(case when round(c.cents * f.factor) < m.minor then c.cents + 1
                      when round((c.cents - 1) * f.factor) >= m.minor then c.cents - 1
                      else c.cents end, 9007199254740991)::bigint end
    from public.purchase_documents d
    join public.workspaces w on w.id = d.workspace_id
    cross join lateral (select public.workspace_limit_minor(d.workspace_id, 'purchase.single_approval_below_units') as minor) m
    left join public.document_exchange_rates x
      on x.workspace_id = d.workspace_id and x.document_kind = 'purchase' and x.document_id = d.id
     and x.currency = d.currency and x.functional_currency = w.currency_code
     and public.rate_counts_for_limit(x, p_member_id)
    cross join lateral (select x.rate * power(10::numeric, public.currency_minor_digits(w.currency_code)
                                                           - public.currency_minor_digits(d.currency)) as factor) f
    -- an amount is rounded, so it reaches the limit half a smallest unit before it
    cross join lateral (select ceil((m.minor - 0.5) / f.factor) as cents) c
   where d.id = p_purchase_id;
$function$
