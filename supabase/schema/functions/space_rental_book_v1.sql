-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.space_rental_book_v1(p_workspace_id uuid, p_request_id uuid, p_customer_id uuid, p_office_id uuid, p_level_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_id uuid;
  v_amount int;
begin
  -- who may, before the request is looked up
  perform public.space_rental_gate(p_workspace_id, null);
  if num_nonnulls(p_office_id, p_level_id) <> 1 or p_ends_at <= p_starts_at then
    raise exception 'one office or one level, and an end after the start' using errcode = 'DKK41';
  end if;
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'space_rental_book',
    md5(jsonb_build_array(p_customer_id, p_office_id, p_level_id, p_starts_at, p_ends_at)::text));
  if v_done is not null then return v_done; end if;
  perform public.space_rental_customer_check(p_workspace_id, p_customer_id);
  if not exists (select 1 from public.offices o where o.id = p_office_id and o.workspace_id = p_workspace_id)
     and not exists (select 1 from public.levels l where l.id = p_level_id and l.workspace_id = p_workspace_id) then
    raise exception 'the place is not of this business' using errcode = 'DKK41';
  end if;
  insert into public.reservations (workspace_id, member_id, office_id, level_id, starts_at, ends_at, status, rented)
  values (p_workspace_id, p_customer_id, p_office_id, p_level_id, p_starts_at, p_ends_at, 'reserved', true)
  returning id into v_id;
  -- the charge trigger priced it from the place's fees; none for this length refuses the rental whole
  select c.amount_cents into v_amount from public.reservation_charges c
   where c.reservation_id = v_id and c.reversed_at is null;
  if v_amount is null then
    raise exception 'the place has no rental price for this length' using errcode = 'DKK38',
      detail = 'space_rental_no_fee';
  end if;
  return public.command_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('reservation_id', v_id, 'amount_cents', v_amount));
end;
$function$
