CREATE OR REPLACE FUNCTION public.stock_hu_require(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.feature_effective(p_workspace_id, 'stockHandlingUnits') then
    perform public.refuse('DKG01', null, 'handling units are off in this business');
  end if;
end;
$function$
