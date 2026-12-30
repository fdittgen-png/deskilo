-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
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
                        where b.member_id = any (public.member_records(g.id)) and x.starts_at <= public.business_now(p_workspace))),
    'open', case when public.may_view_member_finances(g.id) then (select coalesce(jsonb_object_agg(o.currency, o.cents), '{}'::jsonb)
               from (select i.currency, sum(i.amount_cents) as cents
                       from public.customer_statement_items(p_workspace, g.id, 'infinity'::timestamptz) i group by i.currency) o) end,
    -- made of what the caller is shown: a value that is hidden would show through a digest that changes with it
    'revision', case when not 'details_not_seen' = any (v_no) then md5(
      (public.record_join_row(to_jsonb(s)) - v_hidden)::text || (public.record_join_row(to_jsonb(g)) - v_hidden)::text
      || v_ss::text || v_gs::text || v_moved::text) end);
end;
$function$
