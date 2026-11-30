CREATE OR REPLACE FUNCTION public.mark_account_group_read(p_group uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  update public.account_group_members set last_read_at = now()
   where group_id = p_group and user_id = auth.uid() and left_at is null;
end;
$function$
