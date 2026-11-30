CREATE OR REPLACE FUNCTION public.customer_quotes_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.customer_quotes_readable(p_workspace_id) then
    raise exception 'reading quotes needs the right to issue or read finances' using errcode = 'DKN01';
  end if;
  return coalesce((select jsonb_agg(public.customer_quote_json(q) order by q.created_datetime desc, q.id)
                     from public.customer_quotes q where q.workspace_id = p_workspace_id), '[]'::jsonb);
end
$function$
