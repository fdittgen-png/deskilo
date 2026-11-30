CREATE OR REPLACE FUNCTION public.bank_account_keys(p_account bank_accounts)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select array(select distinct k from unnest(
    array[public.bank_account_key(p_account.name), public.bank_account_key(p_account.iban)]
    || array(select public.bank_account_key(x) from unnest(p_account.identifiers) x)
    || array(select public.bank_account_key(x) from unnest(p_account.aliases) x)) k where k <> '');
$function$
