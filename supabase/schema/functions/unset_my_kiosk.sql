CREATE OR REPLACE FUNCTION public.unset_my_kiosk(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_count int;
begin
  update public.members
     set is_kiosk = false
   where workspace_id = p_workspace_id
     and user_id = auth.uid()
     and is_kiosk;
  get diagnostics v_count = row_count;
  if v_count = 0 then raise exception 'not a kiosk of this workspace'; end if;
end;
$function$
