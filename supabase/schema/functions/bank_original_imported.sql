CREATE OR REPLACE FUNCTION public.bank_original_imported(p_name text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.bank_statements s
      join public.members m on m.id = s.imported_by_member_id
     where s.workspace_id = public.bank_original_workspace(p_name)
       and s.source_sha256 = split_part(p_name, '/', 2)
       and m.user_id = auth.uid());
$function$
