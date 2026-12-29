-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The names a released app reads an answer by are still names its function can give.
--
-- A HINT OF COVERAGE, NOT A PROOF: a name counts as given when it stands anywhere in the text of the function or of a
-- public function it calls: as a quoted text, as an alias or a column of a list, or as a column of a table or type the
-- function turns into an object. A name that moved into a nested object, or that only one branch still gives, is NOT
-- found here, and the kinds of value are not looked at: for the functions a business cannot do without, that is what
-- supabase/tests/database/*_answers_*.sql holds on real answers. Definitions of one function name are taken together.
--
-- scripts/consumer_contract_check.sh fills three tables of this session before it runs this file:
--   cc_release (name, contract)   each release with the contract extracted from its tag. Its "not_given" are the paths
--                                 for which the server of that release had no name itself: a reader shared by several
--                                 answers asks each of them for everything. Nobody lost those, so they are not judged.
--   cc_meant (line)               the names that are meant to be gone: release, function, path, reason
--   cc_planted (name, of, was, becomes, tail)   functions that exist only as a text: a copy of the function "of" in
--                                 which "was" is replaced and "tail" is added, to prove that the check can fail
-- All of it lives in tables of the session; the schema is not touched. A row of the answer is
--   release, function, path, reader   a name that is found nowhere
--   release, function, path, ''       a line of cc_meant that is not needed any more
--   release, '', words, ''            how much of the release this run says something about

-- The functions, each text once.
create temp table cc_fn as
select row_number() over () as id, f.*
  from (
    select p.proname::text as name, p.oid, coalesce(pg_get_function_sqlbody(p.oid), p.prosrc) as src
      from pg_proc p
     where p.pronamespace = 'public'::regnamespace and p.prokind in ('f', 'w')
    union all
    select x.name, p.oid, replace(p.prosrc, x.was, x.becomes) || x.tail
      from cc_planted x join pg_proc p on p.proname = x.of and p.pronamespace = 'public'::regnamespace
  ) f;

-- The texts taken apart, comments left out: quoted texts (q), words (w) and single signs (s), in their order.
create temp table cc_part as
select f.id, m.i, m.t[1] as q, lower(m.t[2]) as w, m.t[3] as s
  from cc_fn f,
       regexp_matches(f.src,
         $re$'((?:[^']|'')*)'|--[^\n]*|/\*(?:[^*]|\*+[^*/])*\*+/|([A-Za-z_][A-Za-z0-9_]*)|(\S)$re$, 'g')
         with ordinality m(t, i)
 where m.t[1] is not null or m.t[2] is not null or m.t[3] is not null;

-- Each word with the parts around it.
create temp table cc_word as
select * from (
  select id, i, q, w, s,
         lag(w) over o as w_1, lag(s) over o as s_1, lag(w, 3) over o as w_3,
         lead(w) over o as w1, lead(s) over o as s1, lead(w, 2) over o as w2, lead(s, 2) over o as s2,
         lead(s, 3) over o as s3
    from cc_part window o as (partition by id order by i)
) x where w is not null or s = '*';
create index on cc_word (w);
create index on cc_word (id, i);
analyze cc_word;

-- What a function can call, and from there on.
create temp table cc_reach as
with recursive calls as (
  select distinct f.name, x.w as callee
    from cc_word x join cc_fn f using (id)
   where x.s1 = '(' and x.w <> f.name and x.w in (select name from cc_fn)
), roots as (
  select distinct a.key as root from cc_release r, jsonb_each(coalesce(r.contract -> 'answers', '{}')) a
), reach as (
  select root, root collate "C" as name from roots
  union
  select reach.root, calls.callee collate "C" from reach join calls on calls.name = reach.name
)
select root, name from reach;
create index on cc_reach (root);
analyze cc_reach;

-- Only these functions matter from here on.
create temp table cc_used as
select f.* from cc_fn f where f.name in (select name from cc_reach);
create index on cc_used (id);
analyze cc_used;

-- The tables, views and types with their columns.
create temp table cc_column as
select k.relname::text as rel, a.attname::text as col
  from pg_class k join pg_attribute a on a.attrelid = k.oid and a.attnum > 0 and not a.attisdropped
 where k.relnamespace = 'public'::regnamespace and k.relkind in ('r', 'v', 'm', 'p', 'f', 'c');
create index on cc_column (rel);
analyze cc_column;

-- The functions that make an object of a row, or answer with rows.
create temp table cc_row as
select x.id, case when x.w2 = 'distinct' then null else x.w2 end as arg
  from cc_word x join cc_used using (id)
 where x.w in ('to_jsonb', 'to_json', 'row_to_json', 'jsonb_agg', 'json_agg') and x.s1 = '(' and x.w2 is not null
union
select u.id, null from cc_used u join pg_proc p using (oid)
 where p.proretset or p.prorettype in (select reltype from pg_class where relnamespace = 'public'::regnamespace)
    or p.prorettype = 'record'::regtype;

-- The names by which a function calls a table: `public.invoices i`, `v_row public.invoices`.
create temp table cc_alias as
with rel as (
  select x.* from cc_word x join cc_used using (id) where x.w in (select rel from cc_column)
)
select id, w as rel, w as alias from rel
union select id, w, case when w1 = 'as' then w2 else w1 end from rel where w1 is not null
union select id, w, case when w_1 is null and s_1 = '.' then null else w_1 end from rel
union select r.id, r.w, y.w from rel r join cc_word y on y.id = r.id and y.i = r.i - 3 where r.s_1 = '.';

