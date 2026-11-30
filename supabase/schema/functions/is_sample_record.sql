CREATE OR REPLACE FUNCTION public.is_sample_record(p_table text, p_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.sample_data_records s
                  where s.table_name = p_table and s.record_id = p_id);
$function$
