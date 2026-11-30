CREATE OR REPLACE FUNCTION public.counter_offline_actor(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
begin
  v_me := public.counter_till_actor(p_workspace_id);
  if not public.feature_effective(p_workspace_id, 'counterOfflineCash') then
    raise exception 'selling offline is off in this business' using errcode = 'DKG01';
  end if;
  return v_me;
end;
$function$
