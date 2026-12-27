-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.records_join_plan(p_workspace uuid, p_stays uuid, p_goes uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  s public.members;
  g public.members;
  v_s jsonb := public.record_join_details(p_stays, false);
  v_g jsonb := public.record_join_details(p_goes, false);
  v_rule public.member_column_decisions;
  v_no text[] := '{}';
  v_rows jsonb;
  v_moves jsonb := '{}'::jsonb;
  v_moved jsonb := '[]'::jsonb;
  v_hit boolean;
  v_member uuid;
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
  if upper(regexp_replace(v_s ->> 'vat_id', '[^A-Za-z0-9]', '', 'g')) <> upper(regexp_replace(v_g ->> 'vat_id', '[^A-Za-z0-9]', '', 'g'))
     and v_s ->> 'vat_id' <> '' and v_g ->> 'vat_id' <> '' then v_no := v_no || 'vat_id'::text; end if;
  if upper(regexp_replace(v_s ->> 'legal_id', '[^A-Za-z0-9]', '', 'g')) <> upper(regexp_replace(v_g ->> 'legal_id', '[^A-Za-z0-9]', '', 'g'))
     and v_s ->> 'legal_id' <> '' and v_g ->> 'legal_id' <> '' then v_no := v_no || 'legal_id'::text; end if;
  if (v_s ->> 'company' = '') <> (v_g ->> 'company' = '') then v_no := v_no || 'person_and_company'::text; end if;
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
  select coalesce(array_agg(distinct x order by x), '{}') into v_no from unnest(v_no) x;
  return jsonb_build_object(
    'stays', s.id, 'goes', g.id, 'refused', to_jsonb(v_no), 'moves', v_moves, 'moved', v_moved,
    'stay', jsonb_build_object(
      -- numbers and amounts of invoices are for who sees the finances of this record; null says they are not shown
      'invoices', case when public.may_view_member_finances(g.id)
                       then (select count(*) from public.invoices i where i.member_id = any (public.member_records(g.id))) end,
      'past_classes', (select count(*) from public.session_bookings b join public.sessions x on x.id = b.session_id
                        where b.member_id = any (public.member_records(g.id)) and x.starts_at <= now())),
    'open', case when public.may_view_member_finances(g.id) then (select coalesce(jsonb_object_agg(o.currency, o.cents), '{}'::jsonb)
               from (select i.currency, sum(i.amount_cents) as cents
                       from public.customer_statement_items(p_workspace, g.id, 'infinity'::timestamptz) i group by i.currency) o) end,
    'revision', md5(public.record_join_row(to_jsonb(s))::text || public.record_join_row(to_jsonb(g))::text || v_s::text || v_g::text || v_moved::text));
end;
$function$
