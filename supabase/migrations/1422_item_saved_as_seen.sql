-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (no table right is taken away: an app of the last release writes the row of services directly and goes on as before; what it changes is
--  noted like every other change, so a form of a newer app sees it)
--
-- Two people who change the same item do not undo each other.
--
--   * save_service_v1 saves the changed values of one item. The form names what it showed for each of them; when one is different by now,
--     nothing is written and the refusal (DK409) names each such value, what it is now, when it was changed and by whom.
--   * Compared are the values that were seen, one by one, not a counter of the whole item: two people who change different values both
--     succeed, and a change to what is stored already is simply done.
--   * services.value_changes notes for each of these values when it was changed last and by whom. The stamp of the row could not say it:
--     it names whoever touched the item last, also for another value.
--   * An item that is there is corrected and archived with the services switched off too, as the direct write allows it.

-- ── who changed which value ─────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers
-- (an account id and a time, as the row's own stamps show them already; a name is only said by the save, to who may see the person)
alter table public.services add column if not exists value_changes jsonb not null default '{}'::jsonb;
comment on column public.services.value_changes is
  'For each value an item is saved with: when it was changed last (at) and by which account (by). Written by the database alone.';

-- The values of an item that save_service_v1 saves, under the names of their columns.
create or replace function public.service_saved_columns()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select array['name', 'price_cents', 'active', 'vat_rate_id', 'supply_class',
               'description', 'duration_minutes', 'category_id', 'is_public',
               'offer_unit', 'offer_resource', 'offer_party_size', 'offer_eligibility', 'offer_fees_cents',
               'offered_as', 'usual_capacity', 'level', 'room_kind', 'delivery', 'session_join',
               'session_buffer_before_minutes', 'session_buffer_after_minutes', 'session_step_minutes', 'session_deposit_percent',
               'promo_price_cents', 'promo_from', 'promo_until'];
$function$;
revoke execute on function public.service_saved_columns() from public, anon, authenticated;
comment on function public.service_saved_columns() is 'The values of an item that save_service_v1 saves, under the names of their columns.';

-- Notes who changed which value of an item, whatever writes it; what a caller sends for the note itself is not taken.
create or replace function public.services_value_changes()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_old jsonb;
  v_new jsonb;
  v_changes jsonb;
begin
  if tg_op = 'INSERT' then
    new.value_changes := '{}'::jsonb;
    return new;
  end if;
  v_old := to_jsonb(old);
  v_new := to_jsonb(new);
  select jsonb_object_agg(c, jsonb_build_object('at', now(), 'by', auth.uid())) into v_changes
    from unnest(public.service_saved_columns()) c
   where v_new -> c is distinct from v_old -> c;
  new.value_changes := old.value_changes || coalesce(v_changes, '{}'::jsonb);
  return new;
end;
$function$;
revoke execute on function public.services_value_changes() from public, anon, authenticated;
comment on function public.services_value_changes() is 'Notes on an item when each of its values was changed last and by whom.';

-- after the rules that settle a value (category, unit, room kind) in the order of the names
create or replace trigger services_value_changes before insert or update on public.services
  for each row execute function public.services_value_changes();

-- ── the save ────────────────────────────────────────────────────────────────────────────────────────────────
-- Saves the changed values (p_changes) of one item when each of them is still what the form showed (p_seen).
create or replace function public.save_service_v1(p_workspace_id uuid, p_service_id uuid, p_request_id uuid, p_seen jsonb, p_changes jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_columns constant text[] := public.service_saved_columns();
  v_key text;
  v_digest text;
  v_done jsonb;
  v_row public.services;
  v_now jsonb;
  v_seen public.services;
  v_new public.services;
  v_was jsonb;
  v_will jsonb;
  v_moved jsonb := '[]'::jsonb;
  v_result jsonb;
begin
  -- whoever may write the row directly: an owner, or a person with the right to the services; never an assistant
  if public.mcp_is_delegated() or not public.is_owner_of(p_workspace_id) then
    perform public.command_actor(p_workspace_id, 'manageServices', null, 'not allowed to change a service');
  end if;
  if p_request_id is null then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  if coalesce(jsonb_typeof(p_changes), '') <> 'object' or p_changes = '{}'::jsonb then
    perform public.stock_config_refuse('changes', 'malformed');
  end if;
  if coalesce(jsonb_typeof(p_seen), '') <> 'object' then
    perform public.stock_config_refuse('seen', 'malformed');
  end if;
  for v_key in select jsonb_object_keys(p_changes) loop
    if not (v_key = any (v_columns)) then
      perform public.stock_config_refuse(v_key, 'unknown');
    end if;
    if not p_seen ? v_key then
      perform public.stock_config_refuse(v_key, 'seen_missing');
    end if;
  end loop;
  for v_key in select jsonb_object_keys(p_seen) loop
    if not p_changes ? v_key then
      perform public.stock_config_refuse(v_key, 'not_changed');
    end if;
  end loop;

  v_digest := md5('service_save|' || p_service_id::text || '|' || p_seen::text || '|' || p_changes::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'service_save', v_digest);
  if v_done is not null then
    return v_done;
  end if;
  select * into v_row from public.services s where s.id = p_service_id and s.workspace_id = p_workspace_id for update;
  if v_row.id is null then
    raise exception 'not a service of this business' using errcode = 'DKG04';
  end if;

  -- both sides are read as values of the columns, so a date, a number or an id is compared as what it is and not as it was typed
  v_now := to_jsonb(v_row);
  v_seen := v_row;
  v_new := v_row;
  for v_key in select jsonb_object_keys(p_changes) loop
    begin
      v_seen := jsonb_populate_record(v_seen, jsonb_build_object(v_key, nullif(p_seen -> v_key, '""'::jsonb)));
      v_new := jsonb_populate_record(v_new, jsonb_build_object(v_key, nullif(p_changes -> v_key, '""'::jsonb)));
    exception when data_exception then
      perform public.stock_config_refuse(v_key, 'malformed');
    end;
  end loop;
  v_new.name := btrim(v_new.name);
  v_was := to_jsonb(v_seen);
  v_will := to_jsonb(v_new);
  foreach v_key in array array['name', 'price_cents', 'active', 'supply_class', 'is_public'] loop
    if nullif(v_will -> v_key, '""'::jsonb) is null or v_will -> v_key = 'null'::jsonb then
      perform public.stock_config_refuse(v_key, 'required');
    end if;
  end loop;
  if v_new.price_cents < 0 then
    perform public.stock_config_refuse('price_cents', 'price_invalid');
  end if;

  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
             'field', c,
             'label', case c when 'vat_rate_id' then (select r.label from public.vat_rates r where r.id = v_row.vat_rate_id)
                             when 'category_id' then v_row.category end,
             'changed_at', v_row.value_changes -> c -> 'at',
             'changed_by', case when cardinality(public.member_profile_purposes(p_workspace_id, (v_row.value_changes -> c ->> 'by')::uuid)) > 0
                                then nullif(public.account_display_name((v_row.value_changes -> c ->> 'by')::uuid), '') end))
             || jsonb_build_object('now', v_now -> c) order by array_position(v_columns, c))
    into v_moved
    from jsonb_object_keys(p_changes) c
   where v_was -> c is distinct from v_now -> c
     and v_will -> c is distinct from v_now -> c;
  if v_moved is not null then
    raise exception 'the service was changed meanwhile' using errcode = 'DK409',
      detail = jsonb_build_object('reason', 'changed_meanwhile', 'fields', v_moved)::text;
  end if;

  -- a rate belongs to this business and is active; the one the item has already stays, whatever became of it
  if v_new.vat_rate_id is not null and v_new.vat_rate_id is distinct from v_row.vat_rate_id
     and not exists (select 1 from public.vat_rates r where r.id = v_new.vat_rate_id and r.workspace_id = p_workspace_id and r.active) then
    perform public.stock_config_refuse('vat_rate_id', 'vat_rate_unknown');
  end if;

  update public.services s
     set name = v_new.name, price_cents = v_new.price_cents, active = v_new.active, vat_rate_id = v_new.vat_rate_id,
         supply_class = v_new.supply_class, description = v_new.description, duration_minutes = v_new.duration_minutes,
         category_id = v_new.category_id, is_public = v_new.is_public,
         offer_unit = v_new.offer_unit, offer_resource = v_new.offer_resource, offer_party_size = v_new.offer_party_size,
         offer_eligibility = v_new.offer_eligibility, offer_fees_cents = v_new.offer_fees_cents,
         offered_as = v_new.offered_as, usual_capacity = v_new.usual_capacity, level = v_new.level, room_kind = v_new.room_kind,
         delivery = v_new.delivery, session_join = v_new.session_join,
         session_buffer_before_minutes = v_new.session_buffer_before_minutes, session_buffer_after_minutes = v_new.session_buffer_after_minutes,
         session_step_minutes = v_new.session_step_minutes, session_deposit_percent = v_new.session_deposit_percent,
         promo_price_cents = v_new.promo_price_cents, promo_from = v_new.promo_from, promo_until = v_new.promo_until
   where s.id = v_row.id
  returning * into v_row;
  -- what create_service_v1 answers, and the values only a save knows
  select jsonb_object_agg(e.key, e.value) into v_result
    from jsonb_each(to_jsonb(v_row)) e
   where e.key = any (array['id', 'workspace_id', 'category', 'stock', 'stockable', 'sellable', 'purchasable', 'sort_order']
                      || v_columns || public.system_column_names());
  return public.purchase_request_end(p_workspace_id, p_request_id, 'service_save', v_digest, v_result);
end;
$function$;
revoke execute on function public.save_service_v1(uuid, uuid, uuid, jsonb, jsonb) from public, anon;
grant execute on function public.save_service_v1(uuid, uuid, uuid, jsonb, jsonb) to authenticated;
comment on function public.save_service_v1(uuid, uuid, uuid, jsonb, jsonb) is
  'Saves the changed values of an item when each of them is still what the form showed; refuses with the values that moved otherwise.';

select public.set_deskilo_schema_version(1422);
