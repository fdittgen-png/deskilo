CREATE OR REPLACE FUNCTION public.set_contact_availability(p_available boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  perform public.write_account_audience(auth.uid(), 'reachability',
    case when coalesce(p_available, false) then 'signed_in' else 'my_spaces' end, null);
end;
$function$
