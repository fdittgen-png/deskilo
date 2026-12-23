-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- A room the business rents from someone else can be rented on to a customer, once its lease says so.
--   * room_rentals.open_to_customers, off for every lease there is: the business says it room by room.
--   * save_room_rental_v1 takes it last. An app that does not send it keeps what is stored; a new lease is then closed.
--   * room_rental_json returns it to those who read the leases.
--   * reservation_rental_guard lets a rental to a billing customer through while the lease says so. The room by room rule,
--     the active lease and its first and last day are asked before, as they were. A rental that is booked already keeps its
--     place when the switch goes off; a new or a moved one is refused.
-- room_audience_has does not know the switch: it also decides who sees the room, and the switch shows it to nobody.

alter table public.room_rentals add column open_to_customers boolean not null default false;
-- audience: all row readers (whoever manages the sites or reads the finances, who read the whole lease)

comment on column public.room_rentals.open_to_customers is
  'Whether the business may rent the room on to a billing customer. It lets nobody see or book the room themselves.';

-- restates 0498
CREATE OR REPLACE FUNCTION public.room_rental_json(r room_rentals)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'id', r.id, 'revision', r.revision, 'office_id', r.office_id,
    'office_name', (select o.name from public.offices o where o.id = r.office_id),
    'supplier_id', r.supplier_id,
    'supplier_name', (select s.name from public.suppliers s where s.id = r.supplier_id),
    'available_from', r.available_from, 'available_until', r.available_until,
    'cost_kind', r.cost_kind, 'cost_cents', r.cost_cents, 'period', r.period,
    'currency', r.currency, 'status', r.status, 'audience_all', r.audience_all,
    'open_to_customers', r.open_to_customers, 'document_id', r.document_id,
    'audience', coalesce((select jsonb_agg(jsonb_build_object('role_id', a.role_id, 'plan_id', a.plan_id, 'member_id', a.member_id))
                            from public.room_rental_audience a where a.rental_id = r.id), '[]'::jsonb),
    'fees', coalesce((select jsonb_agg(jsonb_build_object('unit', f.unit, 'fee_cents', f.fee_cents,
                            'role_id', f.role_id, 'plan_id', f.plan_id, 'member_id', f.member_id) order by f.unit)
                        from public.room_rental_fees f where f.rental_id = r.id), '[]'::jsonb));
$function$;
revoke execute on function public.room_rental_json(public.room_rentals) from public, anon, authenticated;

-- Dropped first: beside the new signature, a call that does not send the switch would match both. The refusals keep their
-- words and now name a code: DKN02 a value that is not accepted, DK409 a lease somebody else changed meanwhile.
drop function if exists public.save_room_rental_v1(uuid, uuid, uuid, date, date, text, bigint, text, text, uuid, int, boolean);

