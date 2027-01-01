-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Each party sees its own, and nothing after its access ends.
--
-- One business is filled with a row of every kind of data it can hold, and each row says in its texts whose it is. Then
-- every person asks for everything: each table, and each function a signed-in person may call, with the business named.
-- What comes back is searched for those marks. So each pair of a role or a right and a kind of data is either named here
-- as open or refused, and a new table or function takes part without a word in this file.
--
-- Who asks: the owner, a stranger, somebody who left, who waits to be let in, who pauses, a member, a teacher, a former
-- teacher, two customers of whom one may no longer read bills, an assistant, and a member with each right alone. One
-- person works for two businesses and reads the bills of a customer in a third, before and after each of these ends.
--
-- The checks of the tables are taken off while the rows are made, because the rows only have to be there, not to make sense.
-- A failure gives a count and no name. To see the names on your own machine, select from the two sides of the comparison
-- before the assertion and run only this file: db.py --no-write 1012
begin;
select plan(16);
set local client_min_messages = error;
set local statement_timeout = 0;
set local temp_file_limit = '64MB';
create temp table unbounded (fn text) on commit drop;
create temp table seed_ids (tbl text, id uuid, ws uuid, whose text, tid tid) on commit drop;
create temp table person (who text primary key, claims text) on commit drop;
create temp table unfilled (tbl text, why text) on commit drop;
create temp table told (phase text, who text, ws uuid, whose text, kind text, way text) on commit drop;
create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('00000000-0000-4000-8000-00005180' || lpad(n::text, 4, '0'))::uuid $$;

-- what the generic rows still cannot satisfy: the checks, references and triggers of the tables not filled yet
create function pg_temp.loosen() returns text[] language plpgsql as $l$
declare k record; t text[];
begin
 set constraints all immediate;
 select array_agg(c.relname::text) into t from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r'
   and exists (select 1 from pg_attribute a where a.attrelid = c.oid and a.attname = 'workspace_id' and not a.attisdropped)
   and not exists (select 1 from seed_ids s where s.tbl = c.relname);
 for k in select conname, conrelid::regclass::text tbl from pg_constraint where contype in ('c', 'f', 'x') and conrelid in (select format('public.%I', x)::regclass from unnest(t) x) loop
  execute format('alter table %s drop constraint if exists %I', k.tbl, k.conname);
 end loop;
 for k in select unnest(t) tbl loop execute format('alter table public.%I disable trigger user', k.tbl); end loop;
 return t;
end $l$;
create temp table fk_of (tbl text, col text, target text) on commit drop;
insert into fk_of select distinct on (c.relname, a.attname) c.relname, a.attname, r.relname from pg_constraint k join pg_class c on c.oid = k.conrelid join pg_class r on r.oid = k.confrelid
  join pg_attribute a on a.attrelid = k.conrelid and a.attnum = any(k.conkey) where k.contype = 'f' and c.relnamespace = 'public'::regnamespace and (r.relname = 'workspaces') = (a.attname = 'workspace_id') order by 1, 2, r.relname;
create function pg_temp.fill(p_ws uuid, p_member uuid, p_user uuid, p_whose text, p_only text[] default null)
returns text[] language plpgsql as $fill$
declare
  pass int; progress boolean; t record; col record;
  cols text; vals text; v text; new_id uuid; new_tid tid; ok boolean;
  seeded text[] := '{}'; allowed text;
