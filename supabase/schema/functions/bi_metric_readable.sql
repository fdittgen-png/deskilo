CREATE OR REPLACE FUNCTION public.bi_metric_readable(p_workspace_id uuid, p_metric text)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce((
    select bool_and(public.has_permission(p_workspace_id, perm))
      from jsonb_array_elements_text(public.kpi_registry() -> p_metric -> 'permissions') perm), false);
$function$
