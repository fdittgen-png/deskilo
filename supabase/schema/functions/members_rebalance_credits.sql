CREATE OR REPLACE FUNCTION public.members_rebalance_credits()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_at timestamptz;
begin
  for v_at in
    select min(r.starts_at)
      from public.member_credit_uses u
      join public.reservations r on r.id = u.reservation_id
     where r.member_id = coalesce(new.member_id, old.member_id)
       and u.released_at is null
     group by date_trunc('month', r.starts_at)
  loop
    perform public.rebalance_member_credits(coalesce(new.member_id, old.member_id), v_at, null);
  end loop;
  return null;
end $function$
