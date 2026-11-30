CREATE OR REPLACE FUNCTION public.purchase_credit_paid(p_credit_id uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(sum(a.amount_cents), 0)::bigint
    from public.purchase_obligations o
    join public.purchase_settlement_allocations a
      on a.workspace_id = o.workspace_id and a.obligation_id = o.id
   where o.legacy_member_credit_id = p_credit_id;
$function$
