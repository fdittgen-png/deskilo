CREATE OR REPLACE FUNCTION public.bi_views_list(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.bi_views_gate(p_workspace_id);
  return coalesce((
    select jsonb_agg(public.bi_view_json(v) order by v.scope, lower(v.name))
      from public.bi_views v
     where v.workspace_id = p_workspace_id
       and (v.scope = 'workspace' or v.user_id = auth.uid())), '[]'::jsonb);
end;
$function$
