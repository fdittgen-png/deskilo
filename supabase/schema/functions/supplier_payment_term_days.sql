CREATE OR REPLACE FUNCTION public.supplier_payment_term_days(p_supplier_id uuid)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select s.payment_term_days from public.suppliers s
   where s.id = p_supplier_id and s.workspace_id in (select public.workspaces_permitting(array['viewFinances', 'manageBilling']));
$function$
