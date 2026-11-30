CREATE OR REPLACE FUNCTION public.workspace_lacks_region(p_workspace_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce('seller_region' = any(public.invoice_region_missing(
           jsonb_build_object('subdivision', coalesce(w.invoice_legal ->> 'subdivision', '')),
           '{"country": "-"}'::jsonb, w.country_code)), false)
    from public.workspaces w where w.id = p_workspace_id
$function$
