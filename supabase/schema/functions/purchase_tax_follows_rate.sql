-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_tax_follows_rate(p_purchase_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select not exists (
    select 1 from (
      select l.tax_rate_percent as r, sum(l.gross_cents)::bigint as g, sum(l.net_cents)::bigint as n,
             bool_and(l.net_cents = public.vat_split_net(l.gross_cents, l.tax_rate_percent)) as each_ok
        from public.purchase_lines l
       where l.purchase_id = p_purchase_id and l.tax_rate_percent > 0
       group by l.tax_rate_percent) x
     where not x.each_ok and x.n <> public.vat_split_net(x.g, x.r));
$function$
