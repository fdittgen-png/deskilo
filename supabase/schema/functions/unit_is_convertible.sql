CREATE OR REPLACE FUNCTION public.unit_is_convertible(p_workspace uuid, p_item uuid, p_unit text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_item is null
      or btrim(coalesce(p_unit, '')) = ''
      or not exists (select 1 from public.services s where s.id = p_item and s.workspace_id = p_workspace and s.stockable)
      or exists (select 1 from public.services s, public.unit_factor(p_workspace, s.id, btrim(p_unit), s.inventory_unit) f
                  where s.id = p_item and s.workspace_id = p_workspace and f.num is not null);
$function$
