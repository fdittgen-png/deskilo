-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (the functions an app of the last release calls stay and do what they do; what they change is noted like every other change, so a
--  form of a newer app sees it)
--
-- Two people who change the same supplier, its terms or one of its contacts do not undo each other.
--
--   * save_supplier_v2, save_supplier_terms_v2 and supplier_contact_save_v2 save the changed values of one row. The form names what it
--     showed for each of them; when one is different by now, nothing is written and the refusal (DK409) names each such value, what it
--     is now, when it was changed and by whom.
--   * Compared are the values, one by one and as their columns hold them: two people who change different values both succeed, and a
--     change to what is stored already is simply done.
--   * A tax number counts with its kind and a country with its region: the kind says what the number is, and a region is the code of a
--     part of that one country, so half of one person's answer beside half of another's would name something nobody meant.
--   * value_changes notes for each of these values when it was changed last and by whom, whatever writes the row.
--   * The rules of a supplier stay in save_supplier, which save_supplier_v2 calls; those of the terms and of a contact stand in one
--     function each, which the old and the new save call.

-- ── the values as they are compared ─────────────────────────────────────────────────────────────────────────
-- The values a supplier and its terms are saved with, out of a row or of what a form sent, in the form in which two of them are the same.
create or replace function public.supplier_compared(p jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'name', btrim(coalesce(p ->> 'name', '')),
    -- as supplier_tax_identifier writes a number; one it does not know is compared the same way
    'tax_id_entered', upper(regexp_replace(coalesce(p ->> 'tax_id_entered', ''), '[ .\-]', '', 'g')),
    'tax_id_kind', coalesce(nullif(p ->> 'tax_id_kind', ''), 'vat'),
    'street', btrim(coalesce(p ->> 'street', '')),
    'postal_code', btrim(coalesce(p ->> 'postal_code', '')),
    'city', btrim(coalesce(p ->> 'city', '')),
    'country_code', upper(btrim(coalesce(p ->> 'country_code', ''))),
    'subdivision', public.subdivision_code(p ->> 'subdivision'),
    'contact', btrim(coalesce(p ->> 'contact', '')),
    'supplier_number', btrim(coalesce(p ->> 'supplier_number', '')),
    'order_currency', nullif(upper(btrim(coalesce(p ->> 'order_currency', ''))), ''),
    'payment_term_days', nullif(btrim(p ->> 'payment_term_days'), '')::int,
    'order_lead_days', nullif(btrim(p ->> 'order_lead_days'), '')::int,
    'payment_term_profile_id', nullif(p ->> 'payment_term_profile_id', '')::uuid);
$function$;
revoke execute on function public.supplier_compared(jsonb) from public, anon, authenticated;
comment on function public.supplier_compared(jsonb) is 'The values a supplier and its terms are saved with, in the form in which two of them are the same.';

-- The same for a contact of a supplier.
create or replace function public.supplier_contact_compared(p jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'name', btrim(coalesce(p ->> 'name', '')),
    'role_id', nullif(p ->> 'role_id', '')::uuid,
    'email', btrim(coalesce(p ->> 'email', '')),
    'phone', btrim(coalesce(p ->> 'phone', '')),
    'note', btrim(coalesce(p ->> 'note', '')),
    'preferred', coalesce(nullif(p ->> 'preferred', '')::boolean, false));
$function$;
revoke execute on function public.supplier_contact_compared(jsonb) from public, anon, authenticated;
comment on function public.supplier_contact_compared(jsonb) is 'The values a contact of a supplier is saved with, in the form in which two of them are the same.';

