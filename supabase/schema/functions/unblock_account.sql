CREATE OR REPLACE FUNCTION public.unblock_account(p_user uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  delete from public.account_blocks where blocker = auth.uid() and blocked = p_user;
end;
$function$
