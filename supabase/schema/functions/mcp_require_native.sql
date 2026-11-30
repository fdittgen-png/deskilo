CREATE OR REPLACE FUNCTION public.mcp_require_native()
 RETURNS void
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if public.mcp_is_delegated() then raise exception 'connections are managed in the Deskilo app'; end if;
  if not public.personal_native_session() then raise exception 'identity_session_refused'; end if;
end;
$function$
