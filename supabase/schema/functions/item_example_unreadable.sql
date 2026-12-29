-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_example_unreadable(p_workspace_id uuid, p_draft jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(x.field order by x.place, x.ord), '[]'::jsonb)
    from (select 1 as place, 0::bigint as ord, 'price' as field
           where coalesce(p_draft ->> 'price_cents', '0') !~ '^[0-9]{1,15}$'
          union all
          select 2, 0, 'variant.price' where coalesce(p_draft #>> '{variant,price_cents}', '0') !~ '^[0-9]{1,15}$'
          union all
          select 3, u.ord, format('units[%s].%s', u.ord - 1, k.name)
            from jsonb_array_elements(p_draft -> 'units') with ordinality u (e, ord)
           cross join (values ('factor_num'), ('factor_den'), ('price_cents')) k (name)
           where coalesce(u.e ->> 'unit', '') <> ''
             and case when k.name = 'price_cents' then coalesce(u.e ->> k.name, '0') !~ '^[0-9]{1,15}$'
                      else coalesce(public.item_example_whole(u.e -> k.name), 0) = 0 end
          union all
          select 4, 0, 'cost' where jsonb_typeof(p_draft -> 'cost') = 'object'
             and (public.item_example_whole(p_draft #> '{cost,minor}') is null
                  or coalesce(public.item_example_whole(p_draft #> '{cost,num}'), 0) = 0
                  or coalesce(public.item_example_whole(p_draft #> '{cost,den}'), 0) = 0)
             and public.has_permission(p_workspace_id, 'viewFinances')
          union all
          select 5, 0, 'vat_rate_id' where nullif(p_draft ->> 'vat_rate_id', '') is not null
             and not exists (select 1 from public.vat_rates r where r.workspace_id = p_workspace_id and r.id::text = p_draft ->> 'vat_rate_id')
          union all
          select 6, c.ord, format('components[%s]', c.ord - 1)
            from jsonb_array_elements(p_draft -> 'components') with ordinality c (e, ord)
           where coalesce(c.e ->> 'quantity', '') !~ '^[0-9]{1,12}(\.[0-9]{1,6})?$'
              or coalesce(c.e ->> 'waste_percent', '0') !~ '^[0-9]{1,3}(\.[0-9]{1,6})?$'
              or c.e ->> 'item_id' = p_draft ->> 'item_id'
              or not exists (select 1 from public.services s where s.workspace_id = p_workspace_id and s.id::text = c.e ->> 'item_id')) x
$function$
