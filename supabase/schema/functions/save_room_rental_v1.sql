-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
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
$function$
