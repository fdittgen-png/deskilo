CREATE OR REPLACE FUNCTION public.clear_accounting_credentials(p_connection_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'vault'
AS $function$
begin
  delete from vault.secrets where name like public.accounting_secret_name(p_connection_id, '') || '%';
end;
$function$
