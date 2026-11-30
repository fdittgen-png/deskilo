CREATE OR REPLACE FUNCTION public.organisation_feature_check(p_head uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not coalesce(public.feature_effective(p_head, 'organisation'), false) then
    raise exception 'the organisation is off in this business' using errcode = '55000';
  end if;
end;
$function$
