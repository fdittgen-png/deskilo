CREATE OR REPLACE FUNCTION public.instance_operator_require(p_change boolean)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if not public.is_instance_operator() then
    raise exception 'only the instance operator manages the installation''s assistants';
  end if;
  if p_change and coalesce(auth.jwt()->>'aal', 'aal1') <> 'aal2' then
    raise exception 'confirm with your second factor first';
  end if;
end;
$function$
