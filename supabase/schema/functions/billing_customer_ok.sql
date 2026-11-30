CREATE OR REPLACE FUNCTION public.billing_customer_ok(p_workspace uuid, p_subject uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.members m
                  where m.id = p_subject and m.workspace_id = p_workspace
                    and m.status in ('active', 'paused', 'customer') and not m.is_kiosk);
$function$
