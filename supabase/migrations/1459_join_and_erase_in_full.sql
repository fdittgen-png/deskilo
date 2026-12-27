-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- Two records of one person are compared in full before they are joined, and an erasure in one business leaves the profile
-- that another business of the person still works with.
--
--   * record_join_details reads the profile a business keeps for somebody without a login where it is kept, managed_identities,
--     by the rule by which it is opened: can_manage_managed_profile. Three answers stay apart: a value, '' for none entered, null
--     for not shown. Whoever may not open it gets null for every such record, with or without a number in it.
--   * records_join_v1 writes the VAT and registration number of the record that goes into the one that stays, where that one has
--     none, and records_separate_v1 takes it out again while it is still the one the joined record holds. record_joinings.taken
--     says where it was written, and nothing of the number.
--   * the revision of a joining is made of what the caller is shown, and null where a detail that decides is not shown: such a
--     joining is refused for that reason, whatever is hidden.
--   * erase_my_membership clears the profile when nothing else needs it: profile_needs. It also ends a paused membership, so
--     that the last one can clear the profile. preview_my_erasure says before what the profile stays for.
--   * member_records_erase deletes the kept profile of a joined record too, and empties its name: the column takes no null, so
--     the erasure of a person with such a record did not go through.
--
-- An app of the last release reads the answers in the shape it knows: the new keys takes, apart and kept_for are left out by it,
-- it lists the profile under what is kept, and it reads a revision of null as an empty one. Of the existing rows only the shipped privacy notice
-- is changed, see the last section; record_joinings gets a column, empty for every row.

alter table public.record_joinings add column if not exists taken jsonb not null default '{}'::jsonb check (jsonb_typeof(taken) = 'object');
-- audience: all row readers
comment on column public.record_joinings.taken is
  'Which numbers the record that stays took from the other, by field, and where they were written: party or identity. The numbers themselves stand in the two records only.';

-- ── 1. the comparison ────────────────────────────────────────────────────────────────────────────────────────────────

-- The details of one record that a joining compares. The billing details come first, since invoices are written from them; only a
-- number they lack is looked for in the kept profile. With p_shown a detail the caller may not read is null.
-- restates 1441
create or replace function public.record_join_details(p_member uuid, p_shown boolean)
returns jsonb language sql stable security definer set search_path to 'public' as $function$
  select coalesce(jsonb_object_agg(k, case
           when b.j is not null and p_shown and not public.billing_customers_readable(m.workspace_id) then null
           when b.j is not null and (m.user_id is not null or k not in ('vat_id', 'legal_id') or btrim(b.j ->> k) <> '') then coalesce(btrim(b.j ->> k), '')
           -- Not read: the same answer for a kept profile that holds the field, one that does not, and none at all.
           -- A customer has only the billing details, unless a profile is kept beside them.
           when p_shown and m.user_id is null and (m.status <> 'customer' or i.identity is not null)
                and not public.can_manage_managed_profile(m.id) then null
           when m.user_id is null then coalesce(btrim(coalesce(i.identity, m.managed_identity) ->> k), '')
           when p.j ->> k is not null
             then case when not p_shown or 'operational' = any (public.member_profile_purposes(m.workspace_id, m.user_id)) then btrim(p.j ->> k) end
           else '' end), '{}'::jsonb)
         || jsonb_build_object('payment_method', case when not p_shown or public.billing_customers_readable(m.workspace_id)
                                                      then coalesce(m.default_payment_method, '') end)
    from public.members m
    left join lateral (select to_jsonb(x) as j from public.billing_parties x where x.member_id = m.id) b on true
    left join public.managed_identities i on i.member_id = m.id
    left join lateral (select to_jsonb(x) as j from public.profiles x where x.id = m.user_id) p on true
    cross join unnest(array['first_name', 'last_name', 'company', 'street', 'postal_code', 'city', 'country_code', 'vat_id', 'legal_id', 'email', 'phone']) k
   where m.id = p_member group by m.id
$function$;
revoke execute on function public.record_join_details(uuid, boolean) from public, anon, authenticated;

