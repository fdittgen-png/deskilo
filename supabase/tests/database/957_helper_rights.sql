-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- A function that is not `security definer` works with the rights of the person
-- who calls it, and so does every function it calls in turn. When one of those
-- helpers is closed to signed-in people, the function stops there with
-- "permission denied" for everybody, although it may be called itself. A test
-- that runs as the owner of the database never sees it, and 949_rights_sweep.sql
-- sees it only when the values it sends happen to lead there.
--
-- So this file reads instead of calling: for every function of `public` that a
-- signed-in person may call and that works with their rights, each function of
-- `public` its body names must be open to them too, and the same again for what
-- those name. A failure prints the way to the closed one:
--
--   price_rule_quote → price_units_in → room_use_units
--
-- The repair is one of two. A helper that computes from its arguments alone may
-- be opened. One that reads rows stays closed, and the caller goes through a
-- `security definer` function with a check of its own.
--
-- What it cannot see: a name built inside a string and run with `execute`. Names
-- are compared, not arguments, so functions of one name are open or closed together.
begin;
select plan(7);

-- The body of a function without its comments and its quoted texts, so that a
-- function named in one of them does not count as called. The five forms: a line
-- comment, a block comment, a text with backslash escapes, a plain text, and a
-- text between dollar signs.
create function pg_temp.code_of(p_body text) returns text language sql immutable as $$
  select regexp_replace(p_body,
    '--[^\n]*'
    || '|/\*(?:[^*]|\*+[^*/])*\*+/'
    || '|\mE''(?:[^''\\]|\\.|'''')*'''
    || '|''(?:[^'']|'''')*'''
    || '|\$(?:[a-z_][a-z0-9_]*)?\$(?:[^$]|\$[^a-z_$]|\$[a-z_][a-z0-9_]*[^a-z0-9_$])*\$(?:[a-z_][a-z0-9_]*)?\$',
    ' ', 'gi')
$$;

-- The names a body calls: a word before an opening bracket, alone or with
-- `public.` before it. A name in another schema is none of ours.
create function pg_temp.called_in(p_body text) returns setof text language sql immutable as $$
  select distinct lower(m[1])
    from regexp_matches(pg_temp.code_of(p_body), '(?<![\w.$"])(?:public\.)?([a-z_]\w*)\s*\(', 'gi') m
$$;

-- Chains that are broken today, each with what it costs until it is repaired.
-- Take a line out when its chain is repaired; never add one: repair the chain
-- instead, and lower the ceiling below with every line that goes.
create temp table known_broken (chain text primary key, reason text not null check (length(reason) > 20)) on commit drop;
insert into known_broken values
  ('price_rule_quote → price_units_in → room_use_units', 'a rental by the hour, half day, day or week finds no price; the repair is a package of its own'),
  ('price_unit_span_end → price_units_in → room_use_units', 'the same closed helper, on the way to the end of a rented span'),
  ('price_units_in → room_use_units', 'the same closed helper, called directly'),
  ('currency_minor_digits → refuse', 'a currency the reference does not hold is refused for a missing right, not by its own code; known ones are answered');

-- The control, made here and gone with the rollback: a function people may call,
-- and the closed one it needs.
create function public.zz_helper_inner(p_n integer) returns integer language sql immutable as 'select p_n + 1';
create function public.zz_helper_outer(p_n integer) returns integer language sql stable as 'select public.zz_helper_inner(p_n)';
revoke execute on function public.zz_helper_inner(integer), public.zz_helper_outer(integer) from public, anon, authenticated;
grant execute on function public.zz_helper_outer(integer) to authenticated;

-- Who calls whom: from every function that a signed-in person may call and that
-- works with their rights, to each function of `public` it names. A function on
-- the right that is closed, or that works with its owner's rights, has no line of
-- its own on the left, so a chain ends there.
create temp table helper_call on commit drop as
select f.caller, f.caller_name, h.oid as callee, h.proname::text as callee_name
  from (select p.oid as caller, p.proname::text as caller_name, n.name
          from pg_proc p
         -- a body written as standard SQL is not kept as text, but can be written out again
         cross join lateral pg_temp.called_in(p.prosrc || ' ' || coalesce(pg_get_function_sqlbody(p.oid), '')) n(name)
         where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and not p.prosecdef
           and has_function_privilege('authenticated', p.oid, 'execute')
           and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')) f
  join pg_proc h on h.pronamespace = 'public'::regnamespace and h.proname = f.name and h.oid <> f.caller;

-- Every chain that ends at a closed function: the shortest for each pair of ends.
create temp table broken_chain on commit drop as
with recursive walk (at, names, seen) as (
  select c.callee, array[c.caller_name, c.callee_name], array[c.caller, c.callee] from helper_call c
  union all
  select c.callee, w.names || c.callee_name, w.seen || c.callee
    from walk w join helper_call c on c.caller = w.at
   where c.callee <> all (w.seen)
)
select distinct on (names[1], names[cardinality(names)]) array_to_string(names, ' → ') as chain
  from walk where not has_function_privilege('authenticated', at, 'execute')
 order by names[1], names[cardinality(names)], cardinality(names), names;

-- The controls first: without them, no broken chain would also be the answer of a
-- reader that finds no names, or that takes every word for one.
select is((select array_agg(n order by n) from pg_temp.called_in($body$
    -- in_a_line_comment(1) and it's unpaired
    /* in_a_block_comment(2) * isn't paired
       either */
    select first_call(public.second_call ('in_a_text(3) ''in_a_quote(4)'' -- no comment'), E'it\'s in_an_escape(5)'),
           elsewhere.not_ours(6), $tag$ {"$ref": "it's in_a_dollar_text(7)"} $tag$, $1, Third_Call(8) from no_call;
  $body$) n), array['first_call', 'second_call', 'third_call'],
  'a call is read as one, and a name in a comment, a text or another schema is not');
select is((select string_agg(b.chain, ', ') from broken_chain b where b.chain like 'zz\_helper\_%'),
  'zz_helper_outer → zz_helper_inner', 'a function that needs a closed helper is found, with the way to it');
delete from broken_chain where chain like 'zz\_helper\_%';

select cmp_ok((select count(*)::int from pg_proc p
                where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and not p.prosecdef
                  and has_function_privilege('authenticated', p.oid, 'execute')),
  '>=', 100, 'at least 100 functions work with the rights of the signed-in person who calls them');
select cmp_ok((select count(*)::int from helper_call), '>=', 40, 'and the calls read from their bodies are at least 40');

select is((select string_agg(b.chain, '; ' order by b.chain) from broken_chain b
            where not exists (select 1 from known_broken k where k.chain = b.chain)),
  null, 'every function a signed-in person may call reaches only helpers they may call too');
select cmp_ok((select count(*)::int from known_broken), '<=', 4, 'the list of broken chains only shrinks');
-- A list that names what is gone would excuse a later function of the same name.
select is((select string_agg(distinct x.name, ', ' order by x.name)
             from known_broken k, unnest(string_to_array(k.chain, ' → ')) x(name)
            where not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = x.name)),
  null, 'every function in the list of broken chains exists');

-- For the next reader of the log.
select diag('helper rights: ' || (select count(*) from helper_call) || ' calls read; listed and repaired since, take the line out: '
  || coalesce((select string_agg(k.chain, '; ' order by k.chain) from known_broken k
                where not exists (select 1 from broken_chain b where b.chain = k.chain)), 'none'));

select * from finish();
rollback;
