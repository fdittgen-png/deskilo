CREATE OR REPLACE FUNCTION public.workspace_public_defaults(p_workspace uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
 select jsonb_build_object(
  'host_type', case when coalesce(w.invoice_legal->>'seller_kind','')='association'
   then 'association' else 'company' end,
  'address', coalesce(nullif(btrim(w.address),''),
   concat_ws(', ', nullif(btrim(w.street),''),
    nullif(concat_ws(' ', nullif(btrim(w.postal_code),''), nullif(btrim(w.city),'')),''))))
 from public.workspaces w where w.id=p_workspace;
$function$
