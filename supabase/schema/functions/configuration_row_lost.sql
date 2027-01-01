-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_row_lost(p_workspace_id uuid, p_entity text, p_name text, p_currency text, p_op text, p_missing jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('entity', p_entity,
      'code', case m when 'price' then 'currency' when 'no_price' then 'price' when 'vat_rate' then 'vat_rate' when 'purchase_vat_rate' then 'vat_rate' when 'rate' then 'country' else 'unlinked' end,
      'name', p_name, 'field', case m when 'no_price' then 'price' else m end,
      'reason', case m
        when 'price' then format('the configuration is priced in %s and this business in %s; give it a price here', p_currency,
          (select currency_code from public.workspaces where id = p_workspace_id))
        when 'no_price' then 'the configuration states no price; give it one here'
        when 'rate' then 'its tax rates are those of another country; state them here'
        when 'vat_rate' then 'this business has no such tax rate' when 'purchase_vat_rate' then 'this business has no such tax rate'
        else 'what it refers to did not arrive; choose it here' end) order by n), '[]'::jsonb)
    from jsonb_array_elements_text(p_missing) with ordinality x(m, n)
   where p_op <> 'clash' and (p_op in ('add', 'refuse') or m in ('price', 'no_price', 'activities', 'covers', 'service'))
$function$
