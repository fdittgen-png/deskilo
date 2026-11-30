CREATE OR REPLACE FUNCTION public.supplier_next_number(p_workspace_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform pg_advisory_xact_lock(hashtextextended('supplier_number:' || p_workspace_id::text, 0));
  return (select (coalesce(max(s.supplier_number::bigint), 0) + 1)::text
            from public.suppliers s
           where s.workspace_id = p_workspace_id and s.supplier_number ~ '^[0-9]{1,15}$');
end;
$function$