-- restates 0498
CREATE OR REPLACE FUNCTION public.save_room_rental_v1(p_workspace_id uuid, p_office_id uuid, p_supplier_id uuid, p_available_from date, p_available_until date, p_cost_kind text, p_cost_cents bigint, p_period text, p_status text, p_document_id uuid, p_revision integer, p_audience_all boolean DEFAULT false, p_open_to_customers boolean DEFAULT NULL::boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  o public.offices;
  l public.levels;
  r public.room_rentals;
  v_ws_country text;
  v_ws_currency text;
  v_site_country text;
begin
  perform public.room_actor(p_workspace_id);
  perform pg_advisory_xact_lock(hashtext('room-rental:' || p_workspace_id));
  select * into o from public.offices where id = p_office_id and workspace_id = p_workspace_id;
  if o.id is null then raise exception 'unknown room' using errcode = 'DKN02'; end if;
  select * into l from public.levels where id = o.level_id;
  if l.kind <> 'external' then raise exception 'a rented room sits on an external level' using errcode = 'DKN02'; end if;
  if not exists (select 1 from public.suppliers s where s.id = p_supplier_id
                  and s.workspace_id = p_workspace_id and s.status = 'active') then
    raise exception 'unknown lessor' using errcode = 'DKN02';
  end if;
  if p_document_id is not null and not exists (
      select 1 from public.workspace_documents d where d.id = p_document_id and d.workspace_id = p_workspace_id) then
    raise exception 'unknown contract document' using errcode = 'DKN02';
  end if;
  if p_available_from is null then raise exception 'say from which day the room is rented' using errcode = 'DKN02'; end if;
  if p_available_until is not null and p_available_until < p_available_from then
    raise exception 'the rental cannot end before it starts' using errcode = 'DKN02';
  end if;
  if coalesce(p_status, 'draft') not in ('draft', 'active', 'ended') then raise exception 'unknown status' using errcode = 'DKN02'; end if;
  if coalesce(p_cost_kind, 'fixed_per_period') not in ('fixed_per_period', 'per_use') then raise exception 'unknown cost kind' using errcode = 'DKN02'; end if;
  if coalesce(p_period, 'month') not in ('month', 'quarter', 'year') then raise exception 'unknown period' using errcode = 'DKN02'; end if;
  if coalesce(p_cost_cents, 0) < 0 then raise exception 'the cost cannot be negative' using errcode = 'DKN02'; end if;

  select w.country_code, w.currency_code into v_ws_country, v_ws_currency
    from public.workspaces w where w.id = p_workspace_id;
  select s.country_code into v_site_country from public.sites s where s.id = l.site_id;
  if coalesce(v_site_country, '') <> '' and upper(v_site_country) <> upper(coalesce(v_ws_country, '')) then
    raise exception 'a room in another country than the space is not supported yet' using errcode = 'DKN02';
  end if;

  select * into r from public.room_rentals where office_id = o.id for update;
  if r.id is null then
    insert into public.room_rentals
      (workspace_id, office_id, supplier_id, available_from, available_until, cost_kind, cost_cents,
       period, currency, status, document_id, audience_all, open_to_customers)
    values (p_workspace_id, o.id, p_supplier_id, p_available_from, p_available_until,
            coalesce(p_cost_kind, 'fixed_per_period'), coalesce(p_cost_cents, 0), coalesce(p_period, 'month'),
            v_ws_currency, coalesce(p_status, 'draft'), p_document_id, coalesce(p_audience_all, false),
            coalesce(p_open_to_customers, false))
    returning * into r;
  else
    if r.revision <> coalesce(p_revision, 0) then raise exception 'the rental changed meanwhile' using errcode = 'DK409'; end if;
    update public.room_rentals
       set supplier_id = p_supplier_id, available_from = p_available_from, available_until = p_available_until,
           cost_kind = coalesce(p_cost_kind, cost_kind), cost_cents = coalesce(p_cost_cents, cost_cents),
           period = coalesce(p_period, period), status = coalesce(p_status, status),
           document_id = p_document_id, audience_all = coalesce(p_audience_all, audience_all),
           open_to_customers = coalesce(p_open_to_customers, open_to_customers), revision = revision + 1
     where id = r.id returning * into r;
  end if;
  return public.room_rental_json(r);
end;
$function$;
revoke execute on function public.save_room_rental_v1(uuid, uuid, uuid, date, date, text, bigint, text, text, uuid, int, boolean, boolean) from public, anon;
grant execute on function public.save_room_rental_v1(uuid, uuid, uuid, date, date, text, bigint, text, text, uuid, int, boolean, boolean) to authenticated;

-- restates 1306
CREATE OR REPLACE FUNCTION public.reservation_rental_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_desk uuid;
  v_office uuid;
  v_level uuid;
  v_kind text;
  v_rental public.room_rentals;
  v_tz text;
  v_first date;
  v_last date;
  v_booked boolean;
begin
  if new.status not in ('reserved', 'checked_in') then return new; end if;

  v_desk := coalesce(new.desk_id, (select s.desk_id from public.seats s where s.id = new.seat_id));
  v_office := coalesce(new.office_id, (select d.office_id from public.desks d where d.id = v_desk));
  v_level := coalesce(new.level_id, (select o.level_id from public.offices o where o.id = v_office));
  select l.kind into v_kind from public.levels l where l.id = v_level;
  if v_kind is null or v_kind = 'own' then
    -- an own level may still hold a rental row (never created, but be exact)
    if v_office is null or not exists (select 1 from public.room_rentals r where r.office_id = v_office) then
      return new;
    end if;
  end if;

  if new.level_id is not null then
    raise exception 'a rented room is booked room by room, not as a whole level'
      using errcode = 'DKK48', detail = jsonb_build_object('reason', 'whole_level')::text;
  end if;
  select * into v_rental from public.room_rentals r where r.office_id = v_office;
  if v_rental.id is null or v_rental.status <> 'active' then
    raise exception 'that room is not rented'
      using errcode = 'DKK48', detail = jsonb_build_object('reason', 'not_leased')::text;
  end if;

  select w.timezone into v_tz from public.workspaces w where w.id = new.workspace_id;
  v_first := (new.starts_at at time zone v_tz)::date;
  v_last := ((new.ends_at - make_interval(secs => 1)) at time zone v_tz)::date;
  if v_first < v_rental.available_from then
    raise exception 'that room is available from %', to_char(v_rental.available_from, 'YYYY-MM-DD')
      using errcode = 'DKK48',
            detail = jsonb_build_object('reason', 'not_yet_available', 'date', v_rental.available_from)::text;
  end if;
  if v_rental.available_until is not null and v_last > v_rental.available_until then
    raise exception 'that room is available until %', to_char(v_rental.available_until, 'YYYY-MM-DD')
      using errcode = 'DKK48',
            detail = jsonb_build_object('reason', 'no_longer_available', 'date', v_rental.available_until)::text;
  end if;
  -- a rental that is booked already: the same customer, place and times, only its status changes (the customer is checked in)
  v_booked := tg_op = 'UPDATE' and old.rented and old.status in ('reserved', 'checked_in')
    and (old.member_id, old.seat_id, old.desk_id, old.office_id, old.level_id, old.starts_at, old.ends_at)
        is not distinct from
        (new.member_id, new.seat_id, new.desk_id, new.office_id, new.level_id, new.starts_at, new.ends_at);
  -- the switch counts for a rental to a billing customer alone; it is asked here and not in room_audience_has, which also
  -- decides who sees the room
  if not public.room_audience_has(v_rental.id, new.member_id)
     and not (new.rented and (v_rental.open_to_customers or v_booked)
              and exists (select 1 from public.members m where m.id = new.member_id and m.status = 'customer')) then
    raise exception 'that room is not open to you'
      using errcode = 'DKK48', detail = jsonb_build_object('reason', 'not_open_to_customer')::text;
  end if;
  return new;
end;
$function$;
revoke execute on function public.reservation_rental_guard() from public, anon, authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1321);