CREATE OR REPLACE FUNCTION public.my_guest_participations()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  return coalesce((
    select jsonb_agg(public.guest_participation_self_view(p) order by p.starts_at desc, p.id desc)
      from (select * from public.guest_participations
             where guest_user_id = auth.uid()
             order by starts_at desc, id desc limit 200) p), '[]'::jsonb);
end;
$function$