begin
  for pass in 1..8 loop
    progress := false;
    for t in
      select c.oid, c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
       where n.nspname = 'public' and c.relkind = 'r'
         and c.relname not in ('members', 'workspaces')
         and exists (select 1 from pg_attribute a
                      where a.attrelid = c.oid and a.attname = 'workspace_id'
                        and a.attnum > 0 and not a.attisdropped)
         and not exists (select 1 from seed_ids s where s.tbl = c.relname and s.ws = p_ws and s.whose = p_whose)
         and (p_only is null or c.relname = any(p_only))
       order by c.relname
    loop
      cols := ''; vals := ''; ok := true;
      for col in
        select a.attname, format_type(a.atttypid, a.atttypmod) as typ,
               (select f.target from fk_of f where f.tbl = t.relname and f.col = a.attname) as fk
          from pg_attribute a
         where a.attrelid = t.oid and a.attnum > 0 and not a.attisdropped
           and a.attnotnull and a.attidentity = ''
           and not exists (select 1 from pg_attrdef d
                            where d.adrelid = a.attrelid and d.adnum = a.attnum)
         order by a.attnum
      loop
        if col.attname = 'workspace_id' or col.fk = 'workspaces' then
          v := quote_literal(p_ws) || '::uuid';
        elsif col.fk = 'members' then
          v := quote_literal(p_member) || '::uuid';
        elsif col.fk in ('users', 'profiles') then
          v := quote_literal(p_user) || '::uuid';
        elsif col.fk is not null then
          select s.id::text into v from pg_temp.seed_ids s where s.tbl = col.fk and s.ws = p_ws order by s.whose <> p_whose, s.id limit 1;
          if v is null then if p_only is null then ok := false; exit; end if; v := gen_random_uuid()::text; end if;
          v := quote_literal(v) || '::uuid';
        elsif col.typ ~ '\[\]$' then v := quote_literal('{}') || '::' || col.typ;
        elsif col.typ ~ '^(text|character)' then
          select (regexp_match(pg_get_constraintdef(k.oid),
                               '''([a-zA-Z0-9_-]+)''::text'))[1]
            into allowed
            from pg_constraint k
           where k.conrelid = t.oid and k.contype = 'c'
             and pg_get_constraintdef(k.oid) like '%' || col.attname || '%'
             and pg_get_constraintdef(k.oid) like '%ANY (ARRAY%'
           limit 1;
          v := quote_literal(coalesce(allowed, case when pass % 2 = 1 then p_whose || ':' || t.relname || ';' else left(md5(p_whose || t.relname), 6) end));
        elsif col.typ ~ '^json' then v := quote_literal('{}') || '::jsonb';
        elsif col.typ ~ '^bool' then v := 'false';
        elsif col.typ ~ '^(small|big)?int' then v := '1';
        elsif col.typ ~ '^numeric' then v := '0';
        elsif col.typ ~ '^timestamp' then v := 'now()';
        elsif col.typ ~ '^date' then v := 'current_date';
        elsif col.typ = 'uuid' then v := quote_literal(gen_random_uuid()) || '::uuid';
        elsif col.typ = 'bytea' then v := quote_literal('\x01') || '::bytea';
        elsif col.typ = 'interval' then v := quote_literal('1 hour') || '::interval';
        elsif col.typ ~ '^time' then v := quote_literal('10:00') || '::time';
        elsif col.typ ~ 'range$' then v := quote_literal('empty') || '::' || col.typ;
        elsif col.typ in ('inet', 'cidr') then v := quote_literal('10.0.0.1') || '::inet';
        else ok := false; exit;
        end if;
        cols := cols || case when cols = '' then '' else ', ' end || quote_ident(col.attname);
        vals := vals || case when vals = '' then '' else ', ' end || v;
      end loop;
      if not ok then if p_only is not null then insert into pg_temp.unfilled values (t.relname, 'column ' || col.attname || ' ' || col.typ); end if; continue; end if;
      begin
        execute format('insert into public.%I as t (%s) values (%s) returning (to_jsonb(t) ->> ''id'')::uuid, t.ctid',
                       t.relname, cols, vals) into new_id, new_tid;
        seeded := seeded || t.relname;
        insert into pg_temp.seed_ids values (t.relname, new_id, p_ws, p_whose, new_tid);
        progress := true;
      exception when others then
        -- A check constraint, a unique index or a trigger this seeder
        -- cannot satisfy. Named in the diagnostic, not swallowed.
        -- a trigger of another table made this one's row already: it is the row of whom it names
        if sqlstate = '23505' then
          new_tid := null;
          execute format('select (to_jsonb(t) ->> ''id'')::uuid, t.ctid from public.%I t where t.workspace_id = %L and exists (select 1 from pg_temp.seed_ids s
            where s.ws = %L and s.whose = %L and s.tbl <> ''workspaces'' and to_jsonb(t)::text like ''%%'' || s.id || ''%%'') limit 1', t.relname, p_ws, p_ws, p_whose) into new_id, new_tid;
          if new_tid is not null then insert into pg_temp.seed_ids values (t.relname, new_id, p_ws, p_whose, new_tid); progress := true; continue; end if;
        end if;
        if p_only is not null then insert into pg_temp.unfilled values (t.relname, sqlstate || ' ' || sqlerrm); end if;
      end;
    end loop;
    exit when not progress and pass > 2;
  end loop;
  return seeded;
end;
$fill$;
create function pg_temp.mark() returns void language plpgsql as $m$
declare s record; c record;
begin
 for s in select * from seed_ids where tbl not in ('workspaces', 'members') loop
  for c in select a.attname from pg_attribute a where a.attrelid = format('public.%I', s.tbl)::regclass and a.attnum > 0 and not a.attisdropped
    and a.atttypid = 'text'::regtype and a.attgenerated = '' loop
   begin execute format('update public.%I set %I = %L where id = %L', s.tbl, c.attname, s.whose || ':' || s.tbl || ';', s.id);
   exception when others then null; end;
  end loop;
 end loop;
end $m$;
create temp table given (fn text, arg text, val text) on commit drop;
insert into given values
  ('purchase_payables_page_v1', 'p_creditor_kind', 'supplier'),
  ('request_party_link_v1', 'p_kind', 'supplier'),
  ('session_entitlement_sell_v1', 'p_policy', 'settled'),
  ('session_deposit_reconcile_v1', 'p_outcome', 'refunded'),
  ('set_capability_state_v1', 'p_key', 'accountingConnectors'),
  ('set_capability_state_v1', 'p_to', 'servicing'),
  ('set_document_payment_terms_v1', 'p_document', 'quote'),
  ('set_personal_preferences', 'p_expected_account', null),
  ('set_visibility', 'p_field', 'about'),
  ('set_visibility', 'p_audience', 'chosen_spaces'),
  ('save_workspace_settings', 'p_expected_modified', null),
  ('submit_rights_request', 'p_kind', 'access'),
  ('set_setting', 'p_key', 'bi.batch_max_requests'),
  ('setting_value', 'p_key', 'bi.batch_max_requests'),
  ('bi_query_batch_v1', 'p_requests', '[{"request_key": "a", "metric_id": "finance.invoiced", "from_month": "2026-09", "to_month": "2026-09"}]'),
  ('mcp_execute_v1', 'p_operation', 'get_capabilities');

create function pg_temp.sample(p_ws uuid, p_fn text, p_arg text, p_type text) returns text language plpgsql stable as $$
declare
  v_base text := regexp_replace(p_arg, '^p_|_ids?$', '', 'g');
  v text;
begin
  if exists (select 1 from given g where g.fn = p_fn and g.arg = p_arg) then
    return (select quote_nullable(g.val) || '::' || p_type from given g where g.fn = p_fn and g.arg = p_arg);
  end if;
  if p_type in ('uuid', 'uuid[]') then
    select s.id::text into v from seed_ids s
     where s.ws = p_ws and (s.tbl in (v_base || 's', v_base || 'es', regexp_replace(v_base, 'y$', 'ies'))
        or s.tbl like '%\_' || v_base || 's'
        or (s.tbl = 'members' and v_base ~ 'member|subject|holder|person|customer'))
     order by length(s.tbl), s.tbl, s.whose desc limit 1;
    v := coalesce(v, gen_random_uuid()::text);
    return quote_literal(case when p_type = 'uuid' then v else '{' || v || '}' end) || '::' || p_type;
  end if;
  v := case
    when p_type = 'text' and p_arg ~ 'currency' then 'EUR'
    when p_type = 'text' and p_arg ~ 'country' then 'FR'
    when p_type = 'text' and p_arg ~ 'period|month|^p_(from|to)$' then '2026-09'
    when p_type = 'text' then 'x'
    when p_type = 'text[]' then '{x}'
    when p_type = 'boolean' then 'true'
    when p_type ~ '^(smallint|integer|bigint|numeric)' then '1'
    when p_type ~ '^json' and p_arg ~ 'lines|levels|tenders|shares|requests|days|accessories|allocations|rows|fees|denominations'
      then '[]'
    when p_type ~ '^json' then '{}'
    when p_type = 'date' then case when p_arg ~ '_to|end|until|due' then '2026-09-30' else '2026-09-01' end
    when p_type ~ '^timestamp' then (now() + case when p_arg ~ '_to|end|until' then interval '26 hours' else interval '1 day' end)::text
  end;
  return quote_nullable(v) || '::' || p_type;
end;
$$;


create function pg_temp.ask(p_claims text, p_fn text, p_call text, p_void boolean) returns text language plpgsql as $$
declare v jsonb; r text;
begin
  begin
    perform set_config('request.jwt.claims', p_claims, true);
    perform set_config('request.method', 'POST', true);
    perform set_config('request.path', '/rpc/' || p_fn, true);
    set local role authenticated;
    perform public.mcp_pre_request();
    if p_void then execute 'select ' || p_call;
    else execute 'select jsonb_agg(to_jsonb(t)) from (select * from ' || p_call || ' limit 200) t' into v; end if;
    r := coalesce(v::text, '');
    raise exception using errcode = 'P0B35', message = 'undo';
  exception when sqlstate 'P0B35' then null;
    when configuration_limit_exceeded then r := null; insert into unbounded values (p_fn);
    when query_canceled or assert_failure or others then r := null; end;
  reset role;
  return r;
end $$;
-- everything one person is told about one business: each table, then each function [p_fns] (all for null)
create function pg_temp.sweep(p_phase text, p_who text, p_ws uuid, p_fns text[] default null, p_mine boolean default true) returns void language plpgsql as $sweep$
declare f record; a record; t record; c text; v_pass int; v_args text; v_null boolean; r text; n int; c_all int;
begin
  select claims into c from person where who = p_who;
  for t in select tbl, whose, array_agg(id) filter (where id is not null) ids, array_agg(tid) filter (where tid is not null) tids from seed_ids where ws = p_ws and (p_mine or whose ~ '^other') group by tbl, whose loop
   n := 0;
   begin
    perform set_config('request.jwt.claims', c, true); set local role authenticated;
    if t.ids is not null then execute format('select count(*) from public.%I where id = any(%L::uuid[])', t.tbl, t.ids) into n;
    else execute format('select count(*) from public.%I where ctid = any(%L::tid[])', t.tbl, t.tids) into n; end if;
   exception when others then n := 0;
    -- a table of which only some columns are open does not say where a row stands: all its rows were read, or none
    begin c_all := (select count(*) from seed_ids s where s.ws = p_ws and s.tbl = t.tbl);
     perform set_config('request.jwt.claims', c, true); set local role authenticated;
     execute format('select case when count(*) >= %s then 1 else 0 end from public.%I where workspace_id = %L', c_all, t.tbl, p_ws) into n;
    exception when others then null; end;
   end;
   reset role;
   if n > 0 then insert into told values (p_phase, p_who, p_ws, t.whose, t.tbl, 'table'); end if;
  end loop;
  for f in select p.oid, p.proname, p.proisstrict, p.prorettype = 'void'::regtype as is_void, p.pronargs - p.pronargdefaults as required,
           p.oid::regprocedure::text as fn,
           (select array_agg(n.name order by n.i) from unnest(p.proargnames) with ordinality n(name, i) where coalesce(p.proargmodes[n.i::int], 'i') in ('i', 'b', 'v')) as names,
           p.proargtypes::oid[] as types
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and (p.proretset or p.prorettype in ('text'::regtype, 'json'::regtype, 'jsonb'::regtype, 'record'::regtype) or (select y.typtype from pg_type y where y.oid = p.prorettype) = 'c')
       and has_function_privilege('authenticated', p.oid, 'execute') and (p_fns is null or p.oid::regprocedure::text = any(p_fns))
       and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e') loop
      for v_pass in 1..3 loop
        v_args := ''; v_null := false;
        for a in select x.name, format_type(x.typ, null) as typ, x.i from unnest(f.names, f.types) with ordinality x(name, typ, i) loop
          if a.typ in ('uuid', 'uuid[]') and a.name ~ '^ws$|(^|_)(work)?spaces?(_ids?)?$|(^|_)business(_id)?$' then
            v_args := v_args || format(', %I => %L::%s', a.name, case when a.typ = 'uuid' then p_ws::text else '{' || p_ws || '}' end, a.typ);
          elsif a.i > f.required and v_pass <> 2 then continue;
          elsif v_pass = 1 or (v_pass = 3 and a.typ in ('uuid', 'uuid[]')) then v_null := true; v_args := v_args || format(', %I => null::%s', a.name, a.typ);
          else v_args := v_args || format(', %I => %s', a.name, pg_temp.sample(p_ws, f.proname, a.name, a.typ)); end if;
        end loop;
        continue when v_null and f.proisstrict;
        r := pg_temp.ask(c, f.proname, format('public.%I(%s)', f.proname, substr(v_args, 3)), f.is_void);
        insert into told select distinct p_phase, p_who, p_ws, m[1], m[2], f.fn from regexp_matches(r, '([a-z0-9]+):([a-z_0-9]+);', 'g') m where m[1] in (select whose from seed_ids);
        exit when f.names is null;
      end loop;
  end loop;
end $sweep$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'own5180-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 15) n;
insert into person select w, jsonb_build_object('sub', pg_temp.u(i::int), 'role', 'authenticated', 'aal', 'aal2')::text
 from unnest(array['owner','subject','stranger','left','waiting','paused','member','teacher','taught_before','billing','billing_ended','holder','one','owner_b','owner_c']) with ordinality x(w, i);
insert into person select 'assistant', (claims::jsonb || '{"client_id":"an-assistant"}')::text from person where who = 'owner';
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values
 (pg_temp.u(101), 'Host', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1)), (pg_temp.u(102), 'Strangers', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(3)),
 (pg_temp.u(103), 'Second', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(14)), (pg_temp.u(104), 'Seller', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(15));
update public.workspaces set vat_regime_confirmed_at = now() where id in (pg_temp.u(101), pg_temp.u(102), pg_temp.u(103), pg_temp.u(104));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n in (1, 4), case n when 5 then 'pending' when 6 then 'paused' else 'active' end from unnest(array[1,2,4,5,6,7,8,9,12,13]) n;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
 (pg_temp.u(299), pg_temp.u(102), pg_temp.u(3), true, true, 'active'),
 (pg_temp.u(314), pg_temp.u(103), pg_temp.u(14), true, true, 'active'), (pg_temp.u(302), pg_temp.u(103), pg_temp.u(2), false, false, 'active'), (pg_temp.u(313), pg_temp.u(103), pg_temp.u(13), false, false, 'active'),
 (pg_temp.u(415), pg_temp.u(104), pg_temp.u(15), true, true, 'active');
insert into public.members (id, workspace_id, user_id, is_admin, status, origin, subscription_pct, overage_policy)
select pg_temp.u(n), pg_temp.u(w), null, false, 'customer', 'delegated', 0, 'blocked' from (values (210, 101), (211, 101), (402, 104), (413, 104)) v(n, w);
insert into public.billing_access_grants (id, workspace_id, financial_subject_id, request_id, inviter_user_id, invited_at, principal_user_id, accepted_at) values
 (pg_temp.u(510), pg_temp.u(101), pg_temp.u(210), pg_temp.u(910), pg_temp.u(1), now() - interval '2 days', pg_temp.u(10), now() - interval '1 day'),
 (pg_temp.u(511), pg_temp.u(101), pg_temp.u(211), pg_temp.u(911), pg_temp.u(1), now() - interval '2 days', pg_temp.u(11), now() - interval '1 day'),
 (pg_temp.u(513), pg_temp.u(104), pg_temp.u(413), pg_temp.u(913), pg_temp.u(15), now() - interval '2 days', pg_temp.u(13), now() - interval '1 day');
update public.billing_access_grants set revoked_at = now(), revoked_by_user_id = pg_temp.u(1) where id = pg_temp.u(511);
insert into public.session_practitioners (id, workspace_id, display_name, member_id)
select pg_temp.u(m + 400), pg_temp.u(w), 'P' || m, pg_temp.u(m) from (values (208, 101), (209, 101), (213, 101), (313, 103)) v(m, w);
insert into public.session_practitioner_engagements (id, workspace_id, practitioner_id, kind, valid_from, valid_until)
select pg_temp.u(m + 500), pg_temp.u(w), pg_temp.u(m + 400), 'employee', '2026-01-01', case m when 209 then date '2026-06-01' end from (values (208, 101), (209, 101), (213, 101), (313, 103)) v(m, w);
insert into public.session_practitioner_engagement_members (engagement_id, workspace_id, member_id)
select pg_temp.u(m + 500), pg_temp.u(w), pg_temp.u(m) from (values (208, 101), (209, 101), (213, 101), (313, 103)) v(m, w);
set constraints all immediate;
set constraints all deferred;
update public.workspaces set feature_flags = (select jsonb_object_agg(k, true) from jsonb_object_keys(public.feature_registry()) k) where id in (pg_temp.u(101), pg_temp.u(103), pg_temp.u(104));
insert into seed_ids select t, pg_temp.u(i), pg_temp.u(w), x || w from (values ('workspaces', 101, 101, 'other'), ('members', 202, 101, 'other'), ('members', 213, 101, 'mine'), ('workspaces', 103, 103, 'other'), ('members', 302, 103, 'other'), ('members', 313, 103, 'mine'), ('workspaces', 104, 104, 'other'), ('members', 402, 104, 'other'), ('members', 413, 104, 'mine')) v(t, i, w, x);
create function pg_temp.fill_all(p_only text[] default null) returns void language sql as $f$
 select pg_temp.fill(pg_temp.u(w), pg_temp.u(m), pg_temp.u(p), x || w, p_only) from (values (1, 101, 202, 2, 'other'), (2, 103, 302, 2, 'other'), (3, 104, 402, 15, 'other'), (4, 101, 213, 13, 'mine'), (5, 103, 313, 13, 'mine'), (6, 104, 413, 15, 'mine')) v(o, w, m, p, x) order by o
$f$;
do $$ declare t text[]; begin
 perform pg_temp.fill_all(); t := pg_temp.loosen(); perform pg_temp.fill_all(t);
 perform pg_temp.mark();
 perform set_config('request.jwt.claims', (select claims from person where who='left'), true); perform public.leave_workspace(pg_temp.u(101)); perform set_config('request.jwt.claims','',true); end $$;
-- What stood in the business before anybody left or lost anything is asked of the owner first: a kind the owner is never
-- told proves nothing when somebody else is not told it either. [told_by] are the functions that say something at all.
update public.stock_reversals set source_movement_id = pg_temp.u(999);  -- a return of itself does not occur: every return is a new movement
do $$ declare w text; f text[]; begin
  perform pg_temp.sweep('now', 'owner', pg_temp.u(101));
  select array_agg(distinct way) into f from told where who = 'owner' and way <> 'table';
  foreach w in array array['stranger', 'left', 'waiting', 'paused', 'member', 'teacher', 'taught_before', 'billing', 'billing_ended', 'assistant'] loop
    perform pg_temp.sweep('now', w, pg_temp.u(101), null, false);
  end loop;
  -- one person: works for two businesses and reads the invoices of a customer of a third
  perform pg_temp.sweep('before', 'one', pg_temp.u(b), f) from unnest(array[101, 103, 104]) b;
  perform set_config('request.jwt.claims', (select claims from person where who = 'one'), true);
  perform public.leave_workspace(pg_temp.u(101));
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.sweep('left', 'one', pg_temp.u(101));
  perform pg_temp.sweep('left', 'one', pg_temp.u(103), f);
  perform set_config('request.jwt.claims', (select claims from person where who = 'owner_c'), true); set local role authenticated;
  perform public.billing_access_revoke_v1('00000000-0000-4000-8000-000051800513', 'ended');
  reset role; perform set_config('request.jwt.claims', '', true);
  perform pg_temp.sweep('ended', 'one', pg_temp.u(104));
  perform pg_temp.sweep('ended', 'one', pg_temp.u(103), f);
  -- each right alone: one member holds nothing but this right
  foreach w in array public.role_permission_catalog() loop
    update public.workspaces set role_permissions = jsonb_build_object('member', jsonb_build_array(w)) where id = pg_temp.u(101);
    insert into person select w, claims from person where who = 'holder';
    perform pg_temp.sweep('now', w, pg_temp.u(101), f, false);
  end loop;
end $$;

-- the sweep finds an open door: a function that hands out a whole table is told to a stranger
create function public.zz_open_door(p_workspace_id uuid) returns jsonb language sql security definer as $f$ select jsonb_agg(to_jsonb(i)) from public.invoices i where i.workspace_id = p_workspace_id $f$;
grant execute on function public.zz_open_door(uuid) to authenticated;
insert into person select 'control', claims from person where who = 'stranger';
select pg_temp.sweep('control', 'control', pg_temp.u(101), array['zz_open_door(uuid)']);

-- What each right opens beyond what every member reads. A new kind of data gets its name in the line of each right that opens it.
create temp table opens (who text, kinds text) on commit drop;
insert into opens values
('administerClientRecords', 'client_record_consents client_record_holds'),
('approveExpenses', 'expense_occurrences expense_repartitions expense_schedules'),
('approveStockAdjustments', 'counter_goods_short counter_receipts stock_counts'),
('configureTill', 'till_layouts'),
('countStock', 'stock_count_plans'),
('deployToProd', 'party_links'),
('exportData', 'accounting_connections accounting_deliveries accounting_export_profiles accounting_maps asset_valuation_batches
  asset_valuation_rows bank_line_entries bank_line_recorded_parts billing_party_link_codes book_accounts book_exports
  book_mappings book_periods book_profiles capability_states charge_codes class_listings counter_fiscal_exports
  counter_goods_short counter_receipts counter_refunds counter_tenders counter_tills credit_note_refunds customer_addresses
  customer_contacts customer_groups customer_item_codes customer_order_revisions customer_orders customer_quote_decisions
  customer_quote_deposits customer_quote_revisions customer_quotes customer_vat_numbers einvoice_deliveries einvoice_inbox
  expense_occurrences expense_repartitions expense_schedules freelance_projects goods_deliveries goods_delivery_line_codes
  goods_home_vat_records goods_proof_records guest_participations guest_passes invoice_dunning_holds invoice_matches
  invoice_reminders item_codes item_composition_parts item_dimension_values item_dimensions item_group_history item_groups
  item_units item_variants level_sites outgoing_payments party_links premises_leases price_negotiations price_rule_lines
  project_entries project_milestones project_tasks provenance_envelopes purchase_documents purchase_lines purchase_obligations
  purchase_order_lines purchase_order_receipt_lines purchase_order_receipts purchase_order_sends purchase_orders
  purchase_supplier_credits purchase_supplier_refunds quota_extensions remote_orders rights_requests room_rental_fees
  room_rentals sales_policy_overrides space_rental_fees stock_count_plans stock_count_task_lines stock_counts
  stock_handling_units stock_locations stock_lots stock_movements stock_receipt_allocations stock_repack_lines stock_returns
  stock_reversals stock_tagged_units stock_tags stock_transfers supplier_contact_roles supplier_contacts supplier_item_mappings
  suppliers take_on_batches take_on_rows tax_exemption_certificates till_card_matches till_deposit_matches usage_records
  vat_declarations workspace_assets workspace_documents workspace_field_values workspace_vat_statuses'),
('issueInvoices', 'bank_accounts bank_line_closures bank_line_customer_payments bank_line_entries bank_line_links bank_line_pairs
  bank_line_payment_reversals bank_line_receipts bank_line_recorded_parts bank_line_reopenings bank_line_unlinks
  bank_line_unmatches bank_line_unreconciliations bank_statement_lines bank_statements billing_access_grants billing_parties
  billing_party_links billing_refusals charge_codes counter_goods_short counter_payment_reversals counter_receipt_copies
  counter_receipt_lines counter_receipts counter_refunds counter_tenders counter_tills credit_note_refunds customer_addresses
  customer_contacts customer_groups customer_item_codes customer_order_invoicings customer_order_payments
  customer_order_revisions customer_order_ship_dates customer_orders customer_quote_conversions customer_quote_decisions
  customer_quote_deposits customer_quote_revisions customer_quotes customer_vat_numbers goods_deliveries
  goods_delivery_line_codes goods_delivery_lines goods_delivery_movements goods_home_vat_records goods_proof_records
  guest_passes invoice_dunning_holds invoice_email_sends invoice_issue_notices invoice_line_tracks invoice_match_payments
  invoice_matches invoice_maturities invoice_originals invoice_reminders invoice_transmissions invoices ledger_charge_moves
  ledger_credit_moves ledger_entries payment_adjustment_answers payment_adjustments payment_intents
  purchase_order_mail_settings quota_extensions reminder_attempts reminder_email_sends reminder_intents
  service_fulfilment_invoice_links service_fulfilment_transitions service_fulfilments session_deposits session_place_purchases
  session_practitioner_billing_customers session_withdrawal_notices session_withdrawal_steps standalone_invoice_drafts
  till_card_matches till_deposit_matches usage_records verifactu_records'),
('manageBilling', 'accounting_connections accounting_deliveries accounting_maps asset_valuation_batches asset_valuation_rows
  bi_cost_allocation_rules book_accounts book_mappings book_profiles capability_states price_rule_fallbacks price_rule_lines
  provenance_envelopes provider_fee_kinds purchase_documents purchase_order_mail_settings retention_holds session_deposits
  session_place_purchases space_rental_fees supplier_bank_revisions supplier_contact_roles supplier_contacts
  supplier_review_candidates suppliers tax_exemption_certificates workspace_assets workspace_vat_statuses'),
('manageBillingCustomers', 'billing_access_grants billing_parties billing_party_links customer_addresses customer_contacts customer_groups
  customer_item_codes customer_vat_numbers session_practitioner_billing_customers'),
('manageConfiguration', 'configuration_choice_events configuration_row_origins sample_data_batches sample_data_records workspace_clock_changes
  workspace_clock_days workspace_template_applications'),
('manageDocuments', 'workspace_documents'),
('manageIntegrations', 'national_channel_authorisations workspace_whatsapp_groups'),
('manageLease', 'lease_places lease_settlements lease_terms premises_leases purchase_commitment_matches suppliers'),
('manageMembers', 'billing_party_link_codes billing_party_link_decisions data_access_log invitations member_period_terms member_term_changes
  party_link_decisions people_told_apart record_joinings'),
('manageNegotiations', 'price_negotiations'),
('managePrivacy', 'rights_requests'),
('managePurchases', 'party_links purchase_commitment_matches purchase_documents purchase_lines purchase_obligations purchase_order_lines
  purchase_order_mail_settings purchase_order_receipt_lines purchase_order_receipts purchase_order_sends purchase_orders
  purchase_settlement_allocations purchase_sources purchase_supplier_credits purchase_supplier_refunds
  session_practitioner_engagement_suppliers stock_receipt_allocations stock_reorder_points supplier_review_candidates suppliers
  till_bill_payments workspace_assets'),
('manageReservations', 'quota_extensions reservation_origins session_deposits session_join_requests session_notes session_practitioners'),
('manageServices', 'class_listings class_teacher_opt_ins item_composition_parts item_compositions session_bookings session_change_sets
  session_deposits session_enrolments session_entitlement_freezes session_entitlement_uses session_entitlements
  session_join_requests session_notes session_notice_attempts session_notice_choices session_notice_deliveries session_notices
  session_practitioner_engagement_hours session_practitioner_engagement_rooms session_practitioner_engagement_services
  session_practitioner_engagements session_practitioner_travel session_practitioners session_requests session_room_reservations
  session_rule_versions session_subscription_changes session_subscription_periods session_subscriptions'),
('manageSites', 'counter_evidence counter_exemptions counter_tse_clients counter_tse_connections counter_tse_outages counter_tse_reopenings
  desks level_sites offices room_rental_audience room_rental_fees room_rentals seats suppliers'),
('manageStock', 'counter_goods_short counter_receipts goods_again_credited item_codes item_composition_parts item_compositions
  item_dimension_values item_dimensions item_group_history item_groups item_units item_variant_values item_variants
  stock_balances stock_count_plans stock_count_task_lines stock_count_tasks stock_counts stock_handling_unit_lines
  stock_handling_unit_pieces stock_handling_units stock_locations stock_lots stock_movement_handling_units stock_movement_units
  stock_movements stock_reorder_points stock_repack_lines stock_repacks stock_returns stock_reversals stock_tagged_units
  stock_tags stock_transfer_lines stock_transfers supplier_item_mappings'),
('operateKiosk', 'kiosk_devices member_badges'),
('recordClientConsent', 'client_record_consents'),
('recordOutgoingPayments', 'bank_line_entries bank_line_payments bank_line_recorded_parts outgoing_payments purchase_supplier_refunds till_bill_payments
  till_card_matches till_deposit_matches'),
('viewFinances', 'accounting_connections accounting_deliveries accounting_maps asset_valuation_batches asset_valuation_rows bank_accounts
  bank_line_closures bank_line_customer_payments bank_line_entries bank_line_links bank_line_pairs bank_line_payment_reversals
  bank_line_payments bank_line_receipts bank_line_recorded_parts bank_line_reopenings bank_line_unlinks bank_line_unmatches
  bank_line_unreconciliations bank_statement_lines bank_statements bi_cost_allocation_rules billing_access_grants
  billing_parties billing_party_links book_accounts book_exports book_mappings book_periods book_profiles capability_states
  charge_codes counter_cash_entries counter_day_closes counter_discount_approvals counter_fiscal_exports counter_grand_totals
  counter_journal_entries counter_journal_tries counter_offline_sales counter_payment_reversals counter_receipt_copies
  counter_receipt_lines counter_receipts counter_refunds counter_tenders counter_till_sessions counter_tills
  credit_note_refunds customer_addresses customer_contacts customer_groups customer_item_codes customer_order_invoicings
  customer_order_payments customer_order_revisions customer_order_ship_dates customer_orders customer_quote_conversions
  customer_quote_decisions customer_quote_deposits customer_quote_revisions customer_quotes customer_vat_numbers
  einvoice_deliveries einvoice_inbox expense_occurrences expense_repartitions expense_schedules goods_deliveries
  goods_delivery_line_codes goods_delivery_lines goods_delivery_movements goods_home_vat_records goods_proof_records
  guest_passes invoice_issue_notices invoice_line_tracks invoice_match_payments invoice_matches invoice_originals
  invoice_reminders invoices lease_places lease_settlements lease_terms ledger_charge_moves ledger_credit_moves ledger_entries
  member_credit_uses member_credits national_channel_acceptances offices outgoing_payments payment_adjustment_answers
  payment_adjustments payment_intents premises_leases price_rule_fallbacks price_rule_lines provenance_envelopes
  provider_fee_kinds provider_payouts provider_settlement_costs provider_settlement_reviews purchase_commitment_matches
  purchase_documents purchase_lines purchase_obligations purchase_order_lines purchase_order_receipt_lines
  purchase_order_receipts purchase_order_sends purchase_orders purchase_settlement_allocations purchase_sources
  purchase_supplier_credits purchase_supplier_refunds quota_extensions reservation_charges retention_holds room_rental_audience
  room_rental_fees room_rentals service_fulfilment_invoice_links service_fulfilment_transitions service_fulfilments
  session_deposits session_fee_lines session_fee_rules session_fee_statements session_place_purchases
  session_practitioner_billing_customers session_room_hire_charges session_room_hires session_withdrawal_notices
  session_withdrawal_steps small_business_till_told space_rental_fees stock_receipt_allocations supplier_contact_roles
  supplier_contacts supplier_review_candidates suppliers till_bill_payments till_card_matches till_deposit_matches
  usage_records vat_declarations vat_return_entries verifactu_records workspace_assets workspace_vat_statuses'),
('viewNegotiations', 'price_negotiations'),
('viewPay', 'session_practitioner_engagement_members'),
('viewPersonalData', 'rights_requests workspace_field_retention_holds'),
('viewStock', 'counter_goods_short counter_receipts goods_again_credited item_codes item_composition_parts item_compositions
  item_dimension_values item_dimensions item_groups item_units item_variant_values item_variants stock_balances stock_counts
  stock_handling_unit_lines stock_handling_unit_pieces stock_handling_units stock_locations stock_lots
  stock_movement_handling_units stock_movement_units stock_movements stock_reorder_points stock_repack_lines stock_repacks
  stock_returns stock_reversals stock_tagged_units stock_tags stock_transfer_lines stock_transfers supplier_item_mappings'),
('workspaceSettings', 'accounting_export_profiles charge_codes class_public_workspaces command_request counter_tills event_decisions events
  privacy_data_stores retention_policies till_terminals vat_filing_profiles workspace_whatsapp_groups');
create function pg_temp.names(s text) returns setof text language sql as $f$ select n from regexp_split_to_table(btrim(s), '\s+') n where n <> '' $f$;
create temp view seen as select distinct who, kind from told where phase = 'now' and whose = 'other101';
create temp view beyond as select who, kind from seen s where who = any(public.role_permission_catalog()) and not exists (select 1 from seen m where m.who = 'member' and m.kind = s.kind);
create temp view said as select o.who, n as kind from opens o, pg_temp.names(o.kinds) n;

select is((select count(distinct kind)::int from told where phase = 'control' and kind = 'invoices'), 1, 'the sweep finds a door that stands open');
select is((select count(*)::int from unbounded), 0, 'no function runs without an end');
select is((select count(*)::int from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r'
    and exists (select 1 from pg_attribute a where a.attrelid = c.oid and a.attname = 'workspace_id' and not a.attisdropped)
    and not exists (select 1 from seed_ids s where s.tbl = c.relname and s.whose = 'other101') and c.relname not in ('analytics_history', 'realtime_deletions')), 0,
  'every kind of data of a business has a row in the trial (two hold no data of a person: a daily count and a signal)');
-- read by the person themself, by who takes part, or by a further condition; closed to everybody else like the rest
select is((select count(*)::int from (select distinct tbl from seed_ids where whose = 'other101') s
    where not exists (select 1 from seen t where t.who = 'owner' and t.kind = s.tbl)
      and exists (select 1 from pg_policies p where p.schemaname = 'public' and p.tablename = s.tbl and p.permissive = 'PERMISSIVE' and p.cmd in ('SELECT', 'ALL'))
      and exists (select 1 from pg_attribute a where a.attrelid = ('public.' || s.tbl)::regclass and a.attnum > 0 and has_column_privilege('authenticated', a.attrelid, a.attnum, 'select'))
      and s.tbl not in (select pg_temp.names('conversations deployments document_exchange_rates public_workspace_cards readiness_acknowledgements record_origins
        resource_favorites resource_ratings setting_values workspace_favorites workspace_field_value_options workspace_ratings'))), 0,
  'the owner is told every other kind that is open to anybody, so a refusal of somebody else is a refusal');
select is((select count(*)::int from seen where who in ('stranger', 'left', 'billing', 'billing_ended', 'assistant') and kind <> 'sites'), 0,
  'nobody from outside is told anything but the name of the house a guest asks to visit');
select is((select count(*)::int from seen where who = 'waiting' and kind not in ('sites', 'workspaces')), 0, 'who waits to be let in reads the business they asked for, nothing in it');
select is((select count(*)::int from seen s where who in ('paused', 'teacher', 'taught_before') and not exists (select 1 from seen m where m.who = 'member' and m.kind = s.kind)), 0,
  'who pauses, teaches or taught is told of others no more than a member');
select is((select count(*)::int from (select * from beyond except select * from said) x), 0, 'each right alone opens only the kinds named for it, every other pair is refused');
select is((select count(*)::int from (select * from said except select * from beyond) x), 0, 'and every kind named for a right is open to it');
select is((select count(*)::int from told where who = 'one' and phase = 'before' and whose like 'other%' and kind <> 'sites' and not exists (select 1 from seen m where m.who = 'member' and m.kind = told.kind)), 0,
  'one person in two businesses is told of others no more than a member, in each');
select cmp_ok((select count(distinct kind)::int from told where who = 'one' and phase = 'before' and ws = pg_temp.u(101) and whose = 'mine101'), '>=', 82, 'and reads what is their own');
select is((select count(*)::int from told where who = 'one' and phase = 'left' and ws = pg_temp.u(101) and whose = 'other101' and kind <> 'sites'), 0, 'after leaving they are told nothing of others');
-- their own bookings, invoices, credits and marks stay theirs
select is((select count(distinct kind)::int from told where who = 'one' and phase = 'left' and ws = pg_temp.u(101) and whose = 'mine101' and kind not in (select pg_temp.names('account_field_audience_spaces credit_note_refunds data_access_log events expense_occurrences expense_schedules
    guest_participations invoice_dunning_holds invoice_line_tracks invoice_match_payments invoice_matches invoice_maturities
    invoice_originals invoices ledger_entries managed_identities member_badges member_credit_uses member_credits
    member_period_terms member_term_changes members payment_intents price_negotiations quota_extensions reminder_intents
    reservation_charges resource_favorites resource_ratings session_bookings session_enrolments session_entitlements
    session_notice_choices session_notice_deliveries session_notices session_place_purchases session_subscriptions
    session_withdrawal_notices session_withdrawal_steps tax_exemption_certificates usage_records workspace_favorites
    workspace_ratings'))), 0,
  'and of their own what stays theirs');
select is((select count(*)::int from (select distinct phase, whose, kind from told where who = 'one' and ws = pg_temp.u(103) and phase <> 'before') a
    full join (select p.phase, t.whose, t.kind from (values ('left'), ('ended')) p(phase), (select distinct whose, kind from told where who = 'one' and ws = pg_temp.u(103) and phase = 'before') t) b
    using (phase, whose, kind) where a.kind is null or b.kind is null), 0, 'the other business stays as it was');
select is((select string_agg(distinct kind, ' ' order by kind) from told where who = 'one' and phase = 'before' and ws = pg_temp.u(104) and kind <> 'sites'), 'invoice_line_tracks invoice_originals invoices',
  'a billing right opens the invoices of its customer');
select is((select count(*)::int from told where who = 'one' and phase = 'ended' and ws = pg_temp.u(104) and whose like '%104' and kind <> 'sites'), 0, 'and nothing once it has ended');
select * from finish();
rollback;
