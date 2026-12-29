-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_group_preview_rows(p_workspace_id uuid, p_rows jsonb[])
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with sees as (
    select public.has_permission(p_workspace_id, 'manageServices') and public.has_permission(p_workspace_id, 'viewFinances') as money
  ), named as (
    select r, row_number() over (order by array_position(array['cannot', 'changes', 'keeps_own'], r ->> 'what'),
                                          lower(r ->> 'item'), r ->> 'item_id', array_position(public.item_group_params(), r ->> 'parameter')) as n
      from unnest(p_rows) r
  ), told as (
    select n, case
        when public.item_group_param_finance(r ->> 'parameter') and not (select money from sees)
          then (r - 'old' - 'new') || '{"hidden": true}'::jsonb
        when r ->> 'parameter' in ('vat_rate_id', 'default_purchase_vat_rate_id') then r || jsonb_build_object(
          'old', (select jsonb_build_object('name', v.label, 'percent', trim_scale(v.percent)) from public.vat_rates v where v.workspace_id = p_workspace_id and v.id::text = r ->> 'old'),
          'new', (select jsonb_build_object('name', v.label, 'percent', trim_scale(v.percent)) from public.vat_rates v where v.workspace_id = p_workspace_id and v.id::text = r ->> 'new'))
        when r ->> 'parameter' = 'till_category' then r || jsonb_build_object(
          'old', (select jsonb_build_object('name', c.name) from public.till_categories c where c.workspace_id = p_workspace_id and c.code = r ->> 'old'),
          'new', (select jsonb_build_object('name', c.name) from public.till_categories c where c.workspace_id = p_workspace_id and c.code = r ->> 'new'))
        when r ->> 'parameter' in ('inventory_unit', 'default_purchase_unit', 'default_sale_unit', 'default_receive_unit') then r || jsonb_build_object(
          'old', (select jsonb_build_object('code', u.code, 'name', u.label) from public.workspace_units u where u.workspace_id = p_workspace_id and u.code = r ->> 'old'),
          'new', (select jsonb_build_object('code', u.code, 'name', u.label) from public.workspace_units u where u.workspace_id = p_workspace_id and u.code = r ->> 'new'))
        when r ->> 'parameter' = 'deposit_item_id' then r || jsonb_build_object(
          'old', (select jsonb_build_object('name', s.name) from public.services s where s.workspace_id = p_workspace_id and s.id::text = r ->> 'old'),
          'new', (select jsonb_build_object('name', s.name) from public.services s where s.workspace_id = p_workspace_id and s.id::text = r ->> 'new'))
        else r end as line
      from named where n <= 200
  )
  select jsonb_build_object('rows', coalesce((select jsonb_agg(line order by n) from told), '[]'::jsonb),
                            'rows_left', greatest(coalesce(array_length(p_rows, 1), 0) - 200, 0));
$function$
