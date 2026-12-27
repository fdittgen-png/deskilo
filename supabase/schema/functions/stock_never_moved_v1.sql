-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_never_moved_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.stock_reader(p_workspace_id);
  return coalesce((
    select jsonb_agg(jsonb_build_object('item_id', s.id, 'variant_id', v.id,
             'variant_label', case when v.id is not null then public.stock_variant_label(v.id) end) order by s.name, s.id, v.canonical)
      from public.services s
      left join public.item_variants v on v.workspace_id = s.workspace_id and v.item_id = s.id and v.active
     where s.workspace_id = p_workspace_id and s.stockable and s.active
       and not exists (select 1 from public.item_composition_in_use(s.id, v.id, public.workspace_today(p_workspace_id)))
       -- goods that moved without naming a variant may have been any of them
       and not exists (select 1 from public.stock_movements m
                        where m.workspace_id = s.workspace_id and m.item_id = s.id
                          and (v.id is null or m.variant_id is null or m.variant_id = v.id))), '[]'::jsonb);
end
$function$
