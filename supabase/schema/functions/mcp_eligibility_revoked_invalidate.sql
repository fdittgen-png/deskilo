CREATE OR REPLACE FUNCTION public.mcp_eligibility_revoked_invalidate()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if old.status = 'active' and new.status = 'revoked' then
    if coalesce(current_setting('deskilo.mcp_eligibility_renewal', true), '') = new.local_user_id::text
       and old.expires_at > now() then
      return new;
    end if;
    perform public.mcp_invalidate_consent(new.local_user_id, null, null, 'eligibility_revoked', 'system');
  end if;
  return new;
end;
$function$