-- ── who changed which value ─────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers
-- (an account id and a time, as the row's own stamps show them already; a name is only said by a save, to who may see the person)
alter table public.suppliers add column if not exists value_changes jsonb not null default '{}'::jsonb;
comment on column public.suppliers.value_changes is
  'For each value a supplier is saved with: when it was changed last (at) and by which account (by). Written by the database alone.';
-- audience: all row readers
alter table public.supplier_contacts add column if not exists value_changes jsonb not null default '{}'::jsonb;
comment on column public.supplier_contacts.value_changes is
  'For each value a contact is saved with: when it was changed last (at) and by which account (by). Written by the database alone.';

-- Notes who changed which value of a supplier or a contact, whatever writes it; what a caller sends for the note itself is not taken.
create or replace function public.supplier_value_changes()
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
  if tg_table_name = 'suppliers' then
    v_old := public.supplier_compared(to_jsonb(old));
    v_new := public.supplier_compared(to_jsonb(new));
  else
    v_old := public.supplier_contact_compared(to_jsonb(old));
    v_new := public.supplier_contact_compared(to_jsonb(new));
  end if;
  select jsonb_object_agg(e.key, jsonb_build_object('at', now(), 'by', auth.uid())) into v_changes
    from jsonb_each(v_new) e
   where e.value is distinct from v_old -> e.key;
  new.value_changes := old.value_changes || coalesce(v_changes, '{}'::jsonb);
  return new;
end;
$function$;
revoke execute on function public.supplier_value_changes() from public, anon, authenticated;
comment on function public.supplier_value_changes() is 'Notes on a supplier or a contact when each of its values was changed last and by whom.';

-- after the rules that settle a value (the country, the payment terms that follow the days) in the order of the names
create or replace trigger value_changes_noted before insert or update on public.suppliers
  for each row execute function public.supplier_value_changes();
create or replace trigger value_changes_noted before insert or update on public.supplier_contacts
  for each row execute function public.supplier_value_changes();

-- ── what the three saves share ──────────────────────────────────────────────────────────────────────────────
-- Refuses a save whose p_seen and p_changes do not name the same values of p_columns; a value of p_groups is sent with the one it
-- counts with. Of a new row (p_new) nothing was seen.
create or replace function public.seen_changes_check(p_seen jsonb, p_changes jsonb, p_columns text[], p_groups jsonb, p_new boolean)
 RETURNS void
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_problem text;
begin
  if coalesce(jsonb_typeof(p_changes), '') <> 'object' or p_changes = '{}'::jsonb then
    v_problem := 'changes_malformed';
  elsif coalesce(jsonb_typeof(p_seen), '') <> 'object' then
    v_problem := 'seen_malformed';
  else
    select k || '_unknown' into v_problem from jsonb_object_keys(p_changes) k where not (k = any (p_columns)) order by k limit 1;
    if v_problem is null then
      select k || '_not_changed' into v_problem from jsonb_object_keys(p_seen) k where p_new or not p_changes ? k order by k limit 1;
    end if;
    if v_problem is null and not p_new then
      select k || '_seen_missing' into v_problem from jsonb_object_keys(p_changes) k where not p_seen ? k order by k limit 1;
    end if;
    if v_problem is null and not p_new then
      select case when p_changes ? g.key then g.value else g.key end || '_missing' into v_problem
        from jsonb_each_text(p_groups) g where (p_changes ? g.key) <> (p_changes ? g.value) order by g.key limit 1;
    end if;
  end if;
  if v_problem is not null then
    raise exception 'the changed values are not valid: %', v_problem using errcode = 'DKX02', detail = v_problem;
  end if;
end;
$function$;
revoke execute on function public.seen_changes_check(jsonb, jsonb, text[], jsonb, boolean) from public, anon, authenticated;
comment on function public.seen_changes_check(jsonb, jsonb, text[], jsonb, boolean) is 'Refuses a save that does not name the same values as seen and as changed.';

-- Refuses (DK409) a save of p_row when a value of p_columns is no longer the one that was seen (p_was) and is not the one that is being
-- saved (p_will) either; p_now is the row in the form in which values are compared. Values that count as one (p_groups names the first
-- of them for each other) are one entry, the others under "also".
create or replace function public.moved_values_refuse(p_workspace_id uuid, p_columns text[], p_groups jsonb, p_row jsonb, p_was jsonb, p_will jsonb, p_now jsonb, p_labels jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_moved jsonb;
begin
  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
             'field', m.first,
             'label', p_labels -> m.first,
             'changed_at', m.note -> 'at',
             'changed_by', case when cardinality(public.member_profile_purposes(p_workspace_id, (m.note ->> 'by')::uuid)) > 0
                                then nullif(public.account_display_name((m.note ->> 'by')::uuid), '') end,
             'also', m.also))
             || jsonb_build_object('now', p_row -> m.first) order by m.place)
    into v_moved
    from (select coalesce(p_groups ->> c.name, c.name) as first,
                 min(c.place) as place,
                 jsonb_object_agg(c.name, p_row -> c.name) filter (where p_groups ? c.name) as also,
                 -- of the values that moved, the one changed last
                 (array_agg(p_row -> 'value_changes' -> c.name order by p_row -> 'value_changes' -> c.name ->> 'at' desc nulls last)
                    filter (where p_was -> c.name is distinct from p_now -> c.name))[1] as note
            from unnest(p_columns) with ordinality c(name, place)
           group by 1
          having bool_or(p_was -> c.name is distinct from p_now -> c.name)
             and bool_or(p_will -> c.name is distinct from p_now -> c.name)) m;
  if v_moved is not null then
    raise exception 'the values were changed meanwhile' using errcode = 'DK409',
      detail = jsonb_build_object('reason', 'changed_meanwhile', 'fields', v_moved)::text;
  end if;
