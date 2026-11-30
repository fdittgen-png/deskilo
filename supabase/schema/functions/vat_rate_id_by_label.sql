CREATE OR REPLACE FUNCTION public.vat_rate_id_by_label(p_workspace_id uuid, p_label text)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select r.id from public.vat_rates r
   where r.workspace_id = p_workspace_id and p_label is not null and r.label = p_label
   order by r.created_at limit 1;
$function$
