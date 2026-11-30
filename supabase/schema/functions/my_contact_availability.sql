CREATE OR REPLACE FUNCTION public.my_contact_availability()
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  return public.account_audience_of(auth.uid(), 'reachability') = 'signed_in';
end;
$function$
