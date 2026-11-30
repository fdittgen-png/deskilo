CREATE OR REPLACE FUNCTION public.bi_batch_limit(p_workspace_id uuid)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when public.is_member_of(p_workspace_id)
              then coalesce((public.setting_value(p_workspace_id, 'bi.batch_max_requests') #>> '{}')::int, 60)
              else 60 end;
$function$