-- What a joining would do and what stands against it, with the numbers that are taken over (takes) and those that stay with the
-- record that goes, because an account fills its own profile (apart).
-- restates 1441: 13 of 101 lines change
CREATE OR REPLACE FUNCTION public.records_join_plan(p_workspace uuid, p_stays uuid, p_goes uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  s public.members;
  g public.members;
  v_ss jsonb := public.record_join_details(p_stays, true);
  v_gs jsonb := public.record_join_details(p_goes, true);
  v_rule public.member_column_decisions;
  v_no text[] := '{}';
  v_rows jsonb;
  v_moves jsonb := '{}'::jsonb;
  v_moved jsonb := '[]'::jsonb;
  v_hit boolean;
  v_member uuid;
  v_key text;
  v_lacks text[];
  v_takes boolean;
  -- held by the row of a record too, and answered by record_join_details where the caller reads them
  v_hidden constant text[] := array['managed_identity', 'managed_name', 'default_payment_method'];
begin
  select * into s from public.members where id = p_stays and workspace_id = p_workspace;
  select * into g from public.members where id = p_goes and workspace_id = p_workspace;
  if s.id is null or g.id is null then
    raise exception 'unknown record' using errcode = 'DKQ06', detail = 'record_id';
  end if;
  if s.id = g.id then return jsonb_build_object('stays', s.id, 'goes', g.id, 'refused', jsonb_build_array('same_record')); end if;
  if s.joined_into is not null or g.joined_into is not null then v_no := v_no || 'joined'::text; end if;
  if not public.member_is_somebody(s) and s.joined_into is null or not public.member_is_somebody(g) and g.joined_into is null then
    v_no := v_no || 'nobody'::text;
  end if;
  if s.user_id is not null and g.user_id is not null then v_no := v_no || 'both_login'::text;
  elsif g.user_id is not null then v_no := v_no || 'login_goes'::text; end if;
  -- a membership that runs has a plan, limits and bills of its own: it ends first, or is the one that stays
  if g.status not in ('customer', 'exited') then v_no := v_no || 'member_goes'::text; end if;
  -- somebody else decides about a person's own records: afterwards that person reads both
  if auth.uid() in (s.user_id, g.user_id) then v_no := v_no || 'own_record'::text; end if;
  -- A detail that decides is compared only where the caller reads it on both sides. Where not, one reason says so, whatever
  -- the values are, and somebody who reads them has to join the two.
  foreach v_key in array array['vat_id', 'legal_id'] loop
    if v_ss ->> v_key is null or v_gs ->> v_key is null then v_no := v_no || 'details_not_seen'::text;
    elsif upper(regexp_replace(v_ss ->> v_key, '[^A-Za-z0-9]', '', 'g')) <> upper(regexp_replace(v_gs ->> v_key, '[^A-Za-z0-9]', '', 'g'))
          and v_ss ->> v_key <> '' and v_gs ->> v_key <> '' then v_no := v_no || v_key; end if;
  end loop;
  if v_ss ->> 'company' is null or v_gs ->> 'company' is null then v_no := v_no || 'details_not_seen'::text;
  elsif (v_ss ->> 'company' = '') <> (v_gs ->> 'company' = '') then v_no := v_no || 'person_and_company'::text; end if;
  if (select count(distinct l.member_id) from public.billing_party_links l
       where l.member_id in (s.id, g.id) and l.state in ('requested', 'confirmed')) = 2 then v_no := v_no || 'both_linked'::text; end if;
  foreach v_member in array array[s.id, g.id] loop
    if exists (select 1 from public.client_records r where r.member_id = v_member)
       and public.client_record_access(p_workspace, v_member) is null then v_no := v_no || 'client_record'::text; end if;
  end loop;
  for v_rule in select * from public.member_column_decisions d where d.stops_when is not null or d.moves_when is not null
                 order by d.table_name collate "C", d.column_name collate "C" loop
    if v_rule.stops_when is not null then
      execute format('select exists (select 1 from public.%I t where t.%I = any ($3) and (%s) and $1 is not null and $2 is not null)',
                     v_rule.table_name, v_rule.column_name, v_rule.stops_when)
        into v_hit using g.id, s.id, case when v_rule.stops_side = 'either' then array[g.id, s.id] else array[g.id] end;
      if v_hit then v_no := v_no || v_rule.stops_for; end if;
    end if;
    if v_rule.moves_when is not null then
      execute format('select coalesce(jsonb_agg(jsonb_build_object(''table'', %L, ''id'', t.id, ''row'', public.record_join_row(to_jsonb(t))) order by t.id), ''[]''::jsonb)
                        from public.%I t where t.%I = $1 and $2 is not null and (%s)',
                     v_rule.table_name, v_rule.table_name, v_rule.column_name, v_rule.moves_when)
        into v_rows using g.id, s.id;
      if v_rows <> '[]'::jsonb then
        v_moves := v_moves || jsonb_build_object(v_rule.kind, jsonb_array_length(v_rows));
        v_moved := v_moved || v_rows;
      end if;
    end if;
  end loop;
  if v_moves ? 'places' and not public.record_places_fit(s.id, (select array_agg((x ->> 'id')::uuid) from jsonb_array_elements(v_moved) x
                                                                  where x ->> 'table' = 'reservations')) then
    v_no := v_no || 'place_booked'::text;
  end if;
  select coalesce(array_agg(distinct x order by x), '{}') into v_no from unnest(v_no) x;
  -- The numbers the record that stays has none of. Only where both sides are read: else the list would say what is hidden.
  select coalesce(array_agg(k order by k), '{}') into v_lacks from unnest(array['vat_id', 'legal_id']) k where v_ss ->> k = '' and v_gs ->> k <> '';
  -- a login without billing details has the profile of its account, which nobody else fills
  v_takes := s.user_id is null or exists (select 1 from public.billing_parties b where b.member_id = s.id);
  return jsonb_build_object(
    'stays', s.id, 'goes', g.id, 'refused', to_jsonb(v_no), 'moves', v_moves, 'moved', v_moved,
    'takes', to_jsonb(case when v_takes then v_lacks else '{}' end), 'apart', to_jsonb(case when v_takes then '{}' else v_lacks end),
    'stay', jsonb_build_object(
      -- numbers and amounts of invoices are for who sees the finances of this record; null says they are not shown
      'invoices', case when public.may_view_member_finances(g.id)
                       then (select count(*) from public.invoices i where i.member_id = any (public.member_records(g.id))) end,
      'past_classes', (select count(*) from public.session_bookings b join public.sessions x on x.id = b.session_id
                        where b.member_id = any (public.member_records(g.id)) and x.starts_at <= now())),
    'open', case when public.may_view_member_finances(g.id) then (select coalesce(jsonb_object_agg(o.currency, o.cents), '{}'::jsonb)
               from (select i.currency, sum(i.amount_cents) as cents
                       from public.customer_statement_items(p_workspace, g.id, 'infinity'::timestamptz) i group by i.currency) o) end,
    -- made of what the caller is shown: a value that is hidden would show through a digest that changes with it
    'revision', case when not 'details_not_seen' = any (v_no) then md5(
      (public.record_join_row(to_jsonb(s)) - v_hidden)::text || (public.record_join_row(to_jsonb(g)) - v_hidden)::text
      || v_ss::text || v_gs::text || v_moved::text) end);
end;
$function$;
revoke execute on function public.records_join_plan(uuid, uuid, uuid) from public, anon, authenticated;

-- Both records side by side and the two ways round.
-- restates 1441
CREATE OR REPLACE FUNCTION public.records_join_preview_v1(p_workspace uuid, p_one uuid, p_other uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_one jsonb;
  v_other jsonb;
  v_shown_one jsonb := public.record_join_details(p_one, true);
  v_shown_other jsonb := public.record_join_details(p_other, true);
begin
  perform public.records_join_guard(p_workspace);
  v_one := public.records_join_plan(p_workspace, p_one, p_other) - 'moved';
  v_other := public.records_join_plan(p_workspace, p_other, p_one) - 'moved';
  -- opening a kept profile is recorded, here as where it is opened by itself
  insert into public.data_access_log (workspace_id, actor_member_id, subject_member_id, category)
  select p_workspace, me.id, m.id, 'profile'
    from public.members m
    join public.managed_identities i on i.member_id = m.id
    join public.members me on me.workspace_id = p_workspace and me.user_id = auth.uid()
   where m.workspace_id = p_workspace and m.id in (p_one, p_other) and m.user_id is null and public.can_manage_managed_profile(m.id);
  return jsonb_build_object(
    'one', p_one, 'other', p_other,
    'numbers', (select jsonb_object_agg(m.id, m.member_number) from public.members m where m.id in (p_one, p_other)),
    'differs', (select coalesce(jsonb_object_agg(a.key, jsonb_build_object('one', a.value, 'other', b.value)), '{}'::jsonb)
                  from jsonb_each_text(v_shown_one) a join jsonb_each_text(v_shown_other) b on b.key = a.key and b.value <> a.value),
    -- the fields the caller does not read in one of the two. Whether those differ is not said: next to a value that is
    -- read, "they are the same" would be the value
    'not_shown', (select coalesce(jsonb_agg(a.key order by a.key), '[]'::jsonb)
                    from jsonb_each_text(v_shown_one) a join jsonb_each_text(v_shown_other) b on b.key = a.key
                   where a.value is null or b.value is null),
    'one_stays', v_one, 'other_stays', v_other);
end;
$function$;
revoke execute on function public.records_join_preview_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.records_join_preview_v1(uuid, uuid, uuid) to authenticated;

-- ── 2. the numbers of the record that stays ──────────────────────────────────────────────────────────────────────────

-- Writes the numbers p_keys of p_goes into p_stays: into its billing details, else into its kept profile. Answers where each
-- was written, for the way back.
create function public.record_numbers_take(p_workspace uuid, p_stays uuid, p_goes uuid, p_keys jsonb)
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare
  v_numbers jsonb;
  v_into text := 'party';
begin
  select jsonb_object_agg(key, value) into v_numbers
    from jsonb_each_text(public.record_join_details(p_goes, false)) where p_keys ? key and value <> '';
  if v_numbers is null then return '{}'::jsonb; end if;
  update public.billing_parties
     set vat_id = coalesce(v_numbers ->> 'vat_id', vat_id), legal_id = coalesce(v_numbers ->> 'legal_id', legal_id), revision = revision + 1
   where member_id = p_stays;
  if not found then
    v_into := 'identity';
    insert into public.managed_identities (member_id, workspace_id, identity)
    select m.id, p_workspace, m.managed_identity || v_numbers from public.members m where m.id = p_stays
    on conflict (member_id) do update set identity = managed_identities.identity || v_numbers;
  end if;
  return (select jsonb_object_agg(key, v_into) from jsonb_each_text(v_numbers));
end;
$function$;
revoke execute on function public.record_numbers_take(uuid, uuid, uuid, jsonb) from public, anon, authenticated;

-- Takes the numbers p_taken out of p_stays again while they are still those of p_goes, the record they came from. Another one is
-- somebody's own entry and stays, and so does one whose origin was erased meanwhile.
create function public.record_numbers_return(p_stays uuid, p_goes uuid, p_taken jsonb)
returns void language plpgsql security definer set search_path to 'public' as $function$
declare
  v_held jsonb := public.record_join_details(p_goes, false);
  v_key text;
  v_into text;
begin
  for v_key, v_into in select key, value from jsonb_each_text(p_taken) where v_held ->> key <> '' loop
    if v_into = 'party' then
      update public.billing_parties b
         set vat_id = case v_key when 'vat_id' then '' else b.vat_id end, legal_id = case v_key when 'legal_id' then '' else b.legal_id end,
             revision = b.revision + 1
       where b.member_id = p_stays and btrim(to_jsonb(b) ->> v_key) = v_held ->> v_key;
    else
      update public.managed_identities i set identity = i.identity - v_key
       where i.member_id = p_stays and btrim(i.identity ->> v_key) = v_held ->> v_key;
    end if;
  end loop;
end;
$function$;
revoke execute on function public.record_numbers_return(uuid, uuid, jsonb) from public, anon, authenticated;

-- Joins p_goes into p_stays as the preview with p_revision said it.
-- restates 1441
CREATE OR REPLACE FUNCTION public.records_join_v1(p_workspace uuid, p_stays uuid, p_goes uuid, p_revision text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text := md5(concat_ws('|', p_workspace, p_stays, p_goes, p_revision));
  v_done jsonb;
  v_plan jsonb;
  v_row jsonb;
  v_rule public.member_column_decisions;
  v_id uuid;
  v_moved jsonb := '[]'::jsonb;
  v_new jsonb;
  v_taken jsonb;
begin
  perform public.records_join_guard(p_workspace);
  v_done := public.request_begin(p_workspace, p_request_id, 'records_join', v_digest);
  if v_done is not null then return v_done || jsonb_build_object('replayed', true); end if;
  -- the smaller id first, whichever stays: two joinings of the same pair wait for each other instead of blocking
  perform 1 from public.members m where m.workspace_id = p_workspace and m.id in (p_stays, p_goes) order by m.id for update;
  perform public.record_rows_hold(p_stays, p_goes);
  v_plan := public.records_join_plan(p_workspace, p_stays, p_goes);
  if v_plan -> 'refused' <> '[]'::jsonb then
    perform public.refuse('DKU22', jsonb_build_object('reasons', v_plan -> 'refused'), 'these two records cannot be joined');
  end if;
  if v_plan ->> 'revision' is distinct from p_revision then
    perform public.refuse('DKU23', null, 'one of the records changed since it was read');
  end if;
  for v_row in select value from jsonb_array_elements(v_plan -> 'moved') loop
    select * into v_rule from public.member_column_decisions d where d.table_name = v_row ->> 'table' and d.moves_when is not null;
    -- the record that stays keeps its own preferred contact, code and address
    execute format('update public.%1$I t set %2$I = $2 %3$s where t.id = $1 returning public.record_join_row(to_jsonb(t))',
                   v_rule.table_name, v_rule.column_name,
                   case v_rule.table_name
                     when 'customer_contacts' then ', preferred = t.preferred and not exists (select 1 from public.customer_contacts o where o.member_id = $2 and o.preferred)'
                     when 'customer_addresses' then ', default_for_delivery = t.default_for_delivery and not exists (select 1 from public.customer_addresses o where o.member_id = $2 and o.default_for_delivery)'
                     when 'customer_item_codes' then ', preferred = t.preferred and not exists (select 1 from public.customer_item_codes o where o.customer_id = $2 and o.item_id = t.item_id and o.variant_id is not distinct from t.variant_id and o.unit is not distinct from t.unit and o.preferred and o.active)'
                     else '' end)
      into v_new using (v_row ->> 'id')::uuid, p_stays;
    v_moved := v_moved || jsonb_build_array(jsonb_build_object('table', v_row -> 'table', 'id', v_row -> 'id',
      'preferred', coalesce(v_row -> 'row' -> 'preferred', v_row -> 'row' -> 'default_for_delivery'), 'after', md5(v_new::text)));
  end loop;
  -- the record that stays keeps its numbers, and takes those it has none of
  v_taken := public.record_numbers_take(p_workspace, p_stays, p_goes, v_plan -> 'takes');
  -- an access somebody was given to the invoices of the record that goes ends with it
  perform public.billing_access_end_all(p_goes, 'the record was joined with another');
  perform set_config('deskilo.records_joining', 'on', true);
  update public.members set joined_into = p_stays where id = p_goes;
  perform set_config('deskilo.records_joining', '', true);
  insert into public.record_joinings (workspace_id, stays_id, goes_id, joined_by, moved, taken)
  values (p_workspace, p_stays, p_goes, public.session_caller_member(p_workspace), v_moved, v_taken) returning id into v_id;
  return public.request_finish(p_workspace, p_request_id, 'records_join', v_digest,
           jsonb_build_object('id', v_id, 'stays', p_stays, 'goes', p_goes, 'moves', v_plan -> 'moves', 'stay', v_plan -> 'stay',
                              'takes', v_plan -> 'takes', 'apart', v_plan -> 'apart'));
end;
$function$;
revoke execute on function public.records_join_v1(uuid, uuid, uuid, text, uuid) from public, anon;
grant execute on function public.records_join_v1(uuid, uuid, uuid, text, uuid) to authenticated;

-- Takes a joining back as long as nothing that moved was used.
-- restates 1441
CREATE OR REPLACE FUNCTION public.records_separate_v1(p_workspace uuid, p_joining uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text := md5(concat_ws('|', p_workspace, p_joining));
  v_done jsonb;
  j public.record_joinings;
  v_row jsonb;
  v_rule public.member_column_decisions;
  v_now text;
  v_used text[] := '{}';
begin
  perform public.records_join_guard(p_workspace);
  v_done := public.request_begin(p_workspace, p_request_id, 'records_separate', v_digest);
  if v_done is not null then return v_done || jsonb_build_object('replayed', true); end if;
  select * into j from public.record_joinings where id = p_joining and workspace_id = p_workspace;
  if j.id is null then raise exception 'unknown joining' using errcode = 'DKQ06', detail = 'joining_id'; end if;
  -- the records before the joining, in the order the joining takes them
  perform 1 from public.members m where m.workspace_id = p_workspace and m.id in (j.stays_id, j.goes_id) order by m.id for update;
  select * into j from public.record_joinings where id = p_joining for update;
  -- somebody else decides about a person's own records, as with the joining
  if exists (select 1 from public.members m
              where m.id in (j.stays_id, j.goes_id, public.member_record_kept(j.stays_id)) and m.user_id = auth.uid()) then
    perform public.refuse('DKU22', '{"reasons": ["own_record"]}'::jsonb, 'somebody else has to separate your own records');
  end if;
  if j.separated_at is not null then
    perform public.refuse('DKU24', '{"used": ["separated"]}'::jsonb, 'these records are separated already');
  end if;
  for v_row in select value from jsonb_array_elements(j.moved) loop
    -- as with the joining: whoever holds the row may be waiting for the record
    begin
      execute format('select md5(public.record_join_row(to_jsonb(t))::text) from public.%I t where t.id = $1 for update nowait', v_row ->> 'table')
        into v_now using (v_row ->> 'id')::uuid;
    exception when lock_not_available then
      perform public.refuse('DKU23', null, 'one of the records is being changed by somebody else');
    end;
    -- a pass without a number of sessions does not change when it is used
    if v_now is distinct from v_row ->> 'after'
       or (v_row ->> 'table' = 'session_entitlements'
           and exists (select 1 from public.session_entitlement_uses u
                        where u.entitlement_id = (v_row ->> 'id')::uuid and u.created_datetime >= j.joined_at))
       -- a booking does not change when something is agreed on it
       or (v_row ->> 'table' = 'reservations'
           and public.reservation_agreed((v_row ->> 'id')::uuid)) then
      v_used := v_used || (v_row ->> 'table');
    end if;
  end loop;
  if v_used <> '{}' then
    perform public.refuse('DKU24', jsonb_build_object('used', (select jsonb_agg(distinct x) from unnest(v_used) x)),
                          'something that moved was used since');
  end if;
  perform set_config('deskilo.records_joining', 'on', true);
  for v_row in select value from jsonb_array_elements(j.moved) loop
    select * into v_rule from public.member_column_decisions d where d.table_name = v_row ->> 'table' and d.moves_when is not null;
    execute format('update public.%I t set %I = $2 %s where t.id = $1', v_rule.table_name, v_rule.column_name,
                   case v_rule.table_name when 'customer_addresses' then ', default_for_delivery = $3'
                     when 'customer_contacts' then ', preferred = $3' when 'customer_item_codes' then ', preferred = $3'
                     else ', id = case when $3 is null then t.id else t.id end' end)
      using (v_row ->> 'id')::uuid, j.goes_id, coalesce((v_row ->> 'preferred')::boolean, false);
  end loop;
  perform public.record_numbers_return(j.stays_id, j.goes_id, j.taken);
  update public.members set joined_into = null where id = j.goes_id;
  perform set_config('deskilo.records_joining', '', true);
  update public.record_joinings set separated_at = now(), separated_by = public.session_caller_member(p_workspace) where id = j.id;
  return public.request_finish(p_workspace, p_request_id, 'records_separate', v_digest,
           jsonb_build_object('id', j.id, 'stays', j.stays_id, 'goes', j.goes_id, 'returned', jsonb_array_length(j.moved)));
end;
$function$;
revoke execute on function public.records_separate_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.records_separate_v1(uuid, uuid, uuid) to authenticated;

-- ── 3. erasing in one business ───────────────────────────────────────────────────────────────────────────────────────

-- What the profile of an account is still needed for: memberships that are active, paused or waiting, and a live access to
-- invoices. A business is named only to its members. With p_leaving the answer is the one after that membership is erased:
-- without it, without the accesses to its own records, and without the membership of a test twin that ends with it.
create function public.profile_needs(p_user uuid, p_leaving uuid)
returns jsonb language sql stable security definer set search_path to 'public' as $function$
  select coalesce(jsonb_agg(x.need order by x.place, x.need ->> 'business'), '[]'::jsonb) from (
    select distinct case m.status when 'active' then 1 when 'paused' then 2 else 3 end as place,
           case m.status when 'active' then jsonb_build_object('why', 'member', 'business', w.name)
                         when 'paused' then jsonb_build_object('why', 'paused', 'business', w.name)
                         else jsonb_build_object('why', 'request') end as need
      from public.members m join public.workspaces w on w.id = m.workspace_id
     where m.user_id = p_user and m.status in ('active', 'paused', 'pending') and m.id is distinct from p_leaving
       and not exists (
         select 1 from public.members l
           join public.workspaces lw on lw.id = l.workspace_id
           join public.members a on a.workspace_id = lw.id and a.is_owner and a.status = 'active'
           join public.members b on b.workspace_id = w.id and b.user_id = a.user_id and b.is_owner and b.status = 'active'
          where l.id = p_leaving and lw.pair_id = w.pair_id and lw.id <> w.id and not m.is_owner)
    union all
    select 4, jsonb_build_object('why', 'invoices')
     where exists (select 1 from public.billing_access_grants g
                    where g.principal_user_id = p_user and g.revoked_at is null
                      and not g.financial_subject_id = any (coalesce(public.member_records(p_leaving), '{}')))) x
$function$;
revoke execute on function public.profile_needs(uuid, uuid) from public, anon, authenticated;

-- The caller's own membership that can be erased: an active one, or a paused one, which has a person's data as well.
create function public.my_erasable_member(p_workspace_id uuid)
returns public.members language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_member public.members;
begin
  select * into v_member from public.members
   where workspace_id = p_workspace_id and user_id = auth.uid() and status in ('active', 'paused');
  if v_member.id is null then
    raise exception 'not a member of this workspace' using errcode = 'DKK28';
  end if;
  return v_member;
end;
$function$;
revoke execute on function public.my_erasable_member(uuid) from public, anon, authenticated;

-- Erases what a business holds of the record p_member and of those joined into it.
-- restates 1441
CREATE OR REPLACE FUNCTION public.member_records_erase(p_workspace uuid, p_member uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
begin
  foreach v_id in array public.member_records(p_member) loop
    delete from public.member_notes where from_member_id = v_id;
    perform public.customer_addresses_erase(p_workspace, v_id);
    perform public.take_on_values_erase(p_workspace, v_id);
    perform public.member_absences_erase(p_workspace, v_id);
    perform public.client_records_erase(p_workspace, v_id);
    perform public.employee_bank_erase(p_workspace, v_id);
    if v_id <> p_member then
      update public.billing_parties set first_name = '', last_name = '-', company = '', street = '', postal_code = '', city = '', email = '',
             phone = '', vat_id = '', legal_id = '', archived_at = coalesce(archived_at, now()), revision = revision + 1
       where member_id = v_id;
      -- a billing customer holds no managed profile, and is not to be written there
      update public.members set managed_identity = '{}'::jsonb, managed_name = ''
       where id = v_id and status <> 'customer' and (managed_identity <> '{}'::jsonb or managed_name <> '');
      -- the kept profile itself, of which the row above holds a short copy
      delete from public.managed_identities where member_id = v_id;
      perform public.billing_access_end_all(v_id, 'the membership was erased');
    end if;
  end loop;
end;
$function$;
revoke execute on function public.member_records_erase(uuid, uuid) from public, anon, authenticated;

-- Ends the caller's membership in one business and erases their data there; the profile goes when nothing else needs it.
-- restates 1350
CREATE OR REPLACE FUNCTION public.erase_my_membership(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.members;
begin
  v_me := public.my_erasable_member(p_workspace_id);
  -- a workspace may turn direct access off; its controllers never are.
  if not coalesce((public.setting_value(p_workspace_id, 'privacy.member_self_service') #>> '{}')::boolean, true)
     and not public.rights_controller(p_workspace_id) then
    raise exception 'privacy_self_service_off: file a rights request instead'
      using errcode = 'DKZ01';
  end if;
  if v_me.is_owner then
    raise exception 'an owner must hand the workspace over before leaving' using errcode = 'DKN01';
  end if;
  update public.reservations set status = 'cancelled'
   where member_id = v_me.id and status in ('reserved', 'checked_in');
  perform public.member_records_erase(p_workspace_id, v_me.id);
  -- the answers this member gave to the workspace's own
  -- questions. Every one is personal (`field_answer_is_personal`); only
  -- a documented retention hold keeps one, stamped with its basis and
  -- expiry. The junction first: its rows point at the values about to
  -- go.
  update public.workspace_field_values v
     set held_until = now() + make_interval(days => h.retain_days),
         hold_basis = h.basis
    from public.workspace_field_retention_holds h
   where h.definition_id = v.definition_id
     and h.workspace_id = v.workspace_id
     and v.member_id = any (public.member_records(v_me.id))
     and v.held_until is null;
  delete from public.workspace_field_value_options vo
   using public.workspace_field_values v
   where vo.value_id = v.id and v.member_id = any (public.member_records(v_me.id))
     and public.field_answer_is_personal(v.member_id)
     and v.held_until is null;
  delete from public.workspace_field_values v
   where v.member_id = any (public.member_records(v_me.id))
     and public.field_answer_is_personal(v.member_id)
     and v.held_until is null;
  -- nothing scheduled for an erased membership fires
  update public.member_term_changes
     set state = 'cancelled', reason = 'the membership was erased'
   where member_id = v_me.id and state in ('pending', 'scheduled');
  perform set_config('deskilo.term_change_applying', 'on', true);
  perform set_config('deskilo.member_erasure', 'on', true);
  update public.members set status = 'exited', is_admin = false
   where id = v_me.id;
  perform set_config('deskilo.term_change_applying', '', true);
  update public.billing_parties set archived_at = now(), revision = revision + 1
   where member_id = v_me.id and archived_at is null;
  perform public.billing_access_end_all(v_me.id, 'the membership was erased');
  -- Two businesses left at the same moment wait for each other here: the second one finds the first one left, and clears.
  perform 1 from public.profiles where id = v_me.user_id for update;
  if public.profile_needs(v_me.user_id, null) = '[]'::jsonb then
    update public.profiles
       set display_name = '', whatsapp = '', whatsapp_typed = '', status_text = '', address = '',
           vat_id = '', avatar_path = null,
           courtesy = '', first_name = '', last_name = '', company = '',
           street = '', postal_code = '', city = '', country_code = '', subdivision = '',
           phone = '', email = '', legal_id = ''
     where id = v_me.user_id;
    delete from public.profile_birthdays where user_id = v_me.user_id;
  end if;
end;
$function$;
revoke execute on function public.erase_my_membership(uuid) from public, anon;

-- What an erasure in this business would remove and keep, and why.
-- restates 1342: 10 of 85 lines change
CREATE OR REPLACE FUNCTION public.preview_my_erasure(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.members;
  v_country text;
  v_needs jsonb;
begin
  v_me := public.my_erasable_member(p_workspace_id);
  select w.country_code into v_country from public.workspaces w where w.id = p_workspace_id;
  v_needs := public.profile_needs(v_me.user_id, v_me.id);
  return jsonb_build_object(
    'removed', jsonb_build_array(
      jsonb_build_object('store', 'messages_sent', 'count',
        (select count(*) from public.member_notes where from_member_id = any (public.member_records(v_me.id)))),
      jsonb_build_object('store', 'custom_answers', 'count',
        (select count(*) from public.workspace_field_values v
          where v.member_id = any (public.member_records(v_me.id)) and v.held_until is null
            and not exists (select 1 from public.workspace_field_retention_holds h
                             where h.definition_id = v.definition_id))),
      jsonb_build_object('store', 'absences', 'count',
        (select count(*) from public.member_absences where member_id = any (public.member_records(v_me.id)))),
      jsonb_build_object('store', 'profile', 'count', case when v_needs = '[]'::jsonb then 1 else 0 end,
        'note', case when v_needs = '[]'::jsonb then 'name, contact and identity details, address, birthday, photo, WhatsApp, status and VAT id are cleared'
                     else 'kept while something else of yours needs it' end)),
    'restricted', jsonb_build_array(
      jsonb_build_object('store', 'open_reservations', 'count',
        (select count(*) from public.reservations
          where member_id = any (public.member_records(v_me.id)) and status in ('reserved', 'checked_in')),
        'note', 'cancelled')),
    'retained', jsonb_build_array(
      jsonb_build_object('store', 'invoices', 'count',
        (select count(*) from public.invoices where member_id = any (public.member_records(v_me.id))),
        'basis', 'accounting evidence the space must keep; issued documents are not rewritten',
        'period', coalesce((public.retention_rule_for(p_workspace_id, 'invoice') ->> 'years') || ' years'
                           || case when public.retention_rule_for(p_workspace_id, 'invoice') ->> 'from' = 'fiscal_year_end'
                                   then ' from the end of the fiscal year' else ' from the document date' end
                           || ' (' || (case when public.retention_rule_for(p_workspace_id, 'invoice') ->> 'country' = '*' then 'default rule'
                                            else public.retention_rule_for(p_workspace_id, 'invoice') ->> 'country' end) || ')',
                           'the statutory accounting period of ' || coalesce(v_country, 'the workspace''s country')),
        'until', public.retention_member_records(p_workspace_id, v_me.id, 'invoices') ->> 'retain_until',
        'retention', public.retention_member_records(p_workspace_id, v_me.id, 'invoices')),
      jsonb_build_object('store', 'ledger_entries', 'count',
        (select count(*) from public.ledger_entries where member_id = any (public.member_records(v_me.id))),
        'basis', 'the space''s accounts',
        'period', coalesce((public.retention_rule_for(p_workspace_id, 'books') ->> 'years') || ' years'
                           || case when public.retention_rule_for(p_workspace_id, 'books') ->> 'from' = 'fiscal_year_end'
                                   then ' from the end of the fiscal year' else ' from the document date' end
                           || ' (' || (case when public.retention_rule_for(p_workspace_id, 'books') ->> 'country' = '*' then 'default rule'
                                            else public.retention_rule_for(p_workspace_id, 'books') ->> 'country' end) || ')',
                           'the statutory accounting period of ' || coalesce(v_country, 'the workspace''s country')),
        'until', public.retention_member_records(p_workspace_id, v_me.id, 'ledger_entries') ->> 'retain_until',
        'retention', public.retention_member_records(p_workspace_id, v_me.id, 'ledger_entries')),
      jsonb_build_object('store', 'past_reservations', 'count',
        (select count(*) from public.reservations
          where member_id = any (public.member_records(v_me.id)) and status not in ('reserved', 'checked_in')),
        'basis', 'the space''s occupancy record',
        'period', 'the workspace''s booking-history limit'),
      jsonb_build_object('store', 'membership_row', 'count', 1,
        'basis', 'links the retained records above; pseudonymous (a UUID), not anonymous',
        'period', 'the life of the space'),
      jsonb_build_object('store', 'client_records',
        'basis', 'the business keeps what it must keep by its own duty',
        'period', 'until that duty ends'),
      jsonb_build_object('store', 'custom_answers_under_hold', 'count',
        (select count(*) from public.workspace_field_values v
          join public.workspace_field_retention_holds h on h.definition_id = v.definition_id
          where v.member_id = any (public.member_records(v_me.id))),
        'basis', 'a retention hold the owner documented for that question',
        'period', 'the hold''s own period, then deleted'))
      -- why the profile stays; one that goes is named among what is removed
      || case when v_needs = '[]'::jsonb then '[]'::jsonb
              else jsonb_build_array(jsonb_build_object('store', 'profile', 'count', 1, 'kept_for', v_needs)) end,
    'pending_external', jsonb_build_array(
      jsonb_build_object('store', 'other_installations',
        'note', 'another DesKilo installation is a separate controller; ask it directly'),
      jsonb_build_object('store', 'device_caches',
        'note', 'cleared when you sign out of each device'),
      jsonb_build_object('store', 'operator_backups',
        'note', 'expire on the operator''s backup rotation'))
  );
end $function$;
revoke execute on function public.preview_my_erasure(uuid) from public, anon;

-- ── the shipped privacy notice ───────────────────────────────────────────────────────────────────────────────────────

-- The app asks for the version the server publishes. The sentence on how long a profile stays has changed, so the shipped notice
-- is published under the version of the new text, and everybody is asked once more. A notice an operator has published is their
-- own and stays: publish_privacy_notice takes the mark "seeded" off.
do $notice$
declare v_manifest jsonb;
begin
  update public.privacy_notices set status = 'superseded'
   where space_id is null and status = 'published' and manifest ->> 'seeded' = 'true'
  returning manifest into v_manifest;
  if v_manifest is not null then
    insert into public.privacy_notices (space_id, version, manifest, status, published_at)
    values (null, '2026-12-27', v_manifest, 'published', now());
  end if;
end $notice$;

select public.set_deskilo_schema_version(1459);
