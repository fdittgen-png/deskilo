CREATE OR REPLACE FUNCTION public.close_space_inquiry(p_inquiry uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if public.inquiry_role(p_inquiry) is null then raise exception 'inquiry unavailable'; end if;
  update public.space_inquiries set closed_at = coalesce(closed_at, now()) where id = p_inquiry;
end;
$function$
