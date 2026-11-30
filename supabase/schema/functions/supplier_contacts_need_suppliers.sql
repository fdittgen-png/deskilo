CREATE OR REPLACE FUNCTION public.supplier_contacts_need_suppliers(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.feature_effective(p_workspace_id, 'supplyExpenses') then
    raise exception 'supplier management is switched off in this space' using errcode = 'DKN01';
  end if;
end;
$function$
