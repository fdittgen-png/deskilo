CREATE OR REPLACE FUNCTION public.payment_used_cents(p_ledger uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(sum(amount_cents), 0)::bigint
    from public.invoice_match_payments where payment_ledger_id = p_ledger;
$function$
