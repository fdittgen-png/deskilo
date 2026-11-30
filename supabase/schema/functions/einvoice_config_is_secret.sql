CREATE OR REPLACE FUNCTION public.einvoice_config_is_secret(p_key text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select p_key !~ ('^(customer_)?(endpoint|auth_header|field_name|provider'
                   '|base_url|token_url|login_url|scope|legal_entity_id'
                   '|client_id|username|nip|cif)(_uat|_dev)?$');
$function$