end;
$function$;
revoke execute on function public.moved_values_refuse(uuid, text[], jsonb, jsonb, jsonb, jsonb, jsonb, jsonb) from public, anon, authenticated;
comment on function public.moved_values_refuse(uuid, text[], jsonb, jsonb, jsonb, jsonb, jsonb, jsonb) is 'Refuses a save over a value somebody else changed since it was seen, and names what it is now, when it was changed and by whom.';

-- ── the supplier ────────────────────────────────────────────────────────────────────────────────────────────
-- Saves the changed values (p_changes) of a supplier when each of them is still what the form showed (p_seen), under the rules of
-- save_supplier; without an id it makes a new one.
create or replace function public.save_supplier_v2(p_workspace_id uuid, p_supplier_id uuid, p_request_id uuid, p_seen jsonb, p_changes jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_columns constant text[] := array['name', 'tax_id_entered', 'tax_id_kind', 'street', 'postal_code', 'city', 'country_code', 'subdivision',
                                     'contact', 'supplier_number'];
  v_groups constant jsonb := '{"tax_id_kind": "tax_id_entered", "subdivision": "country_code"}'::jsonb;
  v_digest text;
  v_done jsonb;
  v_row public.suppliers;
  v_held jsonb := '{}'::jsonb;
  v_will jsonb;
  v_put jsonb;
  v_id uuid;
begin
  perform public.supplier_guard(p_workspace_id);
  perform public.seen_changes_check(p_seen, p_changes, v_columns, v_groups, p_supplier_id is null);
  v_digest := md5(coalesce(p_supplier_id::text, '') || '|' || p_seen::text || '|' || p_changes::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'supplier_save', v_digest);
  if v_done is not null then
    return v_done;
  end if;
  if p_supplier_id is not null then
    select * into v_row from public.suppliers s where s.id = p_supplier_id and s.workspace_id = p_workspace_id for update;
    if v_row.id is null then
      raise exception 'unknown supplier' using errcode = 'DKX02', detail = 'supplier_unknown';
    end if;
    v_held := to_jsonb(v_row);
  end if;
  v_will := public.supplier_compared(v_held || p_changes);
  if v_row.id is not null then
    if v_will ->> 'supplier_number' = '' then
      -- a number that was emptied is not taken away: the supplier keeps the one it has
      v_will := v_will || jsonb_build_object('supplier_number', v_held -> 'supplier_number');
    end if;
    perform public.moved_values_refuse(p_workspace_id, v_columns, v_groups, v_held, public.supplier_compared(v_held || p_seen), v_will,
                                       public.supplier_compared(v_held), '{}'::jsonb);
  end if;
  -- what was not changed is written back as it stands, and the tax number as it was typed
  select v_held || jsonb_object_agg(k, case when k = 'tax_id_entered' then p_changes -> k else v_will -> k end) into v_put
    from jsonb_object_keys(p_changes) k;
  v_id := public.save_supplier(p_workspace_id, p_supplier_id, v_put ->> 'name', v_put ->> 'tax_id_entered', v_put ->> 'tax_id_kind',
                               v_put ->> 'street', v_put ->> 'postal_code', v_put ->> 'city', v_put ->> 'country_code', v_put ->> 'contact',
                               v_put ->> 'supplier_number', v_put ->> 'subdivision');
  select jsonb_object_agg(e.key, e.value) into v_put
    from public.suppliers s, jsonb_each(to_jsonb(s)) e
   where s.id = v_id and e.key = any (array['id', 'workspace_id', 'tax_identifier', 'status'] || v_columns);
  return public.request_finish(p_workspace_id, p_request_id, 'supplier_save', v_digest, v_put);
end;
$function$;
revoke execute on function public.save_supplier_v2(uuid, uuid, uuid, jsonb, jsonb) from public, anon;
grant execute on function public.save_supplier_v2(uuid, uuid, uuid, jsonb, jsonb) to authenticated;
comment on function public.save_supplier_v2(uuid, uuid, uuid, jsonb, jsonb) is 'Saves the changed values of a supplier when each is still what the form showed; refuses with DK409 and names the ones that moved.';

-- ── the terms ───────────────────────────────────────────────────────────────────────────────────────────────
-- Checks the terms p_terms names and writes them to the locked supplier p_row; a term it does not name stays.
create or replace function public.supplier_terms_put(p_row public.suppliers, p_terms jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.suppliers := p_row;
  v_currency text;
  v_term int;
  v_lead int;
  v_profile uuid;
begin
  v_currency := case when p_terms ? 'order_currency' then nullif(upper(btrim(coalesce(p_terms ->> 'order_currency', ''))), '') else v_row.order_currency end;
  v_term := case when p_terms ? 'payment_term_days' then nullif(p_terms ->> 'payment_term_days', '')::int else v_row.payment_term_days end;
  v_lead := case when p_terms ? 'order_lead_days' then nullif(p_terms ->> 'order_lead_days', '')::int else v_row.order_lead_days end;
  v_profile := case when p_terms ? 'payment_term_profile_id' then nullif(p_terms ->> 'payment_term_profile_id', '')::uuid else v_row.payment_term_profile_id end;
  if v_profile is distinct from v_row.payment_term_profile_id and v_profile is not null and not exists (
       select 1 from public.payment_term_profiles p
        where p.id = v_profile and p.workspace_id = v_row.workspace_id and p.retired_at is null) then
    raise exception 'payment_term_profile_unknown' using errcode = 'DKX03', detail = 'profile_unknown';
  end if;
  if v_currency is not null and v_currency !~ '^[A-Z]{3}$' then
    raise exception 'a currency is three capital letters' using errcode = 'DKX02', detail = 'currency_invalid';
  end if;
  if v_term is not null and v_term not between 0 and 365 or v_lead is not null and v_lead not between 0 and 365 then
    raise exception 'a term is between 0 and 365 days' using errcode = 'DKX02', detail = 'term_invalid';
  end if;
  update public.suppliers set order_currency = v_currency, payment_term_days = v_term, order_lead_days = v_lead, payment_term_profile_id = v_profile where id = v_row.id;
  return jsonb_build_object('supplier_id', v_row.id, 'order_currency', v_currency, 'payment_term_days', v_term, 'order_lead_days', v_lead, 'payment_term_profile_id', v_profile);
end;
$function$;
revoke execute on function public.supplier_terms_put(public.suppliers, jsonb) from public, anon, authenticated;
comment on function public.supplier_terms_put(public.suppliers, jsonb) is 'Checks the terms of a supplier and writes them, for the functions that save them.';

-- restates 1003 (with the payment terms 1013 put in)
-- The save of the last release: as it was, with its checks and its write in supplier_terms_put.
create or replace function public.save_supplier_terms_v1(p_workspace_id uuid, p_request_id uuid, p_supplier_id uuid, p_terms jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done jsonb;
  v_row public.suppliers;
  v_out jsonb;
begin
  perform public.command_actor(p_workspace_id, 'manageBilling', 'supplierContacts', 'not allowed to maintain the supplier contacts', 'the supplier contacts are off');
  perform public.supplier_contacts_need_suppliers(p_workspace_id);
  if p_terms is null or jsonb_typeof(p_terms) <> 'object' then
    raise exception 'the terms of a supplier are an object' using errcode = 'DKX02', detail = 'terms_malformed';
  end if;
  v_digest := md5(p_workspace_id::text || '|' || coalesce(p_supplier_id::text, '') || '|' || p_terms::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'supplier_terms_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_row from public.suppliers where id = p_supplier_id and workspace_id = p_workspace_id for update;
  if v_row.id is null then
    raise exception 'unknown supplier' using errcode = 'DKX02', detail = 'supplier_unknown';
  end if;
  v_out := public.supplier_terms_put(v_row, p_terms);
  return public.request_finish(p_workspace_id, p_request_id, 'supplier_terms_save', v_digest, v_out);
end;
$function$;
revoke execute on function public.save_supplier_terms_v1(uuid, uuid, uuid, jsonb) from public, anon;
grant execute on function public.save_supplier_terms_v1(uuid, uuid, uuid, jsonb) to authenticated;

-- Saves the changed terms (p_changes) of a supplier when each of them is still what the form showed (p_seen).
create or replace function public.save_supplier_terms_v2(p_workspace_id uuid, p_supplier_id uuid, p_request_id uuid, p_seen jsonb, p_changes jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_columns constant text[] := array['order_currency', 'payment_term_profile_id', 'payment_term_days', 'order_lead_days'];
  v_digest text;
  v_done jsonb;
  v_row public.suppliers;
  v_held jsonb;
  v_was jsonb;
  v_will jsonb;
begin
  perform public.command_actor(p_workspace_id, 'manageBilling', 'supplierContacts', 'not allowed to maintain the supplier contacts', 'the supplier contacts are off');
  perform public.supplier_contacts_need_suppliers(p_workspace_id);
  perform public.seen_changes_check(p_seen, p_changes, v_columns, '{}'::jsonb, false);
  v_digest := md5(coalesce(p_supplier_id::text, '') || '|' || p_seen::text || '|' || p_changes::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'supplier_terms_save_seen', v_digest);
  if v_done is not null then
    return v_done;
  end if;
  select * into v_row from public.suppliers s where s.id = p_supplier_id and s.workspace_id = p_workspace_id for update;
  if v_row.id is null then
    raise exception 'unknown supplier' using errcode = 'DKX02', detail = 'supplier_unknown';
  end if;
  v_held := to_jsonb(v_row);
  begin
    v_was := public.supplier_compared(v_held || p_seen);
    v_will := public.supplier_compared(v_held || p_changes);
  exception when data_exception then
    raise exception 'a term is not a number or an id' using errcode = 'DKX02', detail = 'value_malformed';
  end;
  perform public.moved_values_refuse(p_workspace_id, v_columns, '{}'::jsonb, v_held, v_was, v_will, public.supplier_compared(v_held),
    jsonb_build_object('payment_term_profile_id',
      (select coalesce(nullif(p.label, ''), p.code) from public.payment_term_profiles p where p.id = v_row.payment_term_profile_id)));
  return public.request_finish(p_workspace_id, p_request_id, 'supplier_terms_save_seen', v_digest,
    public.supplier_terms_put(v_row, (select jsonb_object_agg(k, v_will -> k) from jsonb_object_keys(p_changes) k)));
end;
$function$;
revoke execute on function public.save_supplier_terms_v2(uuid, uuid, uuid, jsonb, jsonb) from public, anon;
grant execute on function public.save_supplier_terms_v2(uuid, uuid, uuid, jsonb, jsonb) to authenticated;
comment on function public.save_supplier_terms_v2(uuid, uuid, uuid, jsonb, jsonb) is 'Saves the changed terms of a supplier when each is still what the form showed; refuses with DK409 and names the ones that moved.';

-- ── a contact ───────────────────────────────────────────────────────────────────────────────────────────────
-- Checks the values p_contact names and writes them to the locked contact p_row of the supplier p_supplier_id, or makes a new one when
-- p_row has no id; a value it does not name stays.
create or replace function public.supplier_contact_put(p_workspace_id uuid, p_row public.supplier_contacts, p_supplier_id uuid, p_contact jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.supplier_contacts := p_row;
  v_supplier uuid := p_supplier_id;
  v_role uuid;
  v_name text;
  v_email text;
  v_phone text;
  v_note text;
  v_preferred boolean;
begin
  if v_supplier is null or not exists (select 1 from public.suppliers s where s.id = v_supplier and s.workspace_id = p_workspace_id) then
    raise exception 'unknown supplier' using errcode = 'DKX02', detail = 'supplier_unknown';
  end if;
  v_name := case when p_contact ? 'name' then btrim(coalesce(p_contact ->> 'name', '')) else coalesce(v_row.name, '') end;
  v_email := case when p_contact ? 'email' then btrim(coalesce(p_contact ->> 'email', '')) else coalesce(v_row.email, '') end;
  v_phone := case when p_contact ? 'phone' then btrim(coalesce(p_contact ->> 'phone', '')) else coalesce(v_row.phone, '') end;
  v_note := case when p_contact ? 'note' then btrim(coalesce(p_contact ->> 'note', '')) else coalesce(v_row.note, '') end;
  v_preferred := case when p_contact ? 'preferred' then coalesce((p_contact ->> 'preferred')::boolean, false) else coalesce(v_row.preferred, false) end;
  v_role := case when p_contact ? 'role_id' then nullif(p_contact ->> 'role_id', '')::uuid else v_row.role_id end;
  if char_length(v_name) not between 1 and 120 then
    raise exception 'a contact has a name of 1-120 characters' using errcode = 'DKX02', detail = 'name_required';
  end if;
  if v_email <> '' and (v_email !~ '^[^\s@<>",;()\[\]\\]+@[^\s@<>",;()\[\]\\]+\.[^\s@<>",;()\[\]\\]+$' or char_length(v_email) > 254) then
    raise exception 'the e-mail of a contact is an address' using errcode = 'DKX02', detail = 'email_invalid';
  end if;
  if char_length(v_phone) > 40 or char_length(v_note) > 300 then
    raise exception 'the phone or the note of a contact is too long' using errcode = 'DKX02', detail = 'too_long';
  end if;
  -- the role is an active role of the business, or the one the contact already holds
  if v_role is null or not exists (
       select 1 from public.supplier_contact_roles r
        where r.id = v_role and r.workspace_id = p_workspace_id and (r.retired_at is null or r.id is not distinct from v_row.role_id)) then
    raise exception 'unknown contact role' using errcode = 'DKX02', detail = 'role_unknown';
  end if;
  if v_preferred and v_email = '' then
    raise exception 'the preferred purchasing contact has an e-mail' using errcode = 'DKX02', detail = 'preferred_needs_email';
  end if;
  if v_preferred and v_row.retired_at is not null then
    raise exception 'a retired contact is not the preferred contact' using errcode = 'DKX02', detail = 'preferred_retired';
  end if;
  -- one preferred purchasing contact per supplier: making this one preferred frees the other
  if v_preferred then
    update public.supplier_contacts set preferred = false
     where supplier_id = v_supplier and preferred and id is distinct from v_row.id;
  end if;
  if v_row.id is null then
    insert into public.supplier_contacts (workspace_id, supplier_id, name, role_id, email, phone, note, preferred)
    values (p_workspace_id, v_supplier, v_name, v_role, v_email, v_phone, v_note, v_preferred)
    returning * into v_row;
  else
    update public.supplier_contacts
       set name = v_name, role_id = v_role, email = v_email, phone = v_phone, note = v_note, preferred = v_preferred
     where id = v_row.id returning * into v_row;
  end if;
  return jsonb_build_object('id', v_row.id, 'supplier_id', v_row.supplier_id, 'name', v_row.name, 'role_id', v_row.role_id,
                              'email', v_row.email, 'phone', v_row.phone, 'note', v_row.note, 'preferred', v_row.preferred,
                              'retired', v_row.retired_at is not null);
end;
$function$;
revoke execute on function public.supplier_contact_put(uuid, public.supplier_contacts, uuid, jsonb) from public, anon, authenticated;
comment on function public.supplier_contact_put(uuid, public.supplier_contacts, uuid, jsonb) is 'Checks the values of a contact of a supplier and writes them, for the functions that save one.';

-- restates 1003
-- The save of the last release: as it was, with its checks and its write in supplier_contact_put.
create or replace function public.supplier_contact_save_v1(p_workspace_id uuid, p_request_id uuid, p_contact jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done jsonb;
  v_row public.supplier_contacts;
  v_supplier uuid;
  v_out jsonb;
begin
  perform public.command_actor(p_workspace_id, 'manageBilling', 'supplierContacts', 'not allowed to maintain the supplier contacts', 'the supplier contacts are off');
  perform public.supplier_contacts_need_suppliers(p_workspace_id);
  if p_contact is null or jsonb_typeof(p_contact) <> 'object' then
    raise exception 'a supplier contact is an object' using errcode = 'DKX02', detail = 'contact_malformed';
  end if;
  v_digest := md5(p_workspace_id::text || '|' || p_contact::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'supplier_contact_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if nullif(p_contact ->> 'id', '') is not null then
    select * into v_row from public.supplier_contacts where id = (p_contact ->> 'id')::uuid and workspace_id = p_workspace_id for update;
    if v_row.id is null then
      raise exception 'unknown supplier contact' using errcode = 'DKX02', detail = 'contact_unknown';
    end if;
    v_supplier := v_row.supplier_id;
  else
    v_supplier := nullif(p_contact ->> 'supplier_id', '')::uuid;
  end if;
  v_out := public.supplier_contact_put(p_workspace_id, v_row, v_supplier, p_contact);
  return public.request_finish(p_workspace_id, p_request_id, 'supplier_contact_save', v_digest, v_out);
end;
$function$;
revoke execute on function public.supplier_contact_save_v1(uuid, uuid, jsonb) from public, anon;
grant execute on function public.supplier_contact_save_v1(uuid, uuid, jsonb) to authenticated;

-- Saves the changed values (p_changes) of a contact when each of them is still what the form showed (p_seen); without an id it makes a
-- new contact of the supplier p_changes names.
create or replace function public.supplier_contact_save_v2(p_workspace_id uuid, p_contact_id uuid, p_request_id uuid, p_seen jsonb, p_changes jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_columns text[] := array['name', 'role_id', 'email', 'phone', 'note', 'preferred'];
  v_digest text;
  v_done jsonb;
  v_row public.supplier_contacts;
  v_supplier uuid;
  v_held jsonb;
  v_was jsonb;
  v_will jsonb;
begin
  perform public.command_actor(p_workspace_id, 'manageBilling', 'supplierContacts', 'not allowed to maintain the supplier contacts', 'the supplier contacts are off');
  perform public.supplier_contacts_need_suppliers(p_workspace_id);
  perform public.seen_changes_check(p_seen, p_changes, case when p_contact_id is null then v_columns || array['supplier_id'] else v_columns end,
                                    '{}'::jsonb, p_contact_id is null);
  v_digest := md5(coalesce(p_contact_id::text, '') || '|' || p_seen::text || '|' || p_changes::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'supplier_contact_save_seen', v_digest);
  if v_done is not null then
    return v_done;
  end if;
  begin
    v_supplier := case when p_contact_id is null then nullif(p_changes ->> 'supplier_id', '')::uuid
      else (select c.supplier_id from public.supplier_contacts c where c.id = p_contact_id and c.workspace_id = p_workspace_id) end;
    v_was := public.supplier_contact_compared(p_seen);
    v_will := public.supplier_contact_compared(p_changes);
  exception when data_exception then
    raise exception 'a value of the contact is not valid' using errcode = 'DKX02', detail = 'value_malformed';
  end;
  -- the supplier first: which of its contacts is the preferred one is a value of all of them
  perform 1 from public.suppliers s where s.id = v_supplier and s.workspace_id = p_workspace_id for update;
  if p_contact_id is not null then
    select * into v_row from public.supplier_contacts c where c.id = p_contact_id and c.workspace_id = p_workspace_id for update;
    if v_row.id is null then
      raise exception 'unknown supplier contact' using errcode = 'DKX02', detail = 'contact_unknown';
    end if;
    v_held := to_jsonb(v_row);
    v_was := public.supplier_contact_compared(v_held || p_seen);
    v_will := public.supplier_contact_compared(v_held || p_changes);
    perform public.moved_values_refuse(p_workspace_id, v_columns, '{}'::jsonb, v_held, v_was, v_will, public.supplier_contact_compared(v_held),
      jsonb_build_object('role_id', (select coalesce(nullif(r.label, ''), r.code) from public.supplier_contact_roles r where r.id = v_row.role_id)));
  end if;
  return public.request_finish(p_workspace_id, p_request_id, 'supplier_contact_save_seen', v_digest,
    public.supplier_contact_put(p_workspace_id, v_row, v_supplier,
      (select jsonb_object_agg(k, v_will -> k) from jsonb_object_keys(p_changes) k where k <> 'supplier_id')));
end;
$function$;
revoke execute on function public.supplier_contact_save_v2(uuid, uuid, uuid, jsonb, jsonb) from public, anon;
grant execute on function public.supplier_contact_save_v2(uuid, uuid, uuid, jsonb, jsonb) to authenticated;
comment on function public.supplier_contact_save_v2(uuid, uuid, uuid, jsonb, jsonb) is 'Saves the changed values of a contact of a supplier when each is still what the form showed; refuses with DK409 and names the ones that moved.';

select public.set_deskilo_schema_version(1465);