create index on cc_alias (id, alias);
analyze cc_row;
analyze cc_alias;

-- Every name a function can give, once.
create temp table cc_name as
select distinct u.name as fn, n.name
  from cc_used u join (
    -- a quoted text
    select id, replace(q, '''''', '''') as name from cc_part where q is not null
    -- a name within a JSON text or a path: '{"a": 1}', '{a,b}'
    union all select id, m[1] from cc_part, regexp_matches(q, '"([A-Za-z_][A-Za-z0-9_]*)"', 'g') m where q like '%"%'
    union all select id, trim(v) from cc_part, unnest(string_to_array(trim(q, '{}'), ',')) v where q ~ '^\{[^"]*\}$'
    -- an alias
    union all select id, w from cc_word where w_1 = 'as' or s_1 = '"'
    -- a column of a list, where rows are what is given
    union all select id, w from cc_word
               where (s1 in (',', ')', ';') or w1 in ('from', 'into') or (w1 is null and s1 is null))
                 and id in (select id from cc_row)
    -- the columns of a table or type that is turned into an object
    union all select r.id, c.col from cc_row r join cc_alias a on a.id = r.id and a.alias = r.arg
                join cc_column c on c.rel = a.rel
    -- `x.*` and `*` of a select
    union all select x.id, c.col from cc_word x join cc_word y on y.id = x.id and y.i = x.i - 2
                join cc_alias a on a.id = x.id and a.alias = y.w join cc_column c on c.rel = a.rel
               where x.s = '*' and x.s_1 = '.' and x.id in (select id from cc_row)
    union all select x.id, c.col from cc_word x
                join cc_alias a on a.id = x.id and a.alias = a.rel join cc_column c on c.rel = a.rel
               where x.s = '*' and x.w_1 = 'select' and x.id in (select id from cc_row)
    -- what the function declares to give
    union all select u.id, v.n from cc_used u join pg_proc p using (oid),
                     unnest(p.proargnames, p.proargmodes) v(n, m) where v.m in ('o', 'b', 't')
    union all select u.id, a.attname::text from cc_used u join pg_proc p using (oid)
                join pg_class k on k.reltype = p.prorettype join pg_attribute a on a.attrelid = k.oid and a.attnum > 0
  ) n using (id)
 where length(n.name) <= 100;
create index on cc_name (name, fn);
analyze cc_name;

-- Each path of each release by its last name; one that ends in the unknown (`.*`) has none.
create temp table cc_read as
select r.name as release, a.key as fn, rd.key as reader, p.path,
       substring(replace(p.path, '[]', '') from '[^.]+$') as last
  from cc_release r, jsonb_each(r.contract -> 'answers') a, jsonb_each(a.value) rd,
       jsonb_array_elements_text(rd.value) p(path)
 where a.key in (select name from cc_fn);
delete from cc_read x using (
  select r.name, g.key, p.path from cc_release r, jsonb_each(r.contract -> 'not_given') g,
         jsonb_array_elements_text(g.value) p(path)) own
 where x.release = own.name and x.fn = own.key and x.path = own.path;

-- The releases ask for much the same, so each name of a function is looked up once.
create temp table cc_lost as
select fn, last from cc_read where last <> '*'
except
select t.root, n.name from cc_reach t join cc_name n on n.fn = t.name
 where n.name in (select last from cc_read);

create temp table cc_missing as
select x.* from cc_read x join cc_lost using (fn, last);

select x.release, x.fn, x.path, x.reader from cc_missing x
 where not exists (
   select 1 from cc_meant m
    where m.line ->> 'release' = x.release and m.line ->> 'function' = x.fn and m.line ->> 'path' = x.path)
union all
select m.line ->> 'release', m.line ->> 'function', m.line ->> 'path', '' from cc_meant m
 where not exists (
   select 1 from cc_missing x
    where m.line ->> 'release' = x.release and m.line ->> 'function' = x.fn and m.line ->> 'path' = x.path)
union all
select r.name, '', case when r.contract ? 'answers' then format(
         '%s names of the answers of %s functions judged; not judged: %s names its own server does not give, %s that are data, %s functions whose answer is not followed; the kinds of value of %s functions are known, not known for %s',
         (select count(*) from cc_read x where x.release = r.name and x.last <> '*'),
         (select count(distinct x.fn) from cc_read x where x.release = r.name and x.last <> '*'),
         (select count(*) from jsonb_each(r.contract -> 'not_given') g, jsonb_array_elements(g.value)),
         (select count(*) from cc_read x where x.release = r.name and x.last = '*'),
         jsonb_array_length(coalesce(r.contract -> 'answers_not_followed', '[]')),
         (select count(*) from jsonb_object_keys(coalesce(r.contract -> 'answer_kinds', '{}'))),
         (select count(*) || coalesce(': ' || string_agg(f, ', '), '')
            from jsonb_array_elements_text(coalesce(r.contract -> 'answer_kinds_not_known', '[]')) f))
       else 'answers not known' end, ''
  from cc_release r
order by 1, 2, 3;
