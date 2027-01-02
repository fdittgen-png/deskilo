-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Three businesses that work together live through whole months on the real functions of the server, each step signed in as the
-- person who does it. The figures they must reach are worked out by hand and stand here before anything is run.
--
-- THE CLOCK. Many functions know only today: an invoice carries the day it is made, a movement of goods the moment it is booked.
-- So that a month can pass within one transaction, the test brings a clock of its own and leaves the code of the app as it is:
--   * the schema clock holds one moment; clock.now() and its three sisters answer it, and only the test moves it, always forward.
--   * a function that asks the time finds these first, because clock comes first in its search_path; its body is not touched.
--   * a column that is filled with the time by itself takes it from the clock.
--   * current_date is a word of the language and no search_path reaches it, and the time given as the default of an argument is
--     bound when the function is made. Those functions are restated from their own definition with this one word replaced, and the
--     test compares the definition before and after. No body of a function stands in this file.
-- The months are fixed (June, July and August 2027, each closed in the first days of the month after): the figures are worked out by
-- hand, and tax rules have dates. They lie ahead because in France the rule that VAT on goods falls due with their delivery counts for
-- invoices from 26 December 2026 on. A tax rule that a later migration dates before or into these months shows here.
-- What keeps the REAL day: policies, views, checks, the conditions of indexes and of triggers are bound to the time itself. The test
-- lists them; today that is one check, that nobody is born after today. For the months it means that nobody here has a birthday
-- entered. The tables of the platform (sign-in, files, secrets) keep the real time as well; no figure is read from them.
-- Nothing the app answers is marked "todo" today. In July and August B enters the cost of its goods with the VAT itself.
-- Money of a customer that is entered after the day it came counts on the day it came (July, B).
-- A step the server is there to refuse is tried and undone; its answer is asserted. So is the other way three refused bags can go in July:
-- sent again on their own order, without a credit note. The story goes on with the credit note, and its figures are worked out for that.
-- After each month eight comparisons (line_1 to line_8, before July) read the same figure from different places of the app. A difference
-- that is known stands in a short list with its reason. At the end one fault is put into the tables for each, and must be named.
-- Last, six sales are followed from each of their ends, and nobody reads the customers or the cost of another business on the way.
-- Not shown here: the VAT B owes itself on the invoice of C, and any return of B or C.
-- Everything here is undone at the end; three_businesses_undone.sql proves it.
-- utc-date-file: the word current_date is only looked for and replaced here; every day of the test is fixed or comes from the clock
--
-- THE CAST
-- Halle aux Bureaux (A), Pézenas: a coworking space, registered for VAT, monthly returns. Members Ana (a full membership) and Ben (a half one).
-- Atelier Souffle (B), Pézenas: a studio under the French scheme for small businesses (CGI art. 293 B): it charges no VAT and deducts none.
--   Customers Dora, Emil and Fay. Teachers: Jonas, who is C and sends invoices, and Gil, who sends none and has no VAT number.
-- Jonas Kern Bewegung (C), Freiburg: a freelancer in Germany, registered for VAT. Rents the room of A and teaches for B.
-- A and B are linked as supplier and customer, A and C as well, and C and B.
--
-- THE FIGURES OF JUNE 2027, worked out by hand and written down before the first run. EUR.
-- Prices with VAT are divided (net = gross / 1.2 or 1.055, rounded to the cent, VAT = the rest), prices without VAT are multiplied.
--
-- A sells                                                         net     VAT   gross   rate
--   A1 membership of Ana, 240.00 with VAT                       200.00   40.00  240.00   20 %
--   A2 membership of Ben, 130.00 with VAT (108.333)             108.33   21.67  130.00   20 %
--   A3 coffee to Ana, 2 bags at 7.90 with VAT (14.976)           14.98    0.82   15.80  5.5 %
--   A4 the room to C, 3 h and 2 h at 33.00 with VAT             137.50   27.50  165.00   20 %   (82.50 + 16.50, 55.00 + 11.00)
--   A5 coffee to B, 12 bags at 6.35 without VAT (VAT 4.191)      76.20    4.19   80.39  5.5 %
--   in all                                                      537.01   94.18  631.19
--   Why these rates. Memberships and room: the normal rate. A4: letting a room by the hour is a service connected with a building,
--     and its place is where the building stands (Directive 2006/112 art. 47, Regulation 282/2011 art. 31a; CGI art. 259 A 2). So the
--     German business pays French VAT and there is NO reverse charge. The app holds the same rule: a supply is of the kind "property"
--     unless it is said to be general, and property is taxed at home whoever the buyer is. A3 and A5: coffee beans to take home are
--     food, 5.5 % (CGI art. 278-0 bis). A5 stays within France, so it is an ordinary sale, although B charges no VAT itself.
-- A buys: 40 bags of coffee at 4.25 without VAT                 170.00    9.35  179.35  5.5 %   (deductible in full)
-- A's return for June: 20 %: 445.83 net, 89.17 VAT. 5.5 %: 91.18 net, 5.01 VAT. Output 94.18, input 9.35, to pay 84.83.
--   French VAT on services falls due when they are paid, on goods when they are delivered (CGI art. 269). Every service of this month
--   is paid within it, so both ways of counting give the same figures.
-- A's money: in 240.00 (Ana, transfer) + 130.00 (Ben, online) + 165.00 (C) + 50.00 (B, a part) = 585.00; out 179.35 (coffee) and the
--   fee of the provider 2.15 (1.5 % + 0.20), so the provider pays out 127.85. The fee is a payment service without VAT (CGI art. 261 C).
-- A is owed: Ana 15.80 (A3), B 30.39 (80.39 - 50.00), Ben and C nothing: 46.19 = 631.19 - 585.00. A owes nothing.
-- A's stock of coffee, each lot at its own cost: opening 10 at 4.10 = 41.00, bought 40 at 4.25 = 170.00. Ana's 2 leave the opening lot,
--   B's 12 the new one. Left 8 at 4.10 = 32.80 and 28 at 4.25 = 119.00: 36 bags, 151.80. (An average would give 151.92, first in first
--   out 153.00: a mix-up shows.)
--
-- B sells, all without VAT (art. 293 B, category E)
--   B1 Dora, a pass of 4 places     62.00     B2 Emil, a pass of 10 places   140.00     B3 Fay, one place   18.00     in all 220.00
-- B buys
--   A5 coffee from A   80.39 with VAT, none of it deductible: the VAT is part of the cost
--   C1 one class taught by C   85.00 without VAT. General service between two businesses, the place is where the customer is (Directive
--      art. 44, CGI art. 259 1°): reverse charge. That holds for B although it charges no VAT itself: it owes 17.00 of French VAT on it
--      and may not deduct it (CGI art. 283-2, 293 B). C1 says so and carries 0.00 of VAT; the 17.00 are B's and stand on no invoice.
--   G1 one class taught by Gil   41.50, no VAT, a bill made from the fee statement
-- B's return: no turnover. The 17.00 are for a return that a business without VAT does not make in the app: named here, not asserted.
-- B's money: in 62.00 (Dora) + 100.00 (Emil, a part) + 18.00 (Fay) = 180.00; out 50.00 (A) + 85.00 (C) = 135.00, and on 1 July 41.50 (Gil):
--   the statement of a month is confirmed when the month is over, so his bill and its payment belong to July (the first version of this
--   table had them in June).
-- B is owed: Emil 40.00. B owes: A 30.39, the same as A is owed by B. The teachers nothing.
-- B's stock of coffee: 12 bags, 80.39: VAT that cannot be deducted belongs to the cost of goods (PCG art. 213-31).
-- Fee statements of B for June: C one class 85.00, answered by the invoice C1; Gil one class 41.50, his bill G1.
-- Classes: 15 June with C: Dora, Emil and Fay came. 17 June with Gil: Dora came, Emil did not and his place is used up.
--   Left on the passes: Dora 2 of 4, Emil 8 of 10.
--
-- C sells: C1, 85.00 net, 0.00 VAT, reverse charge (§ 13b, § 3a Abs. 2 UStG). C's return: no German VAT, 85.00 of services to another
--   country of the Union, input tax 0.00.
-- C buys: A4, 165.00. The 27.50 are FRENCH VAT: not deductible in a German return, only by the refund of Directive 2008/9. All of it is cost.
-- C's money: in 85.00, out 165.00. C is owed nothing and owes nothing.
--
-- THE DAYS: 1 prices, items, opening stock. 2 memberships invoiced (A1, A2). 3 passes and the place sold and invoiced (B1, B2, B3), Dora and
-- Fay pay, Emil pays a part. 4 Ana pays by transfer. 5 Ben pays online. 7 the coffee ordered on the 3rd arrives at A, 8 its bill, approved,
-- 9 paid. 10 coffee to Ana (A3). 11 B orders coffee from A, the provider pays out. 14 A delivers and invoices (A5), 15 B receives it and
-- takes the invoice over, 16 pays a part. 15 and 22 C has the room, 24 A4, 25 paid. 15 and 17 the classes. 30 fee statements proposed, C1
-- issued and paid. 1 July, when the month is over: the statements confirmed, which makes G1, dated and paid that day. 3 to 5 July: checks,
-- A's return, the three months closed.
--
-- THE FIGURES OF JULY 2027, worked out by hand and written down before the first run of July and August. The rules of June hold.
--
-- A sells                                                         net     VAT   gross   rate
--   A6 membership of Ana for July, at the old price             200.00   40.00  240.00   20 %   (paid on 4 August)
--   A7 deposit of C, 30 % of a rent of 5 days at 149.50         224.25   44.85  269.10   20 %   (747.50 + 149.50 = 897.00 in all)
--   A8 credit note: Ana brings one of the bags of A3 back        -7.49   -0.41   -7.90  5.5 %   (7.488)
--   A9 coffee to B, 8 bags at 6.35 without VAT (VAT 2.794)       50.80    2.79   53.59  5.5 %
--   A10 credit note: 3 of the 8 bags, which B refuses           -19.05   -1.05  -20.10  5.5 %   (1.048)
--   A11 membership of Ben for July                              108.33   21.67  130.00   20 %
--   A12 3 good bags to B instead of them                         19.05    1.05   20.10  5.5 %
--   A13 what Ana pays ahead for 5 bags she orders                18.96    1.04   20.00  5.5 %   (18.957)
--   A14 75 pages printed for Ana at 0.30 with VAT: wrong         18.75    3.75   22.50   20 %   (it was 57; put right in August)
--      in all                                                   613.60  113.69  727.29
--   The first version of this table had one invoice for the 8 bags and the 3 sent again on the same order. The app does not let goods that
--     came back leave on their order again, so there are a credit note and a second order: A10 and A12, which come to nothing together.
--   Ben leaves on 15 July. The month somebody leaves in is invoiced whole, at the plan of its first day, and no later month is (guide,
--     "The last month is still invoiced"; contract people.md): so 130.00 and not a half, and an invoice for August is refused.
-- A's turnover of July: 20 %: 551.33 net, 110.27 VAT. 5.5 %: 62.27 net, 3.42 VAT.
-- A's return for July: 20 %: 332.58 net, 66.52 VAT. 5.5 %: 62.27 net, 3.42 VAT. Output 69.94, input 6.24, to pay 63.70.
--   Why the two differ. Services fall due when they are paid (CGI art. 269-2 c): A7 on 12 July and A11 on 20 July are in; A6 is paid in
--   August and belongs there; A14 is never paid. A deposit falls due when it is received, for services and since 2023 for goods too
--   (CGI art. 269-2 a bis): A7 and A13. Goods fall due when they are delivered, paid or not: A9, A12. A credit note for goods counts
--   when it is issued: A8 and A10 take from July, and June stays as it was filed.
-- A buys: 24 bags at 4.35 = 104.40 and their freight 9.10, both 5.5 % (freight follows the goods it brings, CGI art. 267 I 2°):
--   113.50 + 5.74 (5.742) + 0.50 (0.5005) = 119.74. Delivered and billed on 22 July, paid on 12 August; the order did not name the freight,
--   so the app holds the bill until A releases it with a reason. The VAT is deductible when it
--   falls due at the supplier, that is with the delivery of the goods, freight included: 6.24 in July, nothing in August.
-- A's money: in 269.10 (C) + 7.90 (Ana, the bag she kept) + 130.00 (Ben) + 20.00 (Ana, ahead) + 83.98 (B: 30.39 of June, 33.49 of A9,
--   20.10 of A12) = 510.98.
--   Out nothing.
-- A is owed: Ana 262.50 (A6, A14) = 46.19 + 727.29 - 510.98. A owes the roaster 119.74.
-- A's stock: the opening lot 8 + 1 back = 9 at 4.10 = 36.90; the lot of June 28 - 8 + 3 back - 3 again = 20 at 4.25 = 85.00; the new lot 24,
--   113.50 with its freight (PCG art. 213-31), 4.73 each = 113.50. In all 235.40.
--
-- B sells: B4 Fay, a pass of 4 places, 62.00.
-- B's money: in 40.00 (Emil, his rest of June, on 14 July) and 62.00 (Fay, on 30 July, found only after the close) = 102.00; out 41.50 (G1,
--   on 1 July) + 83.98 (A, one transfer) + 170.00 (C) = 295.48.
-- B is owed on 31 July: Fay 62.00. That stays so after the correction: the payment has the day 30 July and is money of July, but the
--   statement of a past day reads each payment as it was matched on that day (the first version of this table had "nothing").
--   B owes nothing: Gil's bill for July is made in August.
-- B's new coffee, at what it pays with the VAT: 5 bags for 53.59 - 20.10 = 33.49, and 3 bags for 20.10, 6.70 each.
-- Fee statements of B for July: C two classes 170.00, answered by its invoice C2; Gil one class 41.50, his bill G2 is made on 2 August.
-- Classes: 6 July with C: Dora. 13 July with Gil: Dora and Emil. 20 July with C: Emil.
--   Left on the passes: Dora 0 of 4, Emil 6 of 10, Fay 4 of 4.
-- C sells: C2, 170.00, no VAT, reverse charge. C buys: A7, 269.10, all of it cost. C's money: in 170.00, out 269.10. Nothing is open.
--
-- THE FIGURES OF AUGUST 2027
--
-- A sells                                                         net     VAT   gross   rate
--   A15 membership of Ana for August, at the new price          210.42   42.08  252.50   20 %   (210.417)
--   A16 credit note for the whole of A14                        -18.75   -3.75  -22.50   20 %
--   A17 57 pages at 0.30 with VAT, instead of A14                14.25    2.85   17.10   20 %
--   A18 the rent of C, 897.00 less the deposit A7               523.25  104.65  627.90   20 %
--   A19 the 5 bags of Ana, 39.50 less A13                        18.48    1.02   19.50  5.5 %   (37.44 + 2.06 in all)
--      in all                                                   747.65  146.85  894.50
-- A's turnover of August: 20 %: 729.17 net, 145.83 VAT. 5.5 %: 18.48 net, 1.02 VAT.
-- A's return for August: 20 %: 947.92 net, 189.58 VAT. 5.5 %: 18.48 net, 1.02 VAT. Output 190.60, input nothing, to pay 190.60.
--   Services paid in August: A6 (4 August), A15, A17 and A18. A14 and A16 were never paid, so neither is in a return, though both stand in the
--   turnover. A19 is due with the delivery of the bags, though Ana still owes it.
--   Over the three months the two ways come to the same: 20 % 1726.33, 5.5 % 171.93 net.
-- A's money: in 240.00 (A6) + 252.50 (A15) + 17.10 (A17) + 627.90 (A18) = 1137.50; out 119.74 (roaster).
-- A is owed: Ana 19.50 (A19) = 262.50 + 894.50 - 1137.50. A owes nothing.
-- A's stock: 9 - 5 = 4 at 4.10 = 16.40, 20 at 4.25 = 85.00, 24 at 4.73 = 113.50. In all 214.90.
--
-- B sells: B5 Dora, one place, 18.00. B's money: in 18.00; out 41.50 (G2) + 85.00 (C3) = 126.50. Nothing is open. Its stock does not move.
-- Fee statements of B for August: C one class 85.00, answered by C3; Gil two classes 83.00 and his fares 7.35 = 90.35, his bill of 1 September.
-- Classes: 10 August with Gil: Emil and Fay. 17 August with C: Emil and Fay. 24 August with Gil: Dora and Fay.
--   Left on the passes: Dora 0, Emil 4 of 10, Fay 1 of 4.
-- C sells: C3, 85.00. C buys: A18, 627.90. C's money: in 85.00, out 627.90. Nothing is open.
--
-- THE DAYS OF JULY AND AUGUST: 5 July, after the close of June: A6. 7 C orders the rent, A7 asks the deposit, 12 paid. 8 A8. 13 B orders 8 bags,
-- 14 A sends and invoices them, A9; 15 B takes 5 and refuses 3, 16 they are back at A, A10; 19 B orders 3 again, A sends and invoices them, A12;
-- 20 at B. 14 Emil pays. 15 Ben leaves, 16 A11, 20 paid. 19 Ana pays the bag she kept. 21 she orders and pays ahead, A13. 22 the coffee with its
-- freight and its bill. 22 B4. 28 B pays what is left of A5 and A9, and A12, in one transfer. 29 A14. 30 C2, paid. 1 August the price changes,
-- 2 A15 and G2, 4 A6 paid. 3 to 5 checks, return, July closed. 6 A16 and A17: the
-- correction of July that is dated in August. 6 B opens July again for the 62.00 of Fay and closes it. 10 the bags to Ana, A19. 12 A17 and the
-- roaster paid. 14 A18, 16 paid. 20 A15 paid. 23 B5. 31 C3, paid. 1 September G3. 3 to 5 September checks, return, August closed.
begin;
select plan(157);

-- ---------------------------------------------------------------------------------------------------------------- the clock
create schema clock;
create table clock.at (t timestamptz not null);
insert into clock.at values ('2027-06-01 08:00+02');
-- the moment it is in the test
create function clock.now() returns timestamptz language sql stable security definer set search_path = pg_catalog as $f$ select t from clock.at $f$;
create function clock.clock_timestamp() returns timestamptz language sql stable security definer set search_path = pg_catalog as $f$ select t from clock.at $f$;
create function clock.statement_timestamp() returns timestamptz language sql stable security definer set search_path = pg_catalog as $f$ select t from clock.at $f$;
create function clock.transaction_timestamp() returns timestamptz language sql stable security definer set search_path = pg_catalog as $f$ select t from clock.at $f$;
grant usage on schema clock to public;
grant execute on all functions in schema clock to public;
-- moves the clock to a later moment; a step back is a mistake of the test
create function clock.move(p_to timestamptz) returns void language plpgsql as $f$
begin
  if p_to < (select t from clock.at) then raise exception 'the clock goes forward only: % is before %', p_to, (select t from clock.at); end if;
  update clock.at set t = p_to;
end $f$;
-- one minute later, so that what follows is younger than what was before
create function clock.tick() returns void language sql as $f$ update clock.at set t = t + interval '1 minute' $f$;
revoke execute on function clock.move(timestamptz), clock.tick() from public;

-- whether a text calls for the time by a name that a search_path can lead to the clock
create function clock.calls(p_text text) returns boolean language sql immutable as $f$
  select coalesce(regexp_replace(p_text, 'clock\.\w+\(\)', '', 'g') ~* '\m(now|clock_timestamp|statement_timestamp|transaction_timestamp|timeofday)\s*\(\s*\)', false)
$f$;
-- whether a text asks for the time by a word of the language, or by a literal, that nothing can lead elsewhere
create function clock.words(p_text text) returns boolean language sql immutable as $f$
  select coalesce(p_text ~* '\m(current_date|current_timestamp|current_time|localtimestamp|localtime)\M|''(now|today|tomorrow|yesterday)''\s*::|pg_catalog\s*\.\s*(now|\w+_timestamp)\s*\(', false)
$f$;
-- a text with every question for the time put to the clock
create function clock.told(p_text text) returns text language sql immutable as $f$
  select regexp_replace(regexp_replace(p_text, '\m(now|clock_timestamp|statement_timestamp|transaction_timestamp)\(\)', 'clock.\1()', 'gi'),
    '\mcurrent_date\M', '(clock.now())::date', 'gi')
$f$;

-- the functions of the app: all of them stand in public; a second schema would show in the first assertion below
create view clock.functions as
  select p.oid, p.oid::regprocedure::text as sig, p.prosrc, pg_get_expr(p.proargdefaults, 0) as arguments, pg_get_function_sqlbody(p.oid) as parsed,
    (select substr(c, length('search_path=') + 1) from unnest(p.proconfig) c where c like 'search_path=%') as path
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind in ('f', 'p')
    and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e');

-- what asks for the time and does not get it from the clock: functions and the defaults of columns, one line of text
create function clock.missed() returns text language sql as $f$
  select coalesce(string_agg(x, '; ' order by x collate "C"), '') from (
    select 'function ' || sig from clock.functions
     where clock.words(prosrc) or clock.calls(arguments) or clock.words(arguments) or clock.calls(parsed) or clock.words(parsed)
        or (clock.calls(prosrc) and path is distinct from 'clock' and coalesce(path, '') not like 'clock,%')
    union all
    select 'default ' || d.adrelid::regclass || '.' || a.attname from pg_attrdef d join pg_class c on c.oid = d.adrelid
      join pg_attribute a on a.attrelid = d.adrelid and a.attnum = d.adnum
     where c.relnamespace = 'public'::regnamespace and (clock.calls(pg_get_expr(d.adbin, d.adrelid)) or clock.words(pg_get_expr(d.adbin, d.adrelid)))) m(x)
$f$;
-- what the app has that is bound to the time itself and keeps the real day, one line of text; the platform's own tables are not asked
create function clock.real_day() returns text language sql as $f$
  select coalesce(string_agg(x, '; ' order by x collate "C"), '') from (
    select 'policy ' || schemaname || '.' || tablename || ' ' || policyname, concat_ws(' ', qual, with_check) from pg_policies where schemaname in ('public', 'storage')
    union all select 'view ' || schemaname || '.' || viewname, definition from pg_views where schemaname = 'public'
    union all select 'view ' || schemaname || '.' || matviewname, definition from pg_matviews where schemaname = 'public'
    union all select 'check ' || coalesce((select relname from pg_class where oid = conrelid), (select typname from pg_type where oid = contypid)) || ' ' || conname,
      pg_get_constraintdef(oid) from pg_constraint where contype = 'c' and connamespace = 'public'::regnamespace
    union all select 'index ' || schemaname || '.' || indexname, indexdef from pg_indexes where schemaname = 'public'
    union all select 'trigger ' || c.relname || ' ' || t.tgname, pg_get_triggerdef(t.oid) from pg_trigger t join pg_class c on c.oid = t.tgrelid
      where not t.tgisinternal and c.relnamespace in ('public'::regnamespace, 'auth'::regnamespace)
  ) m(x, body) where clock.calls(body) or clock.words(body)
$f$;

-- the clock is set: what was restated, with its definition before and after, stays to be compared
create temp table restated (sig text, before text, after text);
do $do$
declare f record; d record; v_new text;
begin
  for f in select * from clock.functions where clock.words(prosrc) or clock.calls(arguments) or clock.words(arguments) loop
    v_new := regexp_replace(replace(pg_get_functiondef(f.oid), 'DEFAULT now()', 'DEFAULT clock.now()'), '\mcurrent_date\M', '(clock.now())::date', 'gi');
    insert into restated values (f.sig, pg_get_functiondef(f.oid), null);
    execute v_new;
    update restated set after = pg_get_functiondef(f.oid) where sig = f.sig;
  end loop;
  for f in select * from clock.functions where clock.calls(prosrc) loop
    execute format('alter function %s set search_path to clock, pg_catalog%s', f.sig,
      case when f.path is null then ', public' when f.path in ('', '""') then '' else ', ' || f.path end);
  end loop;
  for d in select x.adrelid::regclass as tab, string_agg(format('alter column %I set default %s', a.attname, clock.told(pg_get_expr(x.adbin, x.adrelid))), ', ') as todo
      from pg_attrdef x join pg_class c on c.oid = x.adrelid join pg_attribute a on a.attrelid = x.adrelid and a.attnum = x.adnum
      where c.relnamespace = 'public'::regnamespace and a.attgenerated = ''
        and (clock.calls(pg_get_expr(x.adbin, x.adrelid)) or clock.words(pg_get_expr(x.adbin, x.adrelid))) group by 1 loop
    execute format('alter table %s %s', d.tab, d.todo);
  end loop;
end $do$;

select is((select coalesce(string_agg(distinct s.nspname, ' '), '') from pg_proc p join pg_namespace s on s.oid = p.pronamespace
  where s.nspname not in ('public', 'pg_catalog', 'information_schema', 'extensions', 'clock',
      'auth', 'cron', 'graphql', 'graphql_public', 'net', 'pgbouncer', 'pgmq', 'pgsodium', 'realtime', 'storage', 'supabase_functions', 'supabase_migrations', 'vault')
    and s.nspname not like 'pg\_%' and s.nspname not like '\_%' and (clock.calls(p.prosrc) or clock.words(p.prosrc))), '',
  'the functions of the app that ask the time all stand in one schema, which the clock reaches');
select is(clock.missed(), '', 'no function and no column of the app asks the time without getting it from the clock');
select is(clock.real_day(), 'check profile_birthdays profile_birthdays_plausible',
  'one check keeps the real day, and no policy, view, index or trigger does');
select ok((select count(*) > 0 from restated where before ~* '\mcurrent_date\M'), 'there are functions with the word current_date, so the comparison below compares something');
select is((select coalesce(string_agg(sig, '; ' order by sig collate "C"), '') from restated
  where replace(replace(after, '(clock.now())::date', 'current_date'), 'DEFAULT clock.now()', 'DEFAULT now()')
    is distinct from regexp_replace(before, '\mcurrent_date\M', 'current_date', 'gi')), '',
  'a restated function is its present definition but for that word');

-- one of each kind, made after the clock was set, as a later migration might: the clock names it
create function public.clock_planted() returns timestamptz language sql stable as $f$ select now() $f$;
create function public.clock_planted_day(p_day date default current_date) returns date language sql stable as $f$ select p_day $f$;
create table public.clock_planted_rows (at timestamptz default now(), constraint clock_planted_check check (at <= now()));
select is(clock.missed(), 'default clock_planted_rows.at; function clock_planted(); function clock_planted_day(date)',
  'a function or a column that comes later and asks the time by itself is named');
select is(clock.real_day(), 'check clock_planted_rows clock_planted_check; check profile_birthdays profile_birthdays_plausible', 'and so is a check');
drop table public.clock_planted_rows;
drop function public.clock_planted(), public.clock_planted_day(date);

-- ---------------------------------------------------------------------------------------------------- how a person does something
-- person or business n
create function pg_temp.u(n int) returns uuid language sql immutable as $f$ select format('00000000-0000-4000-8567-%s', lpad((n + 567100000)::text, 12, '0'))::uuid $f$;
-- what was done, by whom and when on the clock, and what the server answered; and the things made on the way, by a name of the test's own
create temp table done (n serial, at timestamptz, who int, what text, answer text);
create temp table known (k text primary key, v text);
create function pg_temp.id(p_key text) returns text language plpgsql stable as $f$
begin
  return (select coalesce(v, 'nothing') from known where k = p_key);
end $f$;
-- a statement as person n (0: the server of a payment provider), signed in, one minute after the last one: its answer, or ERR with the code and the reason
create function pg_temp.says(n int, p_what text, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform clock.tick();
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  if n = 0 then
    perform set_config('request.jwt.claims', '{"role": "service_role"}', true);
    set local role service_role;
  else
    set local role authenticated;
  end if;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := btrim('ERR ' || sqlstate || ' ' || sqlerrm || ' ' || coalesce(d, ''));
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  insert into done (at, who, what, answer) select t, n, p_what, v from clock.at;
  return v;
end $f$;
-- person n calls a function of the app with these arguments; what it answers, or one field of it, is known from then on as p_key
create function pg_temp.does(n int, p_key text, p_function text, p_args jsonb, p_field text default null) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.says(n, p_function || ' ' || p_key, format('select (public.%I(%s))::text', p_function,
    (select string_agg(format('%I => %L', key, value), ', ') from jsonb_each_text(p_args))));
  if p_field is not null and v like '{%' then v := v::jsonb #>> string_to_array(p_field, '.'); end if;
  insert into known values (p_key, v) on conflict (k) do update set v = excluded.v;
  return v;
end $f$;
-- person n enters a row in a table that the app writes without a function of its own; its id is known from then on as p_key
create function pg_temp.enters(n int, p_key text, p_table text, p_row jsonb) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.says(n, p_table || ' ' || p_key, format('insert into public.%I (%s) values (%s) returning id::text', p_table,
    (select string_agg(format('%I', key), ', ') from jsonb_each_text(p_row)), (select string_agg(format('%L', value), ', ') from jsonb_each_text(p_row))));
  insert into known values (p_key, v) on conflict (k) do update set v = excluded.v;
  return v;
end $f$;
-- a request id of its own for every step that is done once
create function pg_temp.req() returns uuid language sql volatile as $f$ select gen_random_uuid() $f$;
-- the steps the server refused after a moment, one line of text
create function pg_temp.refused(p_after timestamptz default '-infinity') returns text language sql stable as $f$
  select coalesce(string_agg(to_char(at, 'DD.MM HH24:MI') || ' person ' || who || ' ' || what || ': ' || answer, E'\n' order by n), '') from done where answer like 'ERR %' and at > p_after
$f$;

-- ---------------------------------------------------------------------------------------------------------------- the people
-- 1 owns A, 2 owns B, 3 is C; 4 Ana and 5 Ben are members of A, 6 runs the desk of A without a right to its finances
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'three-' || n || '@deskilo.test', '', clock.now()
  from generate_series(1, 6) n;
update public.profiles p set display_name = x.name, first_name = split_part(x.name, ' ', 1), last_name = split_part(x.name, ' ', 2),
       street = '3 rue Conti', postal_code = '34120', city = 'Pézenas', country_code = 'FR'
  from (values (1, 'Hélène Aux'), (2, 'Béa Souffle'), (3, 'Jonas Kern'), (4, 'Ana Martin'), (5, 'Ben Roux'), (6, 'Max Accueil')) x(n, name) where p.id = pg_temp.u(x.n);
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, vat_id, legal_id, street, city, postal_code, address,
                               vat_regime_confirmed_at, role_permissions, feature_flags)
select pg_temp.u(w), t, c, 'EUR', z, pg_temp.u(w - 100), regime, vat, legal, street, city, zip, street || ', ' || zip || ' ' || city, clock.now(), '{"admin": ["viewStock"], "member": []}',
       '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true, "purchases": true, "supplyExpenses": true,
         "purchaseOrders": true, "stockManagement": true, "stockReceiving": true, "interWorkspaceOrders": true, "goodsDelivery": true, "invoiceCreditNotes": true, "moneyTab": true,
         "onlinePayments": true, "accountingBook": true, "accountingPeriods": true, "vatManagement": true, "vatDeclarations": true, "placeBooking": true,
         "spaceRental": true, "services": true, "sessions": true, "sessionPasses": true, "sessionFreelanceFees": true, "einvoiceReceiving": true}'::jsonb
       || case w when 101 then '{"inputVat": true}'::jsonb when 103 then '{"supplyClassification": true, "viesVerification": true}'::jsonb else '{}'::jsonb end
  from (values (101, 'Halle aux Bureaux', 'FR', 'Europe/Paris', 'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120'),
               (102, 'Atelier Souffle', 'FR', 'Europe/Paris', 'exempt', 'FR83404833048', '40483304800022', '9 rue des Potiers', 'Pézenas', '34120'),
               (103, 'Jonas Kern Bewegung', 'DE', 'Europe/Berlin', 'vat_registered', 'DE136695976', 'DE136695976', 'Wiesentalstraße 5', 'Freiburg', '79115'))
    x(w, t, c, z, regime, vat, legal, street, city, zip);
select public.ensure_default_site(id) from public.workspaces where id in (pg_temp.u(101), pg_temp.u(102), pg_temp.u(103));
update public.workspaces set vat_regime_confirmed_at = clock.now() where id in (pg_temp.u(101), pg_temp.u(102), pg_temp.u(103));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at, subscription_pct, customer_capacity) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2027-06-01', 0, null), (pg_temp.u(202), pg_temp.u(102), pg_temp.u(2), true, true, 'active', '2027-06-01', 0, null),
  (pg_temp.u(203), pg_temp.u(103), pg_temp.u(3), true, true, 'active', '2027-06-01', 0, null), (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2027-06-01', 100, 'consumer'),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(5), false, false, 'active', '2027-06-01', 50, 'consumer'), (pg_temp.u(206), pg_temp.u(101), pg_temp.u(6), false, true, 'active', '2027-06-01', 0, null);
select is((select format('%s %s', public.workspace_today(id), to_char(created_at at time zone timezone, 'YYYY-MM-DD HH24:MI')) from public.workspaces where id = pg_temp.u(101)),
  '2027-06-01 2027-06-01 08:00', 'the business was made on the first of June, and that is its today');

-- ---------------------------------------------------------------------------------------------------------- the start, 1 June
do $do$
declare a uuid := pg_temp.u(101); b uuid := pg_temp.u(102); c uuid := pg_temp.u(103); r jsonb;
begin
  -- the rates each business charges
  perform pg_temp.does(1, 'rates A', 'set_vat_rates', jsonb_build_object('p_workspace_id', a, 'p_rates',
    '[{"label": "Normal", "percent": 20, "is_default": true}, {"label": "Alimentation", "percent": 5.5}]'::jsonb));
  perform pg_temp.does(2, 'rates B', 'set_vat_rates', jsonb_build_object('p_workspace_id', b, 'p_rates',
    '[{"label": "Sans TVA", "percent": 0, "category": "E", "exemption_reason": "TVA non applicable, art. 293 B du CGI", "is_default": true}]'::jsonb));
  perform pg_temp.does(3, 'rates C', 'set_vat_rates', jsonb_build_object('p_workspace_id', c, 'p_rates', '[{"label": "Regelsatz", "percent": 19, "is_default": true}]'::jsonb));
  -- memberships of A, the room and its price by the hour
  perform pg_temp.does(1, 'bands', 'replace_fee_bands', jsonb_build_object('p_workspace_id', a, 'p_bands',
    '[{"from_pct": 0, "to_pct": 50, "fee_cents": 13000, "overage_fee_cents": 0}, {"from_pct": 50, "to_pct": 100, "fee_cents": 24000, "overage_fee_cents": 0}]'::jsonb));
  perform pg_temp.enters(1, 'level A', 'levels', jsonb_build_object('workspace_id', a, 'name', 'Rez-de-chaussée'));
  perform pg_temp.enters(1, 'room', 'offices', jsonb_build_object('workspace_id', a, 'level_id', pg_temp.id('level A'), 'name', 'Grande salle', 'x', 0, 'y', 0, 'w', 10, 'h', 10));
  perform pg_temp.does(1, 'room price', 'set_space_rental_fees_v1', jsonb_build_object('p_workspace_id', a, 'p_office_id', pg_temp.id('room'), 'p_level_id', null,
    'p_fees', '[{"unit": "hour", "fee_cents": 3300}]'::jsonb));
  -- the coffee: an item each, and the ten bags A begins with
  perform pg_temp.does(1, 'coffee A', 'create_stock_item_v1', jsonb_build_object('p_workspace_id', a, 'p_request_id', pg_temp.req(), 'p_item',
    jsonb_build_object('name', 'Café en grains 250 g', 'inventory_unit', 'piece', 'price_cents', 790,
      'vat_rate_id', (select id from public.vat_rates where workspace_id = a and percent = 5.5))), 'item_id');
  perform pg_temp.does(2, 'coffee B', 'create_stock_item_v1', jsonb_build_object('p_workspace_id', b, 'p_request_id', pg_temp.req(), 'p_item',
    jsonb_build_object('name', 'Café de la Halle', 'inventory_unit', 'piece', 'price_cents', 950)), 'item_id');
  -- each lot keeps its own cost
  perform pg_temp.does(1, 'coffee A by lot', 'save_stock_item_v1', jsonb_build_object('p_workspace_id', a, 'p_item_id', pg_temp.id('coffee A'), 'p_expected_revision',
    (select stock_revision from public.services where id::text = pg_temp.id('coffee A')),
    'p_request_id', pg_temp.req(), 'p_item', '{"tracking": "lot"}'::jsonb));
  perform pg_temp.does(2, 'coffee B by lot', 'save_stock_item_v1', jsonb_build_object('p_workspace_id', b, 'p_item_id', pg_temp.id('coffee B'), 'p_expected_revision',
    (select stock_revision from public.services where id::text = pg_temp.id('coffee B')),
    'p_request_id', pg_temp.req(), 'p_item', '{"tracking": "lot"}'::jsonb));
  -- customers
  perform pg_temp.does(1, 'B at A', 'billing_customer_create_v1', jsonb_build_object('p_workspace', a, 'p_capacity', 'business', 'p_party',
    '{"company": "Atelier Souffle", "street": "9 rue des Potiers", "postal_code": "34120", "city": "Pézenas", "country_code": "FR", "vat_id": "FR83404833048"}'::jsonb));
  perform pg_temp.does(1, 'C at A', 'billing_customer_create_v1', jsonb_build_object('p_workspace', a, 'p_capacity', 'business', 'p_party',
    '{"company": "Jonas Kern Bewegung", "street": "Wiesentalstraße 5", "postal_code": "79115", "city": "Freiburg", "country_code": "DE", "vat_id": "DE136695976"}'::jsonb));
  perform pg_temp.does(3, 'B at C', 'billing_customer_create_v1', jsonb_build_object('p_workspace', c, 'p_capacity', 'business', 'p_party',
    '{"company": "Atelier Souffle", "street": "9 rue des Potiers", "postal_code": "34120", "city": "Pézenas", "country_code": "FR", "vat_id": "FR83404833048"}'::jsonb));
  for r in select jsonb_build_object('k', k, 'n', n) from (values ('Dora', 'Dora Blanc'), ('Emil', 'Emil Noir'), ('Fay', 'Fay Vert')) x(k, n) loop
    perform pg_temp.does(2, r ->> 'k', 'billing_customer_create_v1', jsonb_build_object('p_workspace', b, 'p_capacity', 'consumer', 'p_party',
      jsonb_build_object('first_name', split_part(r ->> 'n', ' ', 1), 'last_name', split_part(r ->> 'n', ' ', 2), 'street', '1 rue Haute', 'postal_code', '34120', 'city', 'Pézenas', 'country_code', 'FR')));
  end loop;
  -- suppliers
  for r in select jsonb_build_object('n', n, 'w', w, 'k', k, 's', s) from (values (1, a, 'roaster', 'Torréfaction du Port'), (2, b, 'A at B', 'Halle aux Bureaux'),
      (2, b, 'C at B', 'Jonas Kern Bewegung'), (2, b, 'Gil at B', 'Gil Serra'), (3, c, 'A at C', 'Halle aux Bureaux')) x(n, w, k, s) loop
    perform pg_temp.does((r ->> 'n')::int, r ->> 'k', 'save_supplier_v2', jsonb_build_object('p_workspace_id', r ->> 'w', 'p_supplier_id', null, 'p_request_id', pg_temp.req(),
      'p_seen', '{}'::jsonb, 'p_changes', jsonb_build_object('name', r ->> 's')), 'id');
  end loop;
end $do$;

-- the place a business issues its documents from
create function pg_temp.site(n int) returns uuid language sql stable as $f$ select id from public.sites where workspace_id = pg_temp.u(100 + n) order by created_datetime limit 1 $f$;
-- the place of a business where goods stand, or a place that stands for the outside
create function pg_temp.place(p_business int, p_kind text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(p_business) and kind = p_kind order by created_datetime limit 1
$f$;
-- person n of the business that is billed gives a code, and the person of the other side links the customer or the supplier with it
create function pg_temp.links(p_from int, p_kind text, p_record text, p_to int) returns void language plpgsql as $f$
declare k text := p_kind || ' ' || p_record;
begin
  perform pg_temp.does(p_to, 'code ' || k, 'make_billing_party_link_code_v1', jsonb_build_object('p_workspace_id', pg_temp.u(100 + p_to), 'p_request_id', pg_temp.req()), 'code');
  if p_kind = 'customer' then
    perform pg_temp.does(p_from, 'link ' || k, 'request_billing_party_link_by_code_v1', jsonb_build_object('p_workspace_id', pg_temp.u(100 + p_from),
      'p_member_id', pg_temp.id(p_record), 'p_code', pg_temp.id('code ' || k), 'p_request_id', pg_temp.req()), 'link_id');
    perform pg_temp.does(p_to, 'linked ' || k, 'decide_billing_party_link_v1', jsonb_build_object('p_link_id', pg_temp.id('link ' || k), 'p_accept', true));
  else
    perform pg_temp.does(p_from, 'link ' || k, 'request_party_link_v1', jsonb_build_object('p_workspace_id', pg_temp.u(100 + p_from), 'p_kind', p_kind,
      'p_subject_id', pg_temp.id(p_record), 'p_code', pg_temp.id('code ' || k), 'p_request_id', pg_temp.req()), 'link_id');
    perform pg_temp.does(p_to, 'linked ' || k, 'decide_party_link_v1', jsonb_build_object('p_link_id', pg_temp.id('link ' || k), 'p_accept', true));
  end if;
end $f$;
do $do$
declare a uuid := pg_temp.u(101); b uuid := pg_temp.u(102); r record;
begin
  perform pg_temp.does(1, 'opening', 'stock_move_v1', jsonb_build_object('p_workspace_id', a, 'p_request_id', pg_temp.req(), 'p_reason', 'opening', 'p_lines',
    jsonb_build_array(jsonb_build_object('item_id', pg_temp.id('coffee A'), 'quantity', '10', 'from', pg_temp.place(101, 'opening'), 'to', pg_temp.place(101, 'warehouse'),
      'new_lot', jsonb_build_object('total_cost_minor', 4100)))));
  -- the partners know each other: whom one bills, and whom the other buys from
  perform pg_temp.links(1, 'customer', 'B at A', 2);
  perform pg_temp.links(2, 'supplier', 'A at B', 1);
  perform pg_temp.links(1, 'customer', 'C at A', 3);
  perform pg_temp.links(3, 'supplier', 'A at C', 1);
  perform pg_temp.links(3, 'customer', 'B at C', 2);
  perform pg_temp.links(2, 'supplier', 'C at B', 3);
  -- the studio: its class and its room, the passes and the single place, the two teachers and what each gets for a class
  perform pg_temp.does(2, 'class', 'create_service_v1', jsonb_build_object('p_workspace_id', b, 'p_request_id', pg_temp.req(), 'p_service',
    '{"name": "Souffle et mouvement", "price_cents": 1800, "duration_minutes": 60, "supply_class": "general"}'::jsonb), 'id');
  perform pg_temp.does(2, 'class is taught', 'save_service_v1', jsonb_build_object('p_workspace_id', b, 'p_service_id', pg_temp.id('class'), 'p_request_id', pg_temp.req(),
    'p_seen', '{"offered_as": null, "usual_capacity": null}'::jsonb, 'p_changes', '{"offered_as": "class", "usual_capacity": 12}'::jsonb));
  perform pg_temp.enters(2, 'studio', 'session_rooms', jsonb_build_object('workspace_id', b, 'name', 'Studio', 'capacity', 12));
  for r in select * from (values ('pass 4', 'session_pass', 'Carte de 4', 4, 6200), ('pass 10', 'session_pass', 'Carte de 10', 10, 14000), ('one place', 'single_session', 'Une séance', 1, 1800)) x(k, kind, name, n, price) loop
    perform pg_temp.enters(2, r.k, 'session_entitlement_products', jsonb_build_object('workspace_id', b, 'kind', r.kind, 'name', r.name, 'sessions', r.n, 'validity_days', 180,
      'price_minor', r.price, 'currency', 'EUR'));
  end loop;
  for r in select * from (values ('Jonas', 'C at B', 8500, '2027-06-15'::date), ('Gil', 'Gil at B', 4150, '2027-06-17')) x(k, supplier, fee, day) loop
    perform pg_temp.does(2, r.k, 'session_practitioner_save_v1', jsonb_build_object('p_workspace_id', b, 'p_id', null, 'p_display_name', r.k, 'p_public_lines', '',
      'p_service_ids', '{' || pg_temp.id('class') || '}', 'p_hours', '[]'::jsonb,
      'p_engagements', jsonb_build_array(jsonb_build_object('kind', 'contractor', 'valid_from', '2027-06-01', 'supplier_id', pg_temp.id(r.supplier)))));
    perform pg_temp.does(2, 'fee of ' || r.k, 'session_fee_rule_save_v1', jsonb_build_object('p_workspace_id', b, 'p_request_id', pg_temp.req(), 'p_rule',
      jsonb_build_object('engagement_id', (select e.id from public.session_practitioner_engagements e where e.practitioner_id::text = pg_temp.id(r.k)),
        'basis', 'session', 'amount_minor', r.fee, 'valid_from', '2027-06-01')));
    perform pg_temp.does(2, 'timetable of ' || r.k, 'session_entry_save', jsonb_build_object('p_workspace_id', b, 'p_entry_id', null, 'p_expected_revision', null, 'p_entry',
      jsonb_build_object('service_id', pg_temp.id('class'), 'practitioner_id', pg_temp.id(r.k), 'room_id', pg_temp.id('studio'), 'weekday', extract(isodow from r.day),
        'starts_local', '18:30', 'duration_minutes', 60, 'capacity', 12, 'valid_from', r.day, 'valid_until', r.day)));
  end loop;
end $do$;
select is(pg_temp.refused(), '', 'every step of the start is accepted');
select clock.move('2027-06-01 23:30+02');
select clock.move('2027-06-02 00:30+02');
select is((select public.workspace_today(id)::text from public.workspaces where id = pg_temp.u(101)), '2027-06-02',
  'half an hour after midnight it is the second of June there, though not yet in universal time');

-- ------------------------------------------------------------------------------------------------------------------- June
-- money that reached a business by transfer for an invoice, entered by its owner on that day
create function pg_temp.paid(n int, p_invoice text, p_cents int, p_day date) returns text language sql as $f$
  select pg_temp.does(n, 'payment of ' || p_invoice || ' on ' || p_day, 'take_invoice_payment_v1', jsonb_build_object('p_workspace_id', pg_temp.u(100 + n), 'p_invoice_id', pg_temp.id(p_invoice),
    'p_amount_cents', p_cents, 'p_method', 'bank_transfer', 'p_paid_on', p_day, 'p_note', '', 'p_request_id', pg_temp.req()))
$f$;
do $do$
declare a uuid := pg_temp.u(101); b uuid := pg_temp.u(102); r record;
begin
  -- 2: the memberships of the month
  perform clock.move('2027-06-02 09:00+02');
  perform pg_temp.does(1, 'A1', 'create_invoice', jsonb_build_object('p_workspace_id', a, 'p_member_id', pg_temp.u(204), 'p_period', '2027-06'));
  perform pg_temp.does(1, 'A2', 'create_invoice', jsonb_build_object('p_workspace_id', a, 'p_member_id', pg_temp.u(205), 'p_period', '2027-06'));
  -- 3: A orders coffee; B sells two passes and one place
  perform clock.move('2027-06-03 09:00+02');
  perform pg_temp.does(1, 'order of coffee', 'save_purchase_order_v1', jsonb_build_object('p_workspace_id', a, 'p_request_id', pg_temp.req(), 'p_expected_revision', 0, 'p_payload',
    jsonb_build_object('supplier_id', pg_temp.id('roaster'), 'currency', 'EUR', 'lines', jsonb_build_array(jsonb_build_object('description', 'Café en grains 250 g',
      'service_id', pg_temp.id('coffee A'), 'quantity', 40, 'unit_price_cents', 425)))), 'id');
  perform pg_temp.does(1, 'order of coffee sent', 'mark_purchase_order_sent_v1', jsonb_build_object('p_workspace_id', a, 'p_order_id', pg_temp.id('order of coffee'),
    'p_revision', 1, 'p_request_id', pg_temp.req()));
  for r in select * from (values ('B1', 'Dora', 'pass 4'), ('B2', 'Emil', 'pass 10'), ('B3', 'Fay', 'one place')) x(k, who, product) loop
    perform pg_temp.does(2, r.k, 'session_entitlement_sell_v1', jsonb_build_object('p_workspace_id', b, 'p_request_id', pg_temp.req(), 'p_holder', pg_temp.id(r.who),
      'p_product_id', pg_temp.id(r.product), 'p_policy', 'credit', 'p_reason', 'pays by transfer'), 'invoice_id');
  end loop;
  perform pg_temp.paid(2, 'B1', 6200, '2027-06-03');
  perform pg_temp.paid(2, 'B2', 10000, '2027-06-03');
  perform pg_temp.paid(2, 'B3', 1800, '2027-06-03');
  -- 4: Ana says what she transferred, and the owner of A confirms it
  perform clock.move('2027-06-04 09:00+02');
  perform pg_temp.does(4, 'transfer of Ana', 'record_payment', jsonb_build_object('p_workspace_id', a, 'p_member_id', pg_temp.u(204), 'p_amount_cents', 24000, 'p_method', 'bank_transfer',
    'p_paid_on', '2027-06-04', 'p_period', '2027-06', 'p_invoice_ids', '{' || pg_temp.id('A1') || '}', 'p_request_id', pg_temp.req()));
  perform pg_temp.does(1, 'transfer confirmed', 'respond_to_event', jsonb_build_object('p_event_id', pg_temp.id('transfer of Ana'), 'p_accept', true));
end $do$;

do $do$
declare a uuid := pg_temp.u(101); b uuid := pg_temp.u(102); v text;
begin
  -- 5: Ben pays online, and the provider reports the payment
  perform clock.move('2027-06-05 09:00+02');
  v := pg_temp.says(5, 'online payment of Ben', format('select order_id from public.open_payment_intent(%L, %L, ''mollie'', ''2027-06'', 13000, ''EUR'', %L, %L)', a, pg_temp.u(205),
    pg_temp.req(), '{' || pg_temp.id('A2') || '}'));
  perform pg_temp.does(0, 'online payment settled', 'settle_online_payment', jsonb_build_object('p_provider', 'mollie', 'p_order_id', v, 'p_capture_id', 'cap-ben', 'p_amount_cents', 13000));
  -- 7: the coffee arrives and is put on the shelf at the price of the order
  perform clock.move('2027-06-07 09:00+02');
  perform pg_temp.does(1, 'coffee arrives', 'record_purchase_order_receipt_v1', jsonb_build_object('p_workspace_id', a, 'p_order_id', pg_temp.id('order of coffee'), 'p_revision', 2,
    'p_received_on', '2027-06-07', 'p_lines', '[{"line_no": 1, "quantity": 40}]'::jsonb, 'p_note', '', 'p_request_id', pg_temp.req()));
  perform pg_temp.does(1, 'coffee on the shelf', 'put_away_receipt_v1', jsonb_build_object('p_workspace_id', a, 'p_receipt_id', (select id from public.purchase_order_receipts where workspace_id = a),
    'p_request_id', pg_temp.req(), 'p_allocations', jsonb_build_array(jsonb_build_object('receipt_line_id', (select id from public.purchase_order_receipt_lines where workspace_id = a),
      'location_id', pg_temp.place(101, 'warehouse'), 'quantity', '40', 'lot', '{"code": "TP-881"}'::jsonb, 'cost', jsonb_build_object('state', 'order_price')))));
  -- 8: the bill of the roaster, 9: paid
  perform clock.move('2027-06-08 09:00+02');
  perform pg_temp.does(1, 'bill of the roaster', 'save_purchase_draft_v1', jsonb_build_object('p_workspace_id', a, 'p_request_id', pg_temp.req(), 'p_expected_revision', 0, 'p_payload',
    jsonb_build_object('kind', 'bill', 'supplier_id', pg_temp.id('roaster'), 'original_reference', 'TP-881', 'original_date', '2027-06-08', 'payer_kind', 'unpaid', 'lines',
      jsonb_build_array(jsonb_build_object('description', 'Café en grains 250 g', 'gross_cents', 17935, 'net_cents', 17000, 'tax_cents', 935, 'tax_rate_percent', 5.5,
        'recoverable_tax_cents', 935)))), 'purchase_id');
  perform pg_temp.does(1, 'bill joined to its order', 'link_purchase_to_order_v1', jsonb_build_object('p_workspace_id', a, 'p_purchase_id', pg_temp.id('bill of the roaster'),
    'p_order_id', pg_temp.id('order of coffee')));
  perform pg_temp.does(1, 'bill of the roaster handed in', 'submit_purchase_v1', jsonb_build_object('p_workspace_id', a, 'p_purchase_id', pg_temp.id('bill of the roaster'),
    'p_revision', 1, 'p_request_id', pg_temp.req()), 'state');
  perform pg_temp.does(1, 'bill of the roaster approved', 'decide_purchase_v1', jsonb_build_object('p_workspace_id', a, 'p_purchase_id', pg_temp.id('bill of the roaster'),
    'p_revision', 1, 'p_approve', true, 'p_reason', '', 'p_request_id', pg_temp.req()), 'state');
  perform clock.move('2027-06-09 09:00+02');
  perform pg_temp.does(1, 'roaster paid', 'record_supplier_payment_v1', jsonb_build_object('p_workspace_id', a, 'p_obligation_id',
    (select id from public.purchase_obligations where purchase_id::text = pg_temp.id('bill of the roaster')), 'p_amount_cents', 17935, 'p_revision',
    (select revision from public.purchase_obligations where purchase_id::text = pg_temp.id('bill of the roaster')), 'p_request_id', pg_temp.req(), 'p_paid_on', '2027-06-09'));
end $do$;

-- an invoice of person n's business of these lines, saved as a draft and issued on the day of the clock; known as p_key
create function pg_temp.bills(n int, p_key text, p_customer text, p_day date, p_lines jsonb) returns text language plpgsql as $f$
begin
  perform pg_temp.does(n, 'draft of ' || p_key, 'save_standalone_invoice_draft_v1', jsonb_build_object('p_workspace_id', pg_temp.u(100 + n), 'p_draft_id', null, 'p_expected_revision', null,
    'p_subject', p_customer, 'p_service_date', p_day, 'p_due_on', p_day + 30, 'p_buyer_reference', '', 'p_purchase_order', '', 'p_lines', p_lines), 'draft_id');
  return pg_temp.does(n, p_key, 'issue_standalone_invoice_v1', jsonb_build_object('p_workspace_id', pg_temp.u(100 + n), 'p_draft_id', pg_temp.id('draft of ' || p_key),
    'p_revision', 1, 'p_request_id', pg_temp.req()), 'invoice_id');
end $f$;
-- the lot of coffee of a business that the first or the last goods in made
create function pg_temp.lot(p_business int, p_nth int) returns uuid language sql stable as $f$
  select id from (select l.id, row_number() over (order by l.created_datetime) as nth from public.stock_lots l where l.workspace_id = pg_temp.u(p_business)) x where nth = p_nth
$f$;
do $do$
declare a uuid := pg_temp.u(101); b uuid := pg_temp.u(102); v_line uuid := gen_random_uuid();
begin
  -- 10: two bags to Ana, from the lot A began with
  perform clock.move('2027-06-10 09:00+02');
  perform pg_temp.bills(1, 'A3', pg_temp.u(204)::text, '2027-06-10', jsonb_build_array(jsonb_build_object('line_id', v_line, 'description', 'Café en grains 250 g', 'quantity', '2',
    'unit_price', '7.90', 'basis', 'gross', 'supply', 'goods', 'item_id', pg_temp.id('coffee A'), 'base_quantity', '1', 'unit', '{"code": "piece", "label": "pc"}'::jsonb)));
  perform pg_temp.does(1, 'coffee to Ana', 'deliver_goods_v1', jsonb_build_object('p_workspace_id', a, 'p_source_kind', 'invoice', 'p_source_id', pg_temp.id('A3'), 'p_request_id', pg_temp.req(),
    'p_day', '2027-06-10', 'p_lines', jsonb_build_array(jsonb_build_object('line_id', v_line, 'quantity', '2', 'picks',
      jsonb_build_array(jsonb_build_object('lot_id', pg_temp.lot(101, 1), 'quantity', '2'))))));
  -- 11: B orders twelve bags from A, and A accepts the order
  perform clock.move('2027-06-11 09:00+02');
  perform pg_temp.does(2, 'order at A', 'save_purchase_order_v1', jsonb_build_object('p_workspace_id', b, 'p_request_id', pg_temp.req(), 'p_expected_revision', 0, 'p_payload',
    jsonb_build_object('supplier_id', pg_temp.id('A at B'), 'currency', 'EUR', 'lines', jsonb_build_array(jsonb_build_object('description', 'Café en grains 250 g',
      'service_id', pg_temp.id('coffee B'), 'quantity', 12, 'unit_price_cents', 635)))), 'id');
  perform pg_temp.does(2, 'order at A sent', 'mark_purchase_order_sent_v1', jsonb_build_object('p_workspace_id', b, 'p_order_id', pg_temp.id('order at A'), 'p_revision', 1, 'p_request_id', pg_temp.req()));
  perform pg_temp.does(2, 'order proposed', 'propose_counterpart_v1', jsonb_build_object('p_workspace_id', b, 'p_kind', 'purchase_order', 'p_document_id', pg_temp.id('order at A'),
    'p_partner_id', a, 'p_revision', 2, 'p_request_id', pg_temp.req()), 'id');
  perform pg_temp.does(1, 'order accepted', 'accept_counterpart_v1', jsonb_build_object('p_workspace_id', a, 'p_id', pg_temp.id('order proposed'), 'p_version', 1, 'p_request_id', pg_temp.req()));
end $do$;
select is(pg_temp.refused(), '', 'every step up to 11 June is accepted');
select is((select string_agg(format('%s at %s', q.pieces, round(l.total_cost_minor / l.quantity_received)), ', ' order by l.created_datetime) from public.stock_lots l
  cross join lateral (select sum(case when t.kind = 'warehouse' then m.quantity else 0 end - case when f.kind = 'warehouse' then m.quantity else 0 end)::int as pieces from public.stock_movements m
    join public.stock_locations f on f.id = m.from_location_id join public.stock_locations t on t.id = m.to_location_id where m.lot_id = l.id) q where l.workspace_id = pg_temp.u(101)),
  '8 at 410, 40 at 425', 'on 11 June A has eight bags left of the opening ones and all it bought, each lot at its own cost');
select is((select string_agg(format('%s %s: %s', x.k, i.total_cents, (select string_agg(format('%s %% %s + %s', trim_scale((t ->> 'percent')::numeric), t ->> 'net_cents', t ->> 'vat_cents'), ', ') from jsonb_array_elements(i.vat_totals) t)),
  '; ' order by x.k collate "C") from known x join public.invoices i on i.id::text = x.v where x.k in ('A1', 'A2', 'A3', 'B1', 'B2', 'B3')),
  'A1 24000: 20 % 20000 + 4000; A2 13000: 20 % 10833 + 2167; A3 1580: 5.5 % 1498 + 82; B1 6200: 0 % 6200 + 0; B2 14000: 0 % 14000 + 0; B3 1800: 0 % 1800 + 0',
  'the first six invoices are those of the table, to the cent');

-- person n takes over the invoice of a partner that arrived, as a bill of these amounts, perhaps of an order, and approves it; the bill is known as p_key
create function pg_temp.takes_over(n int, p_key text, p_invoice text, p_line jsonb, p_order text default null) returns void language plpgsql as $f$
declare w uuid := pg_temp.u(100 + n); d text; i record;
begin
  select number, issued_at::date as day into i from public.invoices where id::text = pg_temp.id(p_invoice);
  d := pg_temp.does(n, p_key, 'take_over_einvoice_v1', jsonb_build_object('p_workspace_id', w, 'p_inbox_id', (select id from public.einvoice_inbox where workspace_id = w and invoice_number = i.number),
    'p_request_id', pg_temp.req(), 'p_payload', jsonb_build_object('original_reference', i.number, 'original_date', i.day, 'lines', jsonb_build_array(p_line))), 'purchase_id');
  if p_order is not null then
    perform pg_temp.does(n, p_key || ' joined to its order', 'link_purchase_to_order_v1', jsonb_build_object('p_workspace_id', w, 'p_purchase_id', d, 'p_order_id', pg_temp.id(p_order)));
  end if;
  perform pg_temp.does(n, p_key || ' handed in', 'submit_purchase_v1', jsonb_build_object('p_workspace_id', w, 'p_purchase_id', d, 'p_revision', 1, 'p_request_id', pg_temp.req()), 'state');
  perform pg_temp.does(n, p_key || ' approved', 'decide_purchase_v1', jsonb_build_object('p_workspace_id', w, 'p_purchase_id', d, 'p_revision', 1, 'p_approve', true, 'p_reason', '',
    'p_request_id', pg_temp.req()), 'state');
end $f$;
-- person n pays p_cents on a bill, on the day it is on the clock
create function pg_temp.pays(n int, p_bill text, p_cents int) returns text language sql as $f$
  select pg_temp.does(n, p_bill || ' paid', 'record_supplier_payment_v1', jsonb_build_object('p_workspace_id', pg_temp.u(100 + n), 'p_obligation_id', o.id, 'p_amount_cents', p_cents,
      'p_revision', o.revision, 'p_request_id', pg_temp.req(), 'p_paid_on', public.workspace_today(pg_temp.u(100 + n))))
    from (select 1) one left join public.purchase_obligations o on o.purchase_id::text = pg_temp.id(p_bill)
$f$;
-- the class of B on a day, and somebody's place in it
create function pg_temp.class_on(p_day date) returns uuid language sql stable as $f$
  select id from public.sessions where workspace_id = pg_temp.u(102) and (starts_at at time zone 'Europe/Paris')::date = p_day
$f$;
create function pg_temp.place_of(p_who text, p_day date) returns uuid language sql stable as $f$
  select id from public.session_bookings where session_id = pg_temp.class_on(p_day) and member_id::text = pg_temp.id(p_who)
$f$;
-- the fee statement of B with a teacher for a month
create function pg_temp.statement(p_supplier text, p_month date default '2027-06-01') returns uuid language sql stable as $f$
  select id from public.session_fee_statements where supplier_id::text = pg_temp.id(p_supplier) and period_start = p_month
$f$;
do $do$
declare a uuid := pg_temp.u(101); b uuid := pg_temp.u(102); v_order text; v_line text; v_draft jsonb; v_saved jsonb; r record;
begin
  -- 11: the provider pays out what Ben paid, less its fee
  perform pg_temp.does(0, 'payout of the provider', 'record_provider_settlement_v1', jsonb_build_object('p_workspace_id', a, 'p_provider', 'mollie', 'p_settlement_id', 'stl-1', 'p_amount_cents', 12785,
    'p_currency', 'EUR', 'p_arrival_date', '2027-06-11', 'p_status', 'paid', 'p_costs',
    '[{"period": "2027-06", "method": "creditcard", "description": "Carte", "cost_count": 1, "amount_net_cents": 215}]'::jsonb));
  -- 14: the draft that B's order made at A names no item and no unit: A opens it, picks its coffee on the line and confirms the order
  perform clock.move('2027-06-14 09:00+02');
  v_order := pg_temp.id('order accepted')::jsonb ->> 'document_id';
  select jsonb_build_object('customer', o.subject_member_id, 'version', v.draft_version, 'on', v.ordered_on, 'reference', v.buyer_reference, 'lines', v.lines) into v_draft
    from public.customer_order_revisions v join public.customer_orders o on o.id = v.order_id where o.id::text = v_order;
  v_line := v_draft #>> '{lines,0,line_id}';
  v_saved := pg_temp.does(1, 'order completed', 'save_customer_order_draft_v1', jsonb_build_object('p_workspace_id', a, 'p_order_id', v_order, 'p_expected_version', v_draft -> 'version',
    'p_subject', v_draft -> 'customer', 'p_ordered_on', v_draft -> 'on', 'p_requested_on', null, 'p_buyer_reference', v_draft -> 'reference', 'p_notes', '', 'p_lines',
    jsonb_build_array(jsonb_build_object('line_id', v_line, 'description', 'Café en grains 250 g', 'quantity', '12', 'unit_price', '6.35', 'basis', 'net', 'supply', 'goods',
      'item_id', pg_temp.id('coffee A'), 'base_quantity', '1', 'unit', '{"code": "piece", "label": "pc"}'::jsonb))))::jsonb;
  perform pg_temp.does(1, 'order confirmed', 'confirm_customer_order_v1', jsonb_build_object('p_workspace_id', a, 'p_order_id', v_order, 'p_revision', v_saved -> 'revision',
    'p_expected_version', v_saved -> 'version'));
  -- A delivers the twelve bags from the lot it bought and invoices the order; the invoice goes to B
  perform pg_temp.does(1, 'coffee to B', 'deliver_goods_v1', jsonb_build_object('p_workspace_id', a, 'p_source_kind', 'order', 'p_source_id', v_order, 'p_request_id', pg_temp.req(),
    'p_day', '2027-06-14', 'p_lines', jsonb_build_array(jsonb_build_object('line_id', v_line, 'quantity', '12', 'picks',
      jsonb_build_array(jsonb_build_object('lot_id', pg_temp.lot(101, 2), 'quantity', '12'))))));
  perform pg_temp.does(1, 'invoice of the order', 'prepare_order_invoice_v1', jsonb_build_object('p_workspace_id', a, 'p_order_id', v_order, 'p_service_date', '2027-06-14',
    'p_due_on', '2027-07-14'), 'draft_revision');
  perform pg_temp.does(1, 'A5', 'invoice_customer_order_v1', jsonb_build_object('p_workspace_id', a, 'p_order_id', v_order, 'p_draft_revision', pg_temp.id('invoice of the order'), 'p_request_id', pg_temp.req()), 'invoice_id');
  perform pg_temp.does(1, 'A5 sent', 'deliver_linked_invoice_v1', jsonb_build_object('p_invoice_id', pg_temp.id('A5'), 'p_request_id', pg_temp.req()), 'state');
  -- places in the two classes, and C rents the room twice
  for r in select * from (values ('Dora', '2027-06-15'::date), ('Emil', '2027-06-15'), ('Fay', '2027-06-15'), ('Dora', '2027-06-17'), ('Emil', '2027-06-17')) x(who, day) loop
    perform pg_temp.does(2, 'place of ' || r.who || ' ' || r.day, 'session_book_for_client_v1', jsonb_build_object('p_workspace_id', b, 'p_request_id', pg_temp.req(),
      'p_session_id', pg_temp.class_on(r.day), 'p_member_id', pg_temp.id(r.who)));
  end loop;
  for r in select * from (values ('2027-06-15 09:00+02', 3), ('2027-06-22 14:00+02', 2)) x(at, hours) loop
    perform pg_temp.does(1, 'room ' || r.at, 'space_rental_book_v2', jsonb_build_object('p_workspace_id', a, 'p_request_id', pg_temp.req(), 'p_customer_id', pg_temp.id('C at A'),
      'p_kind', 'office', 'p_place_id', pg_temp.id('room'), 'p_starts_at', r.at, 'p_unit', 'hour', 'p_units', r.hours, 'p_ends_at', null));
  end loop;
  -- 15: B receives the coffee and just confirms what the page proposes, the price of the order; it takes the invoice of A over
  perform clock.move('2027-06-15 09:00+02');
  perform pg_temp.does(2, 'coffee at B', 'record_purchase_order_receipt_v1', jsonb_build_object('p_workspace_id', b, 'p_order_id', pg_temp.id('order at A'), 'p_revision',
    (select revision from public.purchase_orders where id::text = pg_temp.id('order at A')), 'p_received_on', '2027-06-15', 'p_lines', '[{"line_no": 1, "quantity": 12}]'::jsonb,
    'p_note', '', 'p_request_id', pg_temp.req()));
  perform pg_temp.does(2, 'coffee at B on the shelf', 'put_away_receipt_v1', jsonb_build_object('p_workspace_id', b, 'p_receipt_id', (select id from public.purchase_order_receipts where workspace_id = b),
    'p_request_id', pg_temp.req(), 'p_allocations', jsonb_build_array(jsonb_build_object('receipt_line_id', (select id from public.purchase_order_receipt_lines where workspace_id = b),
      'location_id', pg_temp.place(102, 'warehouse'), 'quantity', '12', 'lot', '{"code": "HALLE-1"}'::jsonb, 'cost', '{"state": "order_price"}'::jsonb))));
  perform pg_temp.takes_over(2, 'A5 at B', 'A5', '{"description": "Café", "gross_cents": 8039, "net_cents": 7620, "tax_cents": 419, "tax_rate_percent": 5.5, "recoverable_tax_cents": 0, "recognition_kind": "operating"}'
    || jsonb_build_object('service_id', pg_temp.id('coffee B'), 'quantity', '12', 'unit', 'piece'), 'order at A');
  -- in the evening everybody comes to the class of C
  perform clock.move('2027-06-15 18:20+02');
  for r in select * from (values ('Dora'), ('Emil'), ('Fay')) x(who) loop
    perform pg_temp.does(2, r.who || ' comes on the 15th', 'session_check_in_v1', jsonb_build_object('p_workspace_id', b, 'p_request_id', pg_temp.req(), 'p_booking_id', pg_temp.place_of(r.who, '2027-06-15')));
  end loop;
  -- 16: B pays a part, and A sees it arrive
  perform clock.move('2027-06-16 09:00+02');
  perform pg_temp.pays(2, 'A5 at B', 5000);
  perform pg_temp.paid(1, 'A5', 5000, '2027-06-16');
  -- 17: Dora comes to the class of Gil, Emil does not
  perform clock.move('2027-06-17 18:20+02');
  perform pg_temp.does(2, 'Dora comes on the 17th', 'session_check_in_v1', jsonb_build_object('p_workspace_id', b, 'p_request_id', pg_temp.req(), 'p_booking_id', pg_temp.place_of('Dora', '2027-06-17')));
  perform clock.move('2027-06-17 19:40+02');
  perform pg_temp.does(2, 'Emil is absent', 'session_mark_attendance_v1', jsonb_build_object('p_workspace_id', b, 'p_request_id', pg_temp.req(), 'p_booking_id', pg_temp.place_of('Emil', '2027-06-17'), 'p_came', false));
  -- 24: the server has closed both classes in the nights after them; A invoices the room, C takes the invoice over and pays on the 25th
  perform clock.move('2027-06-24 09:00+02');
  perform public.session_attendance_close_tick();
  perform pg_temp.bills(1, 'A4', pg_temp.id('C at A'), '2027-06-24', (select jsonb_agg(jsonb_build_object('line_id', gen_random_uuid(), 'reservation_charge_id', c.id) order by c.created_datetime)
    from public.reservation_charges c where c.workspace_id = a and c.member_id::text = pg_temp.id('C at A')));
  perform pg_temp.does(1, 'A4 sent', 'deliver_linked_invoice_v1', jsonb_build_object('p_invoice_id', pg_temp.id('A4'), 'p_request_id', pg_temp.req()), 'state');
  perform pg_temp.takes_over(3, 'A4 at C', 'A4', '{"description": "Grande salle", "gross_cents": 16500, "net_cents": 13750, "tax_cents": 2750, "tax_rate_percent": 20, "recoverable_tax_cents": 0, "recognition_kind": "operating"}');
  perform clock.move('2027-06-25 09:00+02');
  perform pg_temp.pays(3, 'A4 at C', 16500);
  perform pg_temp.paid(1, 'A4', 16500, '2027-06-25');
  -- 30: B proposes the two fee statements; C invoices its class, and B links that invoice to the statement and pays it
  perform clock.move('2027-06-30 09:00+02');
  for r in select * from (values ('Jonas', 'C at B'), ('Gil', 'Gil at B')) x(who, supplier) loop
    perform pg_temp.does(2, 'fees of ' || r.who, 'session_fee_statement_propose_v1', jsonb_build_object('p_workspace_id', b, 'p_supplier_id', pg_temp.id(r.supplier), 'p_day', '2027-06-30',
      'p_request_id', pg_temp.req()));
  end loop;
  -- C has the number of its customer looked up in the register of the Union first: without that answer it may not invoice without VAT
  perform pg_temp.does(0, 'number of B looked up', 'record_vies_check', jsonb_build_object('p_member_id', pg_temp.id('B at C'), 'p_vat_id', 'FR83404833048', 'p_status', 'valid',
    'p_consultation', 'WAPIAAAA1', 'p_detail', ''));
  perform pg_temp.bills(3, 'C1', pg_temp.id('B at C'), '2027-06-15', jsonb_build_array(jsonb_build_object('line_id', gen_random_uuid(), 'description', 'Souffle et mouvement, 15.06.2027', 'quantity', '1',
    'unit_price', '85.00', 'basis', 'net', 'supply', 'general', 'base_quantity', '1', 'unit', '{"code": "piece", "label": "Std."}'::jsonb)));
  perform pg_temp.does(3, 'C1 sent', 'deliver_linked_invoice_v1', jsonb_build_object('p_invoice_id', pg_temp.id('C1'), 'p_request_id', pg_temp.req()), 'state');
  perform pg_temp.takes_over(2, 'C1 at B', 'C1', '{"description": "Souffle et mouvement", "gross_cents": 8500, "net_cents": 8500, "tax_cents": 0, "tax_rate_percent": 0, "recognition_kind": "operating"}');
  perform pg_temp.does(2, 'C1 answers the statement', 'session_fee_statement_link_invoice_v1', jsonb_build_object('p_workspace_id', b, 'p_statement_id', pg_temp.statement('C at B'),
    'p_purchase_id', pg_temp.id('C1 at B'), 'p_request_id', pg_temp.req()), 'answer');
  perform pg_temp.pays(2, 'C1 at B', 8500);
  perform pg_temp.paid(3, 'C1', 8500, '2027-06-30');
  -- 1 July: the month is over and both statements can be confirmed; the one of Gil makes his bill, G1, which B approves and pays
  perform clock.move('2027-07-01 09:00+02');
  for r in select * from (values ('Jonas', 'C at B'), ('Gil', 'Gil at B')) x(who, supplier) loop
    perform pg_temp.does(2, 'fees of ' || r.who || ' confirmed', 'session_fee_statement_confirm_v1', jsonb_build_object('p_workspace_id', b, 'p_statement_id', pg_temp.statement(r.supplier),
      'p_revision', (select revision from public.session_fee_statements where id = pg_temp.statement(r.supplier)), 'p_request_id', pg_temp.req()), 'answer');
  end loop;
  insert into known select 'G1', document_id::text from public.session_fee_statements where id = pg_temp.statement('Gil at B');
  perform pg_temp.does(2, 'G1 approved', 'decide_purchase_v1', jsonb_build_object('p_workspace_id', b, 'p_purchase_id', pg_temp.id('G1'), 'p_revision', 1, 'p_approve', true, 'p_reason', '',
    'p_request_id', pg_temp.req()), 'state');
  perform pg_temp.pays(2, 'G1', 4150);
end $do$;
select is(pg_temp.refused(), '', 'every step up to 1 July is accepted, also the invoice without VAT to a business in another country of the Union');

-- ------------------------------------------------------------------------------------------------------- the first days of July
-- the check of a business for a month as its owner reads it, known as p_key
create function pg_temp.checks(n int, p_key text, p_month date default '2027-06-01') returns jsonb language sql as $f$
  select pg_temp.does(n, p_key, 'period_check_v1', jsonb_build_object('p_workspace_id', pg_temp.u(100 + n), 'p_issuer_site_id', pg_temp.site(n), 'p_from', p_month,
    'p_to', (p_month + interval '1 month - 1 day')::date))::jsonb
$f$;
do $do$
declare r record; v_n int; v_check jsonb; w uuid; v_role text; v_account text;
begin
  -- 3: each owner has the month checked; it names the accounts that are not chosen yet, and each of them is made and chosen
  perform clock.move('2027-07-03 09:00+02');
  for v_n in 1..3 loop
    w := pg_temp.u(100 + v_n);
    v_check := pg_temp.checks(v_n, 'first check ' || v_n);
    for v_role in select d ->> 'subject' from jsonb_array_elements(v_check #> '{postings,differences}') d where d ->> 'block' = 'unmappedRole' order by 1 loop
      v_account := pg_temp.does(v_n, 'account ' || v_role || ' ' || v_n, 'save_book_account', jsonb_build_object('p_workspace_id', w, 'p_issuer_site_id', pg_temp.site(v_n), 'p_id', null,
        'p_code', upper(v_role), 'p_name', v_role, 'p_account_type', public.book_role_account_type(v_role), 'p_is_posting', true, 'p_origin', 'manual', 'p_expected_revision', 0), 'id');
      perform pg_temp.does(v_n, 'use of ' || v_role || ' ' || v_n, 'save_book_mapping', jsonb_build_object('p_workspace_id', w, 'p_issuer_site_id', pg_temp.site(v_n), 'p_role', v_role,
        'p_account_id', v_account, 'p_effective_from', '2027-06-01', 'p_expected_revision', 0));
    end loop;
    perform pg_temp.does(v_n, 'books ' || v_n, 'save_book_profile', jsonb_build_object('p_workspace_id', w, 'p_issuer_site_id', pg_temp.site(v_n), 'p_authority_mode', 'local_book',
      'p_external_system', '', 'p_functional_currency', 'EUR', 'p_fiscal_year_start_month', 1, 'p_fiscal_year_start_day', 1, 'p_accounting_basis', 'accrual', 'p_effective_from', '2027-06-01',
      'p_expected_revision', 0));
    -- the invoices of the month go to the accountant
    perform pg_temp.does(v_n, 'export ' || v_n, 'record_book_export_v1', jsonb_build_object('p_workspace_id', w, 'p_format_id', 'generic-journal', 'p_from', '2027-06-01', 'p_to', '2027-06-30',
      'p_sha256', repeat('a', 64), 'p_bytes', 1000, 'p_rows', 10, 'p_documents', (select count(*) from public.invoices where workspace_id = w)));
  end loop;
  -- 4: A's return for June, filed on paper
  perform clock.move('2027-07-04 09:00+02');
  perform pg_temp.does(1, 'return of A', 'save_vat_declaration', jsonb_build_object('p_workspace_id', pg_temp.u(101), 'p_period_start', '2027-06-01', 'p_period_end', '2027-06-30'));
  perform pg_temp.does(1, 'return of A filed', 'mark_vat_declaration_submitted', jsonb_build_object('p_declaration_id',
    (select id from public.vat_declarations where workspace_id = pg_temp.u(101)), 'p_channel', 'manual', 'p_receipt', 'CA3-2027-06'));
  -- 5: the check once more, and the month is closed; for A filing the return has closed it already
  perform clock.move('2027-07-05 09:00+02');
  for v_n in 1..3 loop
    perform pg_temp.checks(v_n, 'check ' || v_n);
    continue when v_n = 1;
    perform pg_temp.does(v_n, 'June closed ' || v_n, 'close_book_period_v1', jsonb_build_object('p_workspace_id', pg_temp.u(100 + v_n), 'p_from', '2027-06-01', 'p_to', '2027-06-30'));
  end loop;
end $do$;

-- ------------------------------------------------------------------------------------------- one question each, for a business and a month
-- as the owner of business n reads it: what a function of the app answers him, without a place in the list of steps
create function pg_temp.reads(n int, p_sql text) returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  execute p_sql into v;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
-- cents as an amount with two places
create function pg_temp.eur(p_cents numeric) returns text language sql immutable as $f$ select to_char(p_cents / 100, 'FM999990.00') $f$;
-- which invoices business n issued in the month: whom to, net, VAT and gross
create function pg_temp.documents(n int, p_month date) returns text language sql as $f$
  select coalesce(string_agg(format('%s %s: %s + %s = %s', i.number, i.member_name, pg_temp.eur(t.net), pg_temp.eur(t.vat), pg_temp.eur(i.total_cents)),
      '; ' order by i.number collate "C"), 'none')
    from public.invoices i cross join lateral (select sum((x ->> 'net_cents')::int) as net, sum((x ->> 'vat_cents')::int) as vat from jsonb_array_elements(i.vat_totals) x) t
   where i.workspace_id = pg_temp.u(100 + n) and (i.issued_at at time zone 'Europe/Paris')::date between p_month and (p_month + interval '1 month - 1 day')::date
$f$;
-- what the invoices of the month come to for each rate
create function pg_temp.turnover(n int, p_month date) returns text language sql as $f$
  select coalesce(string_agg(format('%s %% %s + %s', p, pg_temp.eur(net), pg_temp.eur(vat)), '; ' order by p desc), 'none') from (
    select trim_scale((x ->> 'percent')::numeric) as p, sum((x ->> 'net_cents')::int) as net, sum((x ->> 'vat_cents')::int) as vat
      from public.invoices i cross join lateral jsonb_array_elements(i.vat_totals) x
     where i.workspace_id = pg_temp.u(100 + n) and (i.issued_at at time zone 'Europe/Paris')::date between p_month and (p_month + interval '1 month - 1 day')::date group by 1) r
$f$;
-- the return of the month as it was filed, for each rate: what was sold, or with "input" what was bought and is deducted
create function pg_temp.filed(n int, p_month date, p_direction text default 'output') returns text language sql as $f$
  select coalesce(string_agg(format('%s %% %s + %s', trim_scale((x ->> 'percent')::numeric), pg_temp.eur((x ->> 'net_cents')::int), pg_temp.eur((x ->> 'vat_cents')::int)), '; '
      order by (x ->> 'percent')::numeric desc), 'none')
    from public.vat_declarations d cross join lateral jsonb_array_elements(d.lines) x where d.workspace_id = pg_temp.u(100 + n) and d.period_start = p_month and d.status = 'filed'
     and coalesce(x ->> 'direction', 'output') = p_direction
$f$;
-- what each customer still owes at the end of the month, from the statement the owner reads, and what each supplier is still owed
create function pg_temp.still_open(n int, p_month date) returns text language plpgsql as $f$
declare v_in text; v_out text; v_end date := (p_month + interval '1 month - 1 day')::date;
begin
  select string_agg(x.name || ' ' || pg_temp.eur(x.due), ', ' order by x.name collate "C") into v_in from (
    select (select max(i.member_name) from public.invoices i where i.member_id = m.id) as name, (select sum((c ->> 'still_due_cents')::int) from jsonb_array_elements(pg_temp.reads(n,
        format('select public.customer_statement_v1(%L, %L, %L)', pg_temp.u(100 + n), m.id, v_end)) -> 'currencies') c) as due
      from public.members m where m.workspace_id = pg_temp.u(100 + n) and exists (select 1 from public.invoices i where i.member_id = m.id)) x where x.due <> 0;
  select string_agg(x.name || ' ' || pg_temp.eur(x.due), ', ' order by x.name collate "C") into v_out from (
    select s.name, sum(o.amount_cents - (select coalesce(sum(a.amount_cents), 0) from public.purchase_settlement_allocations a left join public.outgoing_payments p on p.id = a.payment_id
          left join public.purchase_documents c on c.id = a.credit_document_id
        where a.obligation_id = o.id and coalesce(p.booking_date, p.reported_paid_on, c.original_date) <= v_end)) as due
      from public.purchase_obligations o join public.purchase_documents d on d.id = o.purchase_id join public.suppliers s on s.id = d.supplier_id
     where o.workspace_id = pg_temp.u(100 + n) and d.original_date <= v_end group by s.name) x where x.due <> 0;
  return format('customers: %s; suppliers: %s', coalesce(v_in, 'nothing'), coalesce(v_out, 'nothing'));
end $f$;
-- the money of the month: what customers paid, what suppliers were paid, and what the provider of online payments kept
create function pg_temp.money(n int, p_month date) returns text language plpgsql as $f$
declare v_in bigint; v_out bigint; v_fee bigint; v_end date := (p_month + interval '1 month - 1 day')::date;
begin
  select sum(p.amount_cents) into v_in from public.invoice_match_payments p join public.ledger_entries l on l.id = p.payment_ledger_id
   where p.workspace_id = pg_temp.u(100 + n) and coalesce(l.occurred_on, (l.created_at at time zone 'Europe/Paris')::date) between p_month and v_end;
  select sum(a.amount_cents) into v_out from public.purchase_settlement_allocations a join public.outgoing_payments p on p.id = a.payment_id
   where a.workspace_id = pg_temp.u(100 + n) and coalesce(p.booking_date, p.reported_paid_on) between p_month and v_end;
  select sum(c.amount_net_cents) into v_fee from public.provider_settlement_costs c where c.workspace_id = pg_temp.u(100 + n) and c.period = to_char(p_month, 'YYYY-MM');
  return format('in %s, out %s, fees %s', pg_temp.eur(coalesce(v_in, 0)), pg_temp.eur(coalesce(v_out, 0)), pg_temp.eur(coalesce(v_fee, 0)));
end $f$;
-- the goods in the warehouse at the end of the month, lot by lot, and their value; with a number, only from that lot on
create function pg_temp.stock(n int, p_month date, p_from int default 1) returns text language sql as $f$
  select format('%s = %s', coalesce(string_agg(format('%s at %s', pieces, pg_temp.eur(round(cost))), ', ' order by nth), 'none'), pg_temp.eur(coalesce(sum(round(pieces * cost)), 0))) from (
    select row_number() over (order by l.created_datetime) as nth, l.total_cost_minor / l.quantity_received as cost,
        (select coalesce(sum(case when t.kind = 'warehouse' then m.quantity else 0 end - case when f.kind = 'warehouse' then m.quantity else 0 end), 0)::int from public.stock_movements m
          join public.stock_locations f on f.id = m.from_location_id join public.stock_locations t on t.id = m.to_location_id
         where m.lot_id = l.id and (m.created_datetime at time zone 'Europe/Paris')::date <= (p_month + interval '1 month - 1 day')::date) as pieces
      from public.stock_lots l where l.workspace_id = pg_temp.u(100 + n)) x where pieces <> 0 and nth >= p_from
$f$;
-- the fee statements of the month: the teacher, the classes, the amount, how it was answered
create function pg_temp.fees(n int, p_month date) returns text language sql as $f$
  select coalesce(string_agg(format('%s %s: %s, %s', s.name, t.state, pg_temp.eur(public.session_fee_total(t.id)), t.document_origin), '; ' order by s.name collate "C"), 'none')
    from public.session_fee_statements t join public.suppliers s on s.id = t.supplier_id where t.workspace_id = pg_temp.u(100 + n) and t.period_start = p_month
$f$;

select is(pg_temp.refused(), '', 'every step up to 5 July is accepted');
select is(pg_temp.documents(1, '2027-06-01'), 'INV-2027-0001 Ana MARTIN: 200.00 + 40.00 = 240.00; INV-2027-0002 Ben ROUX: 108.33 + 21.67 = 130.00; INV-2027-0003 Ana MARTIN: 14.98 + 0.82 = 15.80; '
  || 'INV-2027-0004 Atelier Souffle: 76.20 + 4.19 = 80.39; INV-2027-0005 Jonas Kern Bewegung: 137.50 + 27.50 = 165.00', 'A: the five invoices of June; the room is taxed where it stands');
select is(pg_temp.documents(2, '2027-06-01'), 'INV-2027-0001 Dora BLANC: 62.00 + 0.00 = 62.00; INV-2027-0002 Emil NOIR: 140.00 + 0.00 = 140.00; INV-2027-0003 Fay VERT: 18.00 + 0.00 = 18.00',
  'B: two passes and a place, without VAT');
select is(pg_temp.documents(3, '2027-06-01'), 'INV-2027-0001 Atelier Souffle: 85.00 + 0.00 = 85.00', 'C: the class it taught at B');
select is((select format('%s, %s, %s', i.vat_totals #>> '{0,category}', i.parties #>> '{seller,vat_id}', i.parties #>> '{buyer,vat_id}') from public.invoices i where i.id::text = pg_temp.id('C1')),
  'AE, DE136695976, FR83404833048', 'the invoice of C leaves the VAT to the customer and carries both VAT numbers');
select is(pg_temp.turnover(1, '2027-06-01'), '20 % 445.83 + 89.17; 5.5 % 91.18 + 5.01', 'A: the turnover of June for each rate');
select is(pg_temp.still_open(1, '2027-06-01'), 'customers: Ana MARTIN 15.80, Atelier Souffle 30.39; suppliers: nothing', 'A: who still owes what');
select is(pg_temp.still_open(2, '2027-06-01'), 'customers: Emil NOIR 40.00; suppliers: Halle aux Bureaux 30.39', 'B: who still owes what, and what it owes A');
select is(pg_temp.still_open(3, '2027-06-01'), 'customers: nothing; suppliers: nothing', 'C: nothing is open');
select is(pg_temp.money(1, '2027-06-01'), 'in 585.00, out 179.35, fees 2.15', 'A: the money of June');
select is(pg_temp.money(2, '2027-06-01'), 'in 180.00, out 135.00, fees 0.00', 'B: the money of June');
select is(pg_temp.money(2, '2027-07-01'), 'in 0.00, out 41.50, fees 0.00', 'B: the second teacher is paid on 1 July');
select is(pg_temp.money(3, '2027-06-01'), 'in 85.00, out 165.00, fees 0.00', 'C: the money of June');
select is(pg_temp.stock(1, '2027-06-01'), '8 at 4.10, 28 at 4.25 = 151.80', 'A: the coffee left, each lot at its own cost');
select is(pg_temp.fees(2, '2027-06-01'), 'Gil Serra confirmed: 41.50, generated; Jonas Kern Bewegung confirmed: 85.00, invoice', 'B: both teachers have their fee statement');
select is((select string_agg(format('%s %s', x.who, e.sessions_left), ', ' order by x.who) from (values ('Dora'), ('Emil'), ('Fay')) x(who)
    join public.session_entitlements e on e.member_id::text = pg_temp.id(x.who)), 'Dora 2, Emil 8, Fay 0', 'B: what is left on the passes; the place of the one who did not come is used up');
select is((select string_agg(k || ' ' || (v::jsonb ->> 'state'), ', ' order by k) from known where k ~ '^check [1-3]$'), 'check 1 clean, check 2 clean, check 3 clean', 'the check of each business finds no difference');
select is((select string_agg(format('%s %s to %s', n, p.period_from, p.period_to), '; ' order by n) from generate_series(1, 3) n
  join public.book_periods p on p.workspace_id = pg_temp.u(100 + n) and p.reopened_at is null),
  '1 2027-06-01 to 2027-06-30; 2 2027-06-01 to 2027-06-30; 3 2027-06-01 to 2027-06-30', 'June is closed in all three');
select matches(pg_temp.paid(n, k, 100, '2027-06-30'), '^ERR DKB08 ', format('a payment dated in the closed June is refused for %s', k)) from (values (1, 'A5'), (2, 'B2')) x(n, k);
select is(pg_temp.stock(2, '2027-06-01'), '12 at 6.70 = 80.39', 'B: the coffee costs it what it pays, with the VAT it cannot deduct');
select is(pg_temp.filed(1, '2027-06-01'), '20 % 445.83 + 89.17; 5.5 % 91.18 + 5.01', 'A: the return of June counts goods when they are delivered');

-- ------------------------------------------------------------------------------------------------------------------- July
-- tries a step and undoes it whatever the answer is; the answer stays known as p_key. For steps the server is there to refuse
create function pg_temp.asked(p_key text, p_call text) returns void language plpgsql as $f$
declare v text;
begin
  begin
    execute p_call;
    v := pg_temp.id(p_key);
    raise exception 'only asked';
  exception when others then if sqlerrm <> 'only asked' then raise; end if;
  end;
  insert into known values (p_key, v);
end $f$;
-- every answer the questions above give for a month and a business, so that a closed month can be read again later and compared
create function pg_temp.answers(p_month date) returns table (business int, question text, answer text) language sql as $f$
  select n, q, case q when 'documents' then pg_temp.documents(n, p_month) when 'turnover' then pg_temp.turnover(n, p_month) when 'filed' then pg_temp.filed(n, p_month)
      when 'open' then pg_temp.still_open(n, p_month) when 'money' then pg_temp.money(n, p_month) when 'stock' then pg_temp.stock(n, p_month) when 'fees' then pg_temp.fees(n, p_month)
      when 'input tax' then pg_temp.filed(n, p_month, 'input') end
    from generate_series(1, 3) n cross join unnest(array['documents', 'turnover', 'filed', 'open', 'money', 'stock', 'fees', 'input tax']) q
$f$;
-- how many places are left on the passes of the customers of B, today
create function pg_temp.passes() returns text language sql as $f$
  select string_agg(format('%s %s', x.who, (select sum(e.sessions_left) from public.session_entitlements e where e.member_id::text = pg_temp.id(x.who))), ', ' order by x.who) from (values ('Dora'), ('Emil'), ('Fay')) x(who)
$f$;
create temp table as_closed as select '2027-06-01'::date as month, * from pg_temp.answers('2027-06-01');
-- the answers for a month that read otherwise than when it was closed, one line of text
create function pg_temp.changed(p_month date) returns text language sql as $f$
  select coalesce(string_agg(format('%s %s: %s, now %s', c.business, c.question, c.answer, n.answer), E'\n' order by c.business, c.question), '')
    from as_closed c join pg_temp.answers(p_month) n on n.business = c.business and n.question = c.question where c.month = p_month and n.answer is distinct from c.answer
$f$;

-- ------------------------------------------------------------------------------------------------- eight comparisons after each month
-- Each answers nothing when all agrees, else the business, what differs, and both figures. The sides come from different places of the
-- app; what the app shows a person is read as the owner, signed in.
-- the last day of a month
create function pg_temp.ends(p_month date) returns date language sql immutable as $f$ select (p_month + interval '1 month - 1 day')::date $f$;
-- a business by its letter
create function pg_temp.letter(n int) returns text language sql immutable as $f$ select substr('ABC', n, 1) $f$;
-- one difference as text, or nothing when both sides are the same
create function pg_temp.differs(p_what text, p_side text, p_one numeric, p_other_side text, p_other numeric) returns text language sql immutable as $f$
  select case when coalesce(p_one, 0) <> coalesce(p_other, 0) then format('%s: %s %s, %s %s; ', p_what, p_side, pg_temp.eur(coalesce(p_one, 0)), p_other_side, pg_temp.eur(coalesce(p_other, 0))) else '' end
$f$;
-- what a customer owes business n on a day, from the statement its owner opens
create function pg_temp.on_statement(n int, p_member uuid, p_day date) returns bigint language sql as $f$
  select coalesce(sum((c ->> 'still_due_cents')::bigint), 0) from jsonb_array_elements(pg_temp.reads(n, format('select public.customer_statement_v1(%L, %L, %L)', pg_temp.u(100 + n), p_member, p_day)) -> 'currencies') c
$f$;
-- what a business owes a supplier on a day, from the papers: approved bills, less credit notes and the money that left
create function pg_temp.on_bills(p_supplier uuid, p_day date) returns bigint language sql stable as $f$
  select coalesce((select sum(l.gross_cents * case d.kind when 'credit_note' then -1 else 1 end) from public.purchase_documents d join public.purchase_lines l on l.purchase_id = d.id
      where d.supplier_id = p_supplier and d.state = 'approved' and d.original_date <= p_day), 0)
    - coalesce((select sum(p.amount_cents) from public.outgoing_payments p where p.payee_supplier_id = p_supplier and coalesce(p.booking_date, p.reported_paid_on) <= p_day), 0)
$f$;
-- the lines of the journal of business n from the first of June to a day, as the app computes them for its owner
create function pg_temp.journal(n int, p_from date, p_to date) returns table (kind text, document uuid, role text, qualifier text, cents bigint) language sql as $f$
  select p ->> 'kind', (p ->> 'document_id')::uuid, l ->> 'role', l ->> 'qualifier', (l ->> 'debit_cents')::bigint - (l ->> 'credit_cents')::bigint
    from jsonb_array_elements(pg_temp.reads(n, format('select public.compute_postings(%L, %L, %L, %L)', pg_temp.u(100 + n), pg_temp.site(n), p_from, p_to)) -> 'postings') p
    cross join lateral jsonb_array_elements(p -> 'lines') l
$f$;

-- 1. The statement of each customer, its invoices less the money that came in, and the list of open invoices say the same, and so do the
-- bills of each supplier less the money that left and the list of what is owed; the journal comes to the sum of both. A payment counts from
-- the day the money came, as it does on the statement; an online one, which carries no day, from its entry.
create function pg_temp.line_1(p_month date) returns text language plpgsql as $f$
declare v text := ''; r record; n int; v_end date := pg_temp.ends(p_month); v_today date; v_day date; v_list jsonb; v_owed jsonb; v_in bigint; v_out bigint; v_one bigint;
begin
  for n in 1..3 loop
    v_today := public.workspace_today(pg_temp.u(100 + n)); v_in := 0; v_out := 0;
    v_list := pg_temp.reads(n, format('select public.business_receivables_page_v1(%L, ''EUR'')', pg_temp.u(100 + n))) -> 'rows';
    v_owed := pg_temp.reads(n, format('select public.supplier_balances_v1(%L)', pg_temp.u(100 + n))) -> 'rows';
    for r in select i.member_id as id, max(i.member_name) as name from public.invoices i where i.workspace_id = pg_temp.u(100 + n) group by 1 order by max(i.member_name) collate "C" loop
      foreach v_day in array array[v_end, v_today] loop
        v_one := pg_temp.on_statement(n, r.id, v_day);
        v := v || pg_temp.differs(format('%s, %s on %s', pg_temp.letter(n), r.name, v_day), 'statement', v_one, 'invoices less payments',
          (select coalesce(sum(i.total_cents), 0) from public.invoices i where i.member_id = r.id and (i.issued_at at time zone 'Europe/Paris')::date <= v_day)
          - (select coalesce(sum(l.amount_cents), 0) from public.ledger_entries l where l.member_id = r.id and l.kind = 'credit' and l.category = 'payment' and coalesce(l.occurred_on, (l.created_at at time zone 'Europe/Paris')::date) <= v_day));
        if v_day = v_end then v_in := v_in + v_one; end if;
      end loop;
      v := v || pg_temp.differs(format('%s, %s today', pg_temp.letter(n), r.name), 'statement', v_one, 'open invoices',
        (select sum((x ->> 'still_due_cents')::bigint) from jsonb_array_elements(v_list) x where x ->> 'member_id' = r.id::text));
    end loop;
    for r in select s.id, s.name from public.suppliers s where s.workspace_id = pg_temp.u(100 + n) order by s.name collate "C" loop
      v_out := v_out + pg_temp.on_bills(r.id, v_end);
      v := v || pg_temp.differs(format('%s, supplier %s today', pg_temp.letter(n), r.name), 'list of what is owed',
        (select sum((x ->> 'remaining_cents')::bigint) from jsonb_array_elements(v_owed) x where x ->> 'supplier_id' = r.id::text), 'bills less payments', pg_temp.on_bills(r.id, v_today));
    end loop;
    select sum(cents) filter (where role = 'customers') as customers, -sum(cents) filter (where role = 'suppliers') as suppliers into r from pg_temp.journal(n, '2027-06-01', v_end);
    v := v || pg_temp.differs(format('%s, all customers on %s', pg_temp.letter(n), v_end), 'statements', v_in, 'journal', r.customers)
           || pg_temp.differs(format('%s, all suppliers on %s', pg_temp.letter(n), v_end), 'bills less payments', v_out, 'journal', r.suppliers);
  end loop;
  return v;
end $f$;

-- what the documents of business n make due in a month, for each rate and kind of VAT: goods with their invoice, a service and a deposit
-- with the money, on the day it came, each part of a payment as its share of the invoice. An invoice of goods stays one when a deposit is taken off in a line of its own
create function pg_temp.due(n int, p_month date) returns table (percent numeric, category text, net bigint, vat bigint) language sql stable as $f$
  select (t ->> 'percent')::numeric, t ->> 'category', sum(round((t ->> 'net_cents')::int * x.share))::bigint, sum(round((t ->> 'vat_cents')::int * x.share))::bigint
    from public.invoices i cross join lateral (select coalesce(bool_or(l #>> '{commercial,supply}' = 'goods'), false) as goods from jsonb_array_elements(i.lines) l) g
    cross join lateral (select case when g.goods then case when (i.issued_at at time zone 'Europe/Paris')::date between p_month and pg_temp.ends(p_month) then 1 else 0 end
        else (select coalesce(sum(p.amount_cents), 0)::numeric / nullif(i.total_cents, 0) from public.invoice_match_payments p join public.ledger_entries l on l.id = p.payment_ledger_id
          where p.invoice_id = i.id and coalesce(l.occurred_on, (l.created_at at time zone 'Europe/Paris')::date) between p_month and pg_temp.ends(p_month)) end as share) x
    cross join lateral jsonb_array_elements(i.vat_totals) t
   where i.workspace_id = pg_temp.u(100 + n) and x.share <> 0 group by 1, 2
$f$;
-- 2. For each rate the invoices of the month, the journal and the invoices handed to the accountant (each found by its id and its total) say the same turnover; the return says
-- what the documents make due, the return that was filed says it too, and the journal owes and deducts the same VAT.
create function pg_temp.line_2(p_month date) returns text language plpgsql as $f$
declare v text := ''; r record; n int; v_end date := pg_temp.ends(p_month); k text;
begin
  for n in 1..3 loop
    k := pg_temp.letter(n) || ' ' || to_char(p_month, 'YYYY-MM');
    create temp table journal_now on commit drop as select * from pg_temp.journal(n, p_month, v_end);
    for r in with papers as (select (t ->> 'percent')::numeric as percent, sum((t ->> 'net_cents')::int) as net, sum((t ->> 'vat_cents')::int) as vat from public.invoices i cross join lateral jsonb_array_elements(i.vat_totals) t
          where i.workspace_id = pg_temp.u(100 + n) and (i.issued_at at time zone 'Europe/Paris')::date between p_month and v_end group by 1),
        book as (select case qualifier when 'standard' then 20 when 'reduced' then 5.5 else 0 end as percent, -sum(cents) as net from journal_now where role = 'revenue' group by 1),
        handed as (select (t ->> 'percent')::numeric as percent, sum((t ->> 'net_cents')::int) as net, sum((t ->> 'vat_cents')::int) as vat
          from jsonb_array_elements(pg_temp.reads(n, format('select public.accounting_source_snapshot_v1(%L, %L, %L)', pg_temp.u(100 + n), p_month, v_end)) -> 'invoices') x
          join public.invoices i on i.id::text = x ->> 'id' and i.total_cents = (x ->> 'total_cents')::int cross join lateral jsonb_array_elements(i.vat_totals) t group by 1)
        select percent, p.net, p.vat, b.net as booked, h.net as handed, h.vat as handed_vat from papers p full join book b using (percent) full join handed h using (percent) order by percent desc loop
      v := v || pg_temp.differs(format('%s, sales at %s %%', k, trim_scale(r.percent)), 'invoices', r.net, 'journal', r.booked) || pg_temp.differs(format('%s, sales at %s %%', k, trim_scale(r.percent)), 'invoices', r.net, 'export', r.handed)
             || pg_temp.differs(format('%s, VAT at %s %%', k, trim_scale(r.percent)), 'invoices', r.vat, 'export', r.handed_vat);
    end loop;
    create temp table return_now on commit drop as select x ->> 'direction' as direction, (x ->> 'percent')::numeric as percent, x ->> 'category' as category, sum((x ->> 'net_cents')::bigint) as net, sum((x ->> 'vat_cents')::bigint) as vat
      from jsonb_array_elements(pg_temp.reads(n, format('select coalesce(jsonb_agg(to_jsonb(x)), ''[]'') from public.compute_vat_return(%L, %L, %L) x', pg_temp.u(100 + n), p_month, v_end))) x group by 1, 2, 3;
    for r in select percent, category, d.net, d.vat, t.net as return_net, t.vat as return_vat from pg_temp.due(n, p_month) d full join (select * from return_now where direction = 'output') t using (percent, category) order by 1 desc, 2 loop
      v := v || pg_temp.differs(format('%s, due at %s %% %s', k, trim_scale(r.percent), r.category), 'documents', r.net, 'return', r.return_net)
             || pg_temp.differs(format('%s, VAT due at %s %% %s', k, trim_scale(r.percent), r.category), 'documents', r.vat, 'return', r.return_vat);
    end loop;
    select -sum(cents) filter (where role = 'vat_output') as due, sum(cents) filter (where role = 'vat_input') as deducted, -sum(cents) filter (where role in ('vat_output', 'vat_pending') and kind in ('invoice', 'credit_note')) as charged
      into r from journal_now;
    v := v || pg_temp.differs(k || ', VAT due', 'journal', r.due, 'return', (select sum(vat) from return_now where direction = 'output'))
           || pg_temp.differs(k || ', VAT deducted', 'journal', r.deducted, 'return', (select sum(vat) from return_now where direction = 'input'))
           || pg_temp.differs(k || ', VAT charged', 'journal', r.charged, 'invoices', (select sum((t ->> 'vat_cents')::int) from public.invoices i cross join lateral jsonb_array_elements(i.vat_totals) t
             where i.workspace_id = pg_temp.u(100 + n) and (i.issued_at at time zone 'Europe/Paris')::date between p_month and v_end));
    if n = 1 then
      v := v || pg_temp.differs(k || ', VAT of the return', 'filed', (select sum((x ->> 'vat_cents')::int * case x ->> 'direction' when 'input' then -1 else 1 end) from public.vat_declarations d cross
        join lateral jsonb_array_elements(d.lines) x
        where d.workspace_id = pg_temp.u(101) and d.period_start = p_month and d.status = 'filed'), 'computed today', (select sum(vat * case direction when 'input' then -1 else 1 end) from return_now));
    end if;
    drop table return_now, journal_now;
  end loop;
  return v;
end $f$;

-- 3. Lot by lot the movements, the stock the app values and what a lot cost say the same; the pieces are what came in less what was
-- delivered, the two sides of each order between A and B are the same, and the lots cost what the suppliers' bills say.
create function pg_temp.line_3(p_month date) returns text language plpgsql as $f$
declare v text := ''; r record; n int; v_end date := pg_temp.ends(p_month); k text; v_value jsonb; v_pieces numeric; v_shown jsonb;
begin
  for n in 1..2 loop
    k := pg_temp.letter(n) || ' ' || to_char(p_month, 'YYYY-MM'); v_pieces := 0;
    v_value := pg_temp.reads(n, format('select public.stock_value_at_v1(%L, %L)', pg_temp.u(100 + n), (v_end + 1)::timestamp at time zone 'Europe/Paris')) -> 'items';
    for r in select row_number() over (order by l.created_datetime) as nth, l.total_cost_minor / l.quantity_received as cost, coalesce(m.pieces, 0) as pieces, (x ->> 'quantity')::numeric as shown, (x ->> 'value_minor')::numeric as value
        from public.stock_lots l left join lateral (select sum(case when t.kind = 'warehouse' then m.quantity else 0 end - case when f.kind = 'warehouse' then m.quantity else 0 end) as pieces from public.stock_movements m
            join public.stock_locations f on f.id = m.from_location_id join public.stock_locations t on t.id = m.to_location_id
            where m.lot_id = l.id and (m.created_datetime at time zone 'Europe/Paris')::date <= v_end) m on true
          left join jsonb_array_elements(v_value) x on x ->> 'lot_id' = l.id::text where l.workspace_id = pg_temp.u(100 + n) order by 1 loop
      v_pieces := v_pieces + r.pieces;
      if r.pieces <> coalesce(r.shown, 0) then v := v || format('%s, lot %s: %s pieces by the movements, %s in the stock; ', k, r.nth, trim_scale(r.pieces), trim_scale(coalesce(r.shown, 0))); end if;
      v := v || pg_temp.differs(format('%s, value of lot %s', k, r.nth), 'pieces at their cost', round(r.pieces * r.cost), 'stock', r.value);
    end loop;
    select coalesce((select sum(m.quantity) from public.stock_movements m join public.stock_locations f on f.id = m.from_location_id where m.workspace_id = pg_temp.u(100 + n) and f.kind = 'opening'), 0) as opening,
        coalesce((select sum(l.quantity) from public.purchase_order_receipt_lines l join public.purchase_order_receipts p on p.id = l.receipt_id where p.workspace_id = pg_temp.u(100 + n) and p.received_on <= v_end), 0) as received,
        coalesce((select sum(l.quantity) from public.goods_delivery_lines l join public.goods_deliveries d on d.id = l.delivery_id where d.workspace_id = pg_temp.u(100 + n) and d.delivered_on <= v_end), 0) as delivered,
        coalesce((select sum(s.quantity) from public.stock_reversals s join public.stock_movements m on m.id = s.movement_id where s.workspace_id = pg_temp.u(100 + n)
          and (m.created_datetime at time zone 'Europe/Paris')::date <= v_end), 0) as back into r;
    if v_pieces <> r.opening + r.received - r.delivered + r.back then
      v := v || format('%s: %s pieces by the movements, %s by what was received and delivered; ', k, trim_scale(v_pieces), trim_scale(r.opening + r.received - r.delivered + r.back));
    end if;
    -- what the goods that were received cost, on the shelf and on the bills of the suppliers they came from
    v := v || pg_temp.differs(k || ', goods received', 'lots', (select sum(l.total_cost_minor) from public.stock_lots l where l.workspace_id = pg_temp.u(100 + n) and (l.created_datetime at time zone 'Europe/Paris')::date <= v_end
        and exists (select 1 from public.stock_movements m where m.lot_id = l.id and m.receipt_line_id is not null)), 'bills',
      (select sum((l.gross_cents - l.recoverable_tax_cents) * case d.kind when 'credit_note' then -1 else 1 end) from public.purchase_documents d join public.purchase_lines l on l.purchase_id = d.id
        where d.workspace_id = pg_temp.u(100 + n) and d.state = 'approved' and d.original_date <= v_end and d.supplier_id in (select o.supplier_id from public.purchase_orders o where o.workspace_id = d.workspace_id)));
  end loop;
  -- the orders of B at A: sent by A less what came back, shown to B as sent, and taken in by B
  v_shown := pg_temp.reads(2, format('select public.counterparts_v1(%L)', pg_temp.u(102)));
  for r in select x.name, (select coalesce(sum(m.quantity - coalesce((select sum(s.quantity) from public.stock_reversals s where s.source_movement_id = m.id), 0)), 0) from public.goods_deliveries d
    join public.goods_delivery_lines l on l.delivery_id = d.id
          join public.goods_delivery_movements g on g.delivery_line_id = l.id join public.stock_movements m on m.id = g.movement_id where d.source_id::text = coalesce((select z.v::jsonb ->> 'document_id' from known z
            where z.k = x.sold and z.v like '{%'), pg_temp.id(x.sold)) and d.delivered_on <= v_end) as sent,
        (select coalesce(sum((e #>> '{shipment,lines,0,shipped}')::numeric), 0) from jsonb_array_elements(v_shown) e where e ->> 'id' = pg_temp.id(x.proposed)) as shown,
        (select coalesce(sum(l.quantity), 0) from public.purchase_order_receipt_lines l join public.purchase_order_receipts p on p.id = l.receipt_id where p.order_id::text = pg_temp.id(x.ordered) and p.received_on <= v_end) as taken
      from (values ('12 bags', 'order accepted', 'order proposed', 'order at A', '2027-06-14'::date), ('8 bags', '8 bags sold', '8 bags proposed', '8 bags at A', '2027-07-14'),
        ('3 bags again', '3 bags again sold', '3 bags again proposed', '3 bags again at A', '2027-07-19')) x(name, sold, proposed, ordered, day) where x.day <= v_end loop
    if r.sent <> r.taken or r.sent <> r.shown then
      v := v || format('order of %s: A sent %s, B is shown %s and took in %s; ', r.name, trim_scale(r.sent), trim_scale(r.shown), trim_scale(r.taken));
    end if;
  end loop;
  return v;
end $f$;

-- 4. What one of the three owes another is what the other has open: at the end of the month, today, and document by document.
create function pg_temp.line_4(p_month date) returns text language plpgsql as $f$
declare v text := ''; r record; d record; v_end date := pg_temp.ends(p_month); v_list jsonb;
begin
  for r in select x.*, pg_temp.id(x.customer)::uuid as c, pg_temp.id(x.supplier)::uuid as s, format('%s owes %s', pg_temp.letter(x.debtor), pg_temp.letter(x.creditor)) as k
      from (values (1, 'B at A', 2, 'A at B'), (1, 'C at A', 3, 'A at C'), (3, 'B at C', 2, 'C at B')) x(creditor, customer, debtor, supplier) loop
    v_list := pg_temp.reads(r.debtor, format('select public.supplier_balances_v1(%L)', pg_temp.u(100 + r.debtor))) -> 'rows';
    v := v || pg_temp.differs(format('%s on %s', r.k, v_end), 'its bills', pg_temp.on_bills(r.s, v_end), 'the statement of the other', pg_temp.on_statement(r.creditor, r.c, v_end))
           || pg_temp.differs(r.k || ' today', 'its list', (select sum((x ->> 'remaining_cents')::bigint) from jsonb_array_elements(v_list) x where x ->> 'supplier_id' = r.s::text),
                'the statement of the other', pg_temp.on_statement(r.creditor, r.c, public.workspace_today(pg_temp.u(100 + r.creditor))));
    for d in select coalesce(i.number, b.number) as number, i.cents, b.cents as billed
        from (select number, total_cents as cents from public.invoices where member_id = r.c and (issued_at at time zone 'Europe/Paris')::date <= v_end) i
        full join (select p.original_reference as number, sum(l.gross_cents * case p.kind when 'credit_note' then -1 else 1 end) as cents from public.purchase_documents p join public.purchase_lines l on l.purchase_id = p.id
          where p.supplier_id = r.s and p.state = 'approved' and p.original_date <= v_end group by 1) b on b.number = i.number order by coalesce(i.number, b.number) collate "C" loop
      v := v || pg_temp.differs(format('%s of %s to %s', d.number, pg_temp.letter(r.creditor), pg_temp.letter(r.debtor)), 'invoice', d.cents, 'bill', d.billed);
    end loop;
  end loop;
  return v;
end $f$;

-- 5. No duty stands twice: what the fee statements of a teacher come to is what he is billed for, a class stands in one statement; a rent
-- is charged and invoiced once; an order comes to its deposits and its invoice; a membership is invoiced once a month.
create function pg_temp.line_5(p_month date) returns text language plpgsql as $f$
declare v text := ''; r record; v_list jsonb;
begin
  v_list := pg_temp.reads(2, format('select public.session_fee_statements_v1(%L, %L)', pg_temp.u(102), p_month + 14)) -> 'statements';
  for r in select s.name, (select sum((l ->> 'fee_minor')::int) from jsonb_array_elements(v_list) x cross join lateral jsonb_array_elements(x -> 'lines') l where x ->> 'id' = t.id::text) as shown,
        (select sum(l.gross_cents) from public.purchase_lines l where l.purchase_id = t.document_id) as bill, public.session_fee_total(t.id) as fee
      from public.session_fee_statements t join public.suppliers s on s.id = t.supplier_id where t.workspace_id = pg_temp.u(102) and t.period_start = p_month and t.state = 'confirmed' order by s.name collate "C" loop
    v := v || pg_temp.differs(format('%s, fees of %s', to_char(p_month, 'YYYY-MM'), r.name), 'statement', r.shown, 'its bill', r.bill);
  end loop;
  for r in select s.name, (select sum(public.session_fee_total(t.id)) from public.session_fee_statements t where t.supplier_id = s.id and t.state = 'confirmed') as fees,
        (select sum(l.gross_cents) from public.purchase_documents d join public.purchase_lines l on l.purchase_id = d.id where d.supplier_id = s.id and d.state = 'approved') as bills
      from public.suppliers s where s.id::text in (pg_temp.id('C at B'), pg_temp.id('Gil at B')) order by s.name collate "C" loop
    v := v || pg_temp.differs(format('all fees of %s', r.name), 'statements', r.fees, 'bills', r.bills);
  end loop;
  select string_agg(format('the class of %s stands in %s fee statements; ', day, count), '' order by day) into r from (select l.day, count(distinct l.statement_id) from public.session_fee_lines l where l.kind = 'session'
    and l.corrects_line_id is null group by l.day, l.session_id having count(*) > 1) x;
  v := v || coalesce(r.string_agg, '');
  -- the rents by the hour: what each booking is charged, and where the invoices name that charge
  for r in select c.day, c.amount_cents as charged, coalesce(sum(i.cents), 0) as invoiced, count(i.*) as times from (select c.id, c.amount_cents, (x.starts_at at time zone 'Europe/Paris')::date as day
    from public.reservation_charges c join public.reservations x on x.id = c.reservation_id where c.workspace_id = pg_temp.u(101) and c.reversed_at is null) c
      left join (select (l #>> '{commercial,reservation_charge_id}')::uuid as charge, (l ->> 'amount_cents')::int as cents from public.invoices i cross join lateral jsonb_array_elements(i.lines) l
        where i.workspace_id = pg_temp.u(101)) i on i.charge = c.id group by c.id, c.day, c.amount_cents order by 1 loop
    if r.times <> 1 or r.charged <> r.invoiced then v := v || format('the rent of %s: charged %s, invoiced %s in %s lines; ', r.day, pg_temp.eur(r.charged), pg_temp.eur(r.invoiced), r.times); end if;
  end loop;
  v := v || pg_temp.differs('all rents by the hour', 'charges', (select sum(amount_cents) from public.reservation_charges where workspace_id = pg_temp.u(101) and reversed_at is null), 'account of the customer',
    (select sum(amount_cents) from public.ledger_entries where workspace_id = pg_temp.u(101) and kind = 'charge' and category = 'service'));
  -- the orders of A that are invoiced: pieces at their price with the VAT, against the invoice and the deposits it takes off
  for r in select o.reference, round(sum((l ->> 'quantity')::numeric * (l ->> 'unit_price')::numeric * 100 * case when l ->> 'basis' = 'gross' then 1 else 1 + case l ->> 'supply' when 'goods' then 0.055 else 0.2 end end)) as ordered,
        i.total_cents + coalesce((select sum(d.total_cents) from public.invoices d where d.id::text in (select x #>> '{commercial,deposit,invoice_id}' from jsonb_array_elements(i.lines) x)), 0) as invoiced
      from public.customer_orders o join public.customer_order_invoicings c on c.order_id = o.id join public.invoices i on i.id = c.invoice_id join public.customer_order_revisions e on e.id = c.revision_id
      cross join lateral jsonb_array_elements(e.lines) l group by o.id, o.reference, i.id order by o.reference collate "C" loop
    v := v || pg_temp.differs('order ' || r.reference, 'ordered', r.ordered, 'deposits and invoice', r.invoiced);
  end loop;
  select string_agg(format('%s has %s invoices for %s; ', name, count, period), '' order by name collate "C", period) into r from (select max(i.member_name) as name, i.period, count(*) from public.invoices i
    where i.workspace_id = pg_temp.u(101) and exists (select 1 from jsonb_array_elements(i.lines) l where l ->> 'kind' = 'subscription') group by i.member_id, i.period having count(*) > 1) x;
  return v || coalesce(r.string_agg, '');
end $f$;

-- 6. The two checks the app has of its own: what they report for each business, with their words.
create function pg_temp.line_6(p_month date) returns text language plpgsql as $f$
declare v text := ''; n int; v_check jsonb;
begin
  for n in 1..3 loop
    v := v || coalesce((select string_agg(format('%s: %s, %s; ', pg_temp.letter(n), x ->> 'check', x ->> 'detail'), '' order by x ->> 'check', x ->> 'detail')
      from jsonb_array_elements(pg_temp.reads(n, format('select jsonb_agg(to_jsonb(x)) from public.reconcile_workspace(%L) x', pg_temp.u(100 + n)))) x), '');
    v_check := pg_temp.reads(n, format('select public.period_check_v1(%L, %L, %L, %L)', pg_temp.u(100 + n), pg_temp.site(n), p_month, pg_temp.ends(p_month)));
    if v_check ->> 'state' is distinct from 'clean' then
      v := v || format('%s %s: the check says %s in %s; ', pg_temp.letter(n), to_char(p_month, 'YYYY-MM'), v_check ->> 'state',
        (select string_agg(e.key, ', ' order by e.key) from jsonb_each(v_check) e where jsonb_typeof(e.value) = 'object' and e.value ->> 'state' <> 'clean'));
    end if;
  end loop;
  return v;
end $f$;

-- 7. What a closed month read when it was closed, longer than the answers above: the journal, the return as it is computed, the export
-- and the statement of each customer, each as the app answers its owner.
create function pg_temp.long_answers(p_month date) returns table (business int, question text, answer text) language plpgsql as $f$
declare n int; w uuid; r record; v jsonb;
begin
  for n in 1..3 loop
    w := pg_temp.u(100 + n); business := n;
    question := 'journal'; answer := pg_temp.reads(n, format('select public.compute_postings(%L, %L, %L, %L) -> ''postings''', w, pg_temp.site(n), p_month, pg_temp.ends(p_month)))::text; return next;
    question := 'return'; answer := pg_temp.reads(n, format('select jsonb_agg(to_jsonb(x)) from public.compute_vat_return(%L, %L, %L) x', w, p_month, pg_temp.ends(p_month)))::text; return next;
    v := pg_temp.reads(n, format('select public.accounting_source_snapshot_v1(%L, %L, %L)', w, p_month, pg_temp.ends(p_month)));
    question := 'export of invoices'; answer := (v -> 'invoices')::text; return next;
    question := 'export of bills'; answer := (v -> 'purchases')::text; return next;
    for r in select i.member_id, max(i.member_name) as name from public.invoices i where i.workspace_id = w group by 1 loop
      question := 'statement of ' || r.name;
      select string_agg(format('%s due %s', c ->> 'currency', pg_temp.eur((c ->> 'still_due_cents')::int)) || ' ' || coalesce((c -> 'invoices')::text, ''), ' ') into answer
        from jsonb_array_elements(pg_temp.reads(n, format('select public.customer_statement_v1(%L, %L, %L)', w, r.member_id, pg_temp.ends(p_month))) -> 'currencies') c;
      answer := coalesce(answer, 'nothing'); return next;
    end loop;
  end loop;
end $f$;
create temp table long_as_closed (month date, business int, question text, answer text);
-- the closed month against what stood then: each answer above, and each long one, of which the end that differs is named
create function pg_temp.line_7(p_month date) returns text language sql as $f$
  select pg_temp.changed(p_month) || coalesce((select string_agg(format('%s, %s of %s: %s characters when it was closed, %s now; ', pg_temp.letter(n.business), n.question, to_char(p_month, 'YYYY-MM'), length(c.answer),
    length(n.answer)), '' order by n.business, n.question collate "C")
    from pg_temp.long_answers(p_month) n left join long_as_closed c on c.month = p_month and c.business = n.business and c.question = n.question
    where coalesce(c.answer, 'nothing') is distinct from n.answer), '')
$f$;

-- 8. Nobody reads what belongs to another business: the owner of each of the three, the member of the staff of A who has no right to its
-- finances, and a customer of A. Every table that carries a business is counted as that person; every reading function of the app that a
-- business and days are enough for is asked for another of the three, and must refuse or answer as for a business that does not exist. Within A
-- neither the staff nor the customer finds an invoice, a payment or a bill of somebody else in any table.
create function pg_temp.line_8(p_month date) returns text language plpgsql as $f$
declare v text := ''; p int; w int; r record; own uuid; other uuid; q text; a text; b text; c bigint; mine text; nowhere constant text := '00000000-0000-4000-8567-999999999999'; v_who text;
  tabs text[] := '{}'; asks jsonb;
begin
  -- the tables that carry a business and hold a row at all
  for r in select t.oid::regclass::text as tab from pg_class t join pg_attribute x on x.attrelid = t.oid and x.attname = 'workspace_id' and not x.attisdropped where t.relnamespace = 'public'::regnamespace
      and t.relkind in ('r', 'p', 'v') and has_any_column_privilege('authenticated', t.oid, 'select') order by 1 loop
    execute format('select count(*) from (select 1 from %s limit 1) x', r.tab) into c;
    if c > 0 then tabs := tabs || r.tab; end if;
  end loop;
  -- the functions that only read, may be called by anybody signed in, and need no more than a business, days and a currency
  select jsonb_agg(to_jsonb(z) order by z.proname) into asks from (select f.proname, f.proretset, string_agg(case x.i when 1 then '%1$L' else case when format_type(x.t,
    null) = 'date' then quote_literal(case when x.name ~ '(to|end)$' then pg_temp.ends(p_month) else p_month end)
      when x.name like '%currency%' then quote_literal('EUR') else quote_literal(p_month + time '12:00') end end, ', ' order by x.i) as args
      from pg_proc f cross join lateral unnest(f.proargtypes::oid[], f.proargnames[1:f.pronargs]) with ordinality x(t, name, i)
      where f.pronamespace = 'public'::regnamespace and f.prokind = 'f' and f.provolatile in ('s', 'i') and has_function_privilege('authenticated', f.oid, 'execute') and x.i <= f.pronargs - f.pronargdefaults
      group by f.oid, f.proname, f.proretset having bool_and(case x.i when 1 then format_type(x.t, null) = 'uuid' and x.name like 'p\_workspace%' else format_type(x.t, null) in ('date', 'timestamp with time zone')
        or x.name like '%currency%' end)) z;
  foreach p in array array[1, 2, 3, 4, 6] loop
    own := pg_temp.u(case p when 2 then 102 when 3 then 103 else 101 end);
    v_who := case p when 4 then 'a customer of A' when 6 then 'the staff of A' else 'the owner of ' || pg_temp.letter(p) end;
    -- in A, what is not this person's: invoices, entries of the account, payments and bills
    select string_agg(x.id, '|') into mine from (select i.id::text from public.invoices i where i.workspace_id = own and i.member_id <> pg_temp.u(200 + p) union all
      select l.id::text from public.ledger_entries l where l.workspace_id = own and l.member_id <> pg_temp.u(200 + p) union all select o.id::text from public.outgoing_payments o where o.workspace_id = own
      union all select d.id::text from public.purchase_documents d where d.workspace_id = own) x(id);
    perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p), 'role', 'authenticated', 'aal', 'aal2')::text, true);
    for r in select t as tab from unnest(tabs) t loop
      q := format('select count(*) from %s where workspace_id <> %L%s', r.tab, own, case when p > 3 and has_table_privilege('authenticated', r.tab, 'select') then format(' or %s::text ~ %L', split_part(r.tab, '.', -1), mine) else '' end);
      c := 0;
      set local role authenticated;
      begin execute q into c; exception when insufficient_privilege then null; end;
      reset role;
      if c > 0 then v := v || format('%s reads %s rows of others in %s; ', v_who, c, r.tab); end if;
    end loop;
    for r in select * from jsonb_to_recordset(asks) x(proname text, proretset boolean, args text) loop
      q := case when r.proretset then 'select jsonb_agg(x)::text from public.%2$I(' || r.args || ') x' else 'select public.%2$I(' || r.args || ')::text' end;
      -- one of the other two businesses in one month, the other one in the next
      foreach w in array (select array_agg(x) from (select x from unnest(array[101, 102, 103]) x where pg_temp.u(x) <> own order by x offset (extract(month from p_month)::int + p) % 2 limit 1) y) loop
        other := pg_temp.u(w);
        set local role authenticated;
        begin execute format(q, other, r.proname) into a; exception when others then a := null; end;
        if a is not null then begin execute format(q, nowhere, r.proname) into b; exception when others then b := null; end; end if;
        reset role;
        if a is not null and replace(a, other::text, nowhere) is distinct from b then v := v || format('%s is told of %s by %s; ', v_who, pg_temp.letter(w - 100), r.proname); end if;
      end loop;
    end loop;
    perform set_config('request.jwt.claims', '', true);
  end loop;
  return v;
end $f$;

-- what a comparison names although nothing is wrong between the books, or although it is known and waits for its repair, with the reason
create temp table named_differences (line int, month date, words text, reason text);
-- comparison n for a month
create function pg_temp.line(p_line int, p_month date) returns text language plpgsql as $f$
begin
  return case p_line when 1 then pg_temp.line_1(p_month) when 2 then pg_temp.line_2(p_month) when 3 then pg_temp.line_3(p_month) when 4 then pg_temp.line_4(p_month)
    when 5 then pg_temp.line_5(p_month) when 6 then pg_temp.line_6(p_month) when 7 then pg_temp.line_7(p_month) when 8 then pg_temp.line_8(p_month) end;
end $f$;
-- all eight for a month that was just closed: each must answer nothing, or its named difference word for word. After a correction and at
-- the end the eighth, the longest, is left out: who may read what does not go by month
create function pg_temp.agree(p_month date, p_when text) returns setof text language sql as $f$
  select is(pg_temp.line(k, p_month), coalesce((select d.words from named_differences d where d.line = k and d.month = p_month), ''), format('%s, %s: %s', to_char(p_month, 'YYYY-MM'), p_when,
      (array['what is open on statements, papers, lists and journal', 'sales and VAT on invoices, journal, return and export', 'goods in movements, stock, papers and on both sides of an order',
        'what one owes is what the other has open', 'no duty stands twice', 'the two checks of the app report nothing', 'the closed month reads as when it was closed', 'nobody reads what is another business''s'])[k]))
    from generate_series(1, case p_when when 'just closed' then 8 else 7 end) k order by k
$f$;
-- puts one fault into the tables, asks comparison n, and undoes the fault: what the comparison named
create function pg_temp.with_fault(p_line int, p_month date, p_fault text) returns text language plpgsql as $f$
declare v text;
begin
  begin
    execute p_fault;
    v := pg_temp.line(p_line, p_month);
    raise exception 'only tried';
  exception when others then if sqlerrm <> 'only tried' then raise; end if;
  end;
  return v;
end $f$;
insert into long_as_closed select '2027-06-01', * from pg_temp.long_answers('2027-06-01');
select pg_temp.agree('2027-06-01', 'just closed');

-- a customer order of A with these lines, saved and confirmed by its owner; known as p_key
create function pg_temp.orders(p_key text, p_customer text, p_day date, p_lines jsonb) returns text language plpgsql as $f$
declare v jsonb;
begin
  v := pg_temp.does(1, 'draft of ' || p_key, 'save_customer_order_draft_v1', jsonb_build_object('p_workspace_id', pg_temp.u(101), 'p_order_id', null, 'p_expected_version', null,
    'p_subject', p_customer, 'p_ordered_on', p_day, 'p_requested_on', null, 'p_buyer_reference', '', 'p_notes', '', 'p_lines', p_lines))::jsonb;
  insert into known values (p_key, v ->> 'order_id') on conflict (k) do update set v = excluded.v;
  return pg_temp.does(1, p_key || ' confirmed', 'confirm_customer_order_v1', jsonb_build_object('p_workspace_id', pg_temp.u(101), 'p_order_id', v ->> 'order_id', 'p_revision', 1, 'p_expected_version', 1));
end $f$;
-- the lines of an order of A as they stand
create function pg_temp.order_lines(p_order text) returns jsonb language sql stable as $f$
  select v.lines from public.customer_order_revisions v where v.order_id::text = pg_temp.id(p_order) order by v.revision desc limit 1
$f$;
-- A invoices an order: all of it, less the deposits that were paid
create function pg_temp.invoices_order(p_key text, p_order text, p_day date) returns text language plpgsql as $f$
declare v jsonb;
begin
  v := pg_temp.does(1, 'invoice ' || p_key || ' prepared', 'prepare_order_invoice_v1', jsonb_build_object('p_workspace_id', pg_temp.u(101), 'p_order_id', pg_temp.id(p_order), 'p_service_date', p_day, 'p_due_on', p_day + 30))::jsonb;
  return pg_temp.does(1, p_key, 'invoice_customer_order_v1', jsonb_build_object('p_workspace_id', pg_temp.u(101), 'p_order_id', pg_temp.id(p_order), 'p_draft_revision', v -> 'draft_revision',
    'p_request_id', pg_temp.req()) || case when v ->> 'review_digest' is null then '{}'::jsonb else jsonb_build_object('p_reviewed_digest', v -> 'review_digest') end, 'invoice_id');
end $f$;
-- A delivers pieces of the first line of an order from one of its lots
create function pg_temp.sends(p_key text, p_order text, p_day date, p_pieces int, p_lot int) returns text language sql as $f$
  select pg_temp.does(1, p_key, 'deliver_goods_v1', jsonb_build_object('p_workspace_id', pg_temp.u(101), 'p_source_kind', 'order', 'p_source_id', pg_temp.id(p_order), 'p_request_id', pg_temp.req(),
    'p_day', p_day, 'p_lines', jsonb_build_array(jsonb_build_object('line_id', pg_temp.order_lines(p_order) #>> '{0,line_id}', 'quantity', p_pieces::text, 'picks',
      jsonb_build_array(jsonb_build_object('lot_id', pg_temp.lot(101, p_lot), 'quantity', p_pieces::text))))))
$f$;
-- B orders pieces of coffee from A at a price without VAT, and A takes the order up, picks its coffee on the line and confirms it: known
-- as the purchase order "<name> at A", the proposal "<name> proposed" and the order of A "<name> sold"
create function pg_temp.linked_order(p_name text, p_day date, p_pieces int, p_cents int) returns void language plpgsql as $f$
declare a uuid := pg_temp.u(101); b uuid := pg_temp.u(102); k text := p_name || ' sold'; v jsonb;
begin
  perform pg_temp.does(2, p_name || ' at A', 'save_purchase_order_v1', jsonb_build_object('p_workspace_id', b, 'p_request_id', pg_temp.req(), 'p_expected_revision', 0, 'p_payload',
    jsonb_build_object('supplier_id', pg_temp.id('A at B'), 'currency', 'EUR', 'lines', jsonb_build_array(jsonb_build_object('description', 'Café en grains 250 g',
      'service_id', pg_temp.id('coffee B'), 'quantity', p_pieces, 'unit_price_cents', p_cents)))), 'id');
  perform pg_temp.does(2, p_name || ' sent to A', 'mark_purchase_order_sent_v1', jsonb_build_object('p_workspace_id', b, 'p_order_id', pg_temp.id(p_name || ' at A'), 'p_revision', 1, 'p_request_id', pg_temp.req()));
  perform pg_temp.does(2, p_name || ' proposed', 'propose_counterpart_v1', jsonb_build_object('p_workspace_id', b, 'p_kind', 'purchase_order', 'p_document_id', pg_temp.id(p_name || ' at A'),
    'p_partner_id', a, 'p_revision', 2, 'p_request_id', pg_temp.req()), 'id');
  perform pg_temp.does(1, k, 'accept_counterpart_v1', jsonb_build_object('p_workspace_id', a, 'p_id', pg_temp.id(p_name || ' proposed'), 'p_version', 1, 'p_request_id', pg_temp.req()), 'document_id');
  v := pg_temp.does(1, k || ' completed', 'save_customer_order_draft_v1', jsonb_build_object('p_workspace_id', a, 'p_order_id', pg_temp.id(k), 'p_expected_version', 1,
    'p_subject', pg_temp.id('B at A'), 'p_ordered_on', p_day, 'p_requested_on', null, 'p_buyer_reference', (select x.buyer_reference from public.customer_order_revisions x
      where x.order_id::text = pg_temp.id(k)), 'p_notes', '', 'p_lines',
    jsonb_set(pg_temp.bags(p_pieces, trim_scale(p_cents / 100.0)::text, 'net'), '{0,line_id}', pg_temp.order_lines(k) #> '{0,line_id}')))::jsonb;
  perform pg_temp.does(1, k || ' confirmed', 'confirm_customer_order_v1', jsonb_build_object('p_workspace_id', a, 'p_order_id', pg_temp.id(k), 'p_revision', v -> 'revision',
    'p_expected_version', v -> 'version'));
end $f$;
-- how the July coffee stands on both sides, each as its owner reads it: what A has sent less what is back, and what B reads and books of it
create function pg_temp.both_sides(p_key text) returns void language plpgsql as $f$
declare v_sent int; v_shipped int; v_way int; v_in int; v_no int;
begin
  select coalesce(sum(m.quantity - coalesce((select sum(r.quantity) from public.stock_reversals r where r.source_movement_id = m.id), 0)), 0) into v_sent
    from public.goods_deliveries d join public.goods_delivery_lines l on l.delivery_id = d.id join public.goods_delivery_movements g on g.delivery_line_id = l.id
    join public.stock_movements m on m.id = g.movement_id where d.source_id::text in (select v from known where k in ('8 bags sold', '3 bags again sold'));
  select coalesce(sum((e #>> '{shipment,lines,0,shipped}')::numeric), 0), coalesce(sum((e #>> '{shipment,lines,0,on_the_way}')::numeric), 0) into v_shipped, v_way
    from jsonb_array_elements(pg_temp.reads(2, format('select public.counterparts_v1(%L)', pg_temp.u(102)))) e where e ->> 'id' in (select v from known where k in ('8 bags proposed', '3 bags again proposed'));
  select sum(l.received_quantity), sum(l.rejected_quantity) into v_in, v_no from public.purchase_order_lines l
   where l.order_id::text in (select v from known where k in ('8 bags at A', '3 bags again at A'));
  insert into known values (p_key, format('A %s, B %s: %s on the way, %s accepted, %s refused', v_sent, v_shipped, v_way, v_in, v_no));
end $f$;
-- a bag of coffee as a line of an order or an invoice of A
create function pg_temp.bags(p_pieces int, p_price text, p_basis text) returns jsonb language sql as $f$
  select jsonb_build_array(jsonb_build_object('line_id', gen_random_uuid(), 'description', 'Café en grains 250 g', 'quantity', p_pieces::text, 'unit_price', p_price, 'basis', p_basis,
    'supply', 'goods', 'item_id', pg_temp.id('coffee A'), 'base_quantity', '1', 'unit', '{"code": "piece", "label": "pc"}'::jsonb))
$f$;
-- somebody of B takes a place in the class of a day
create function pg_temp.books(p_who text, p_day date) returns text language sql as $f$
  select pg_temp.does(2, 'place of ' || p_who || ' ' || p_day, 'session_book_for_client_v1', jsonb_build_object('p_workspace_id', pg_temp.u(102), 'p_request_id', pg_temp.req(),
    'p_session_id', pg_temp.class_on(p_day), 'p_member_id', pg_temp.id(p_who)))
$f$;
-- and comes to it
create function pg_temp.comes(p_who text, p_day date) returns text language sql as $f$
  select pg_temp.does(2, p_who || ' comes on ' || p_day, 'session_check_in_v1', jsonb_build_object('p_workspace_id', pg_temp.u(102), 'p_request_id', pg_temp.req(), 'p_booking_id', pg_temp.place_of(p_who, p_day)))
$f$;
-- at the end of a month B proposes the fee statements of both teachers; C invoices its classes, and B links that invoice to the statement and pays it
create function pg_temp.fees_of(p_month date, p_day date, p_invoice text, p_classes text, p_words text, p_cents int) returns void language plpgsql as $f$
declare b uuid := pg_temp.u(102); r record;
begin
  for r in select * from (values ('Jonas', 'C at B'), ('Gil', 'Gil at B')) x(who, supplier) loop
    perform pg_temp.does(2, 'fees of ' || r.who || ' ' || p_month, 'session_fee_statement_propose_v1', jsonb_build_object('p_workspace_id', b, 'p_supplier_id', pg_temp.id(r.supplier), 'p_day', p_day,
      'p_request_id', pg_temp.req()));
  end loop;
  perform pg_temp.bills(3, p_invoice, pg_temp.id('B at C'), p_day, jsonb_build_array(jsonb_build_object('line_id', gen_random_uuid(), 'description', p_words, 'quantity', p_classes,
    'unit_price', '85.00', 'basis', 'net', 'supply', 'general', 'base_quantity', '1', 'unit', '{"code": "piece", "label": "Std."}'::jsonb)));
  perform pg_temp.does(3, p_invoice || ' sent', 'deliver_linked_invoice_v1', jsonb_build_object('p_invoice_id', pg_temp.id(p_invoice), 'p_request_id', pg_temp.req()), 'state');
  perform pg_temp.takes_over(2, p_invoice || ' at B', p_invoice, jsonb_build_object('description', 'Souffle et mouvement', 'gross_cents', p_cents, 'net_cents', p_cents, 'tax_cents', 0, 'tax_rate_percent', 0,
    'recognition_kind', 'operating'));
  perform pg_temp.does(2, p_invoice || ' answers the statement', 'session_fee_statement_link_invoice_v1', jsonb_build_object('p_workspace_id', b, 'p_statement_id', pg_temp.statement('C at B', p_month),
    'p_purchase_id', pg_temp.id(p_invoice || ' at B'), 'p_request_id', pg_temp.req()), 'answer');
  perform pg_temp.pays(2, p_invoice || ' at B', p_cents);
  perform pg_temp.paid(3, p_invoice, p_cents, p_day);
end $f$;
-- the owner of A credits pieces of the one line of an invoice, and the goods come back to the lot they left; the note is known as p_key
create function pg_temp.credits(p_key text, p_invoice text, p_pieces int, p_reason text) returns text language sql as $f$
  select pg_temp.does(1, p_key, 'issue_invoice_credit_note_v1', jsonb_build_object('p_workspace_id', pg_temp.u(101), 'p_invoice_id', i.id, 'p_request_id', pg_temp.req(), 'p_lines',
    jsonb_build_array(jsonb_build_object('line_id', i.lines #>> '{0,commercial,line_id}', 'quantity', p_pieces::text)), 'p_reason', p_reason)
    || case when i.lines #>> '{0,commercial,supply}' = 'goods' then '{"p_goods": {"to": "origin"}}'::jsonb else '{}'::jsonb end, 'invoice_id') from public.invoices i where i.id::text = pg_temp.id(p_invoice)
$f$;
-- A invoices a linked order and sends the invoice to B, which takes it over
create function pg_temp.bills_b(p_key text, p_order text, p_day date, p_line jsonb) returns void language plpgsql as $f$
begin
  perform pg_temp.invoices_order(p_key, p_order, p_day);
  perform pg_temp.does(1, p_key || ' sent', 'deliver_linked_invoice_v1', jsonb_build_object('p_invoice_id', pg_temp.id(p_key), 'p_request_id', pg_temp.req()), 'state');
  perform pg_temp.takes_over(2, p_key || ' at B', p_key, '{"description": "Café", "tax_rate_percent": 5.5, "recoverable_tax_cents": 0, "recognition_kind": "operating"}'::jsonb || p_line);
end $f$;
-- B takes pieces of an order in, and refuses some of them
create function pg_temp.takes_in(p_name text, p_order text, p_day date, p_accepted int, p_refused int) returns text language sql as $f$
  select pg_temp.does(2, p_name, 'record_purchase_order_receipt_v1', jsonb_build_object('p_workspace_id', pg_temp.u(102), 'p_order_id', o.id, 'p_revision', o.revision, 'p_received_on', p_day,
    'p_lines', jsonb_build_array(jsonb_build_object('line_no', 1, 'quantity', p_accepted, 'rejected_quantity', p_refused, 'rejection_reason', case when p_refused > 0 then 'Sachets percés' else '' end)),
    'p_note', '', 'p_request_id', pg_temp.req()), 'receipt_id') from public.purchase_orders o where o.id::text = pg_temp.id(p_order)
$f$;
-- the three refused bags on their own order: A takes them back to send them again, sends three good ones, and B accepts them. Known as p_key:
-- how both sides stand after each step, what A counts as delivered, its invoices over the coffee, and what the third comparison finds,
-- which is the 4.19 of June and nothing else
create function pg_temp.sent_again(p_key text) returns void language plpgsql as $f$
declare a uuid := pg_temp.u(101); o uuid := pg_temp.id('8 bags sold')::uuid; m record;
begin
  select x.* into m from public.goods_deliveries d join public.goods_delivery_lines l on l.delivery_id = d.id join public.goods_delivery_movements g on g.delivery_line_id = l.id
    join public.stock_movements x on x.id = g.movement_id where d.source_id = o;
  -- A has goods returns switched off in the story; they are on for this step only
  update public.workspaces set feature_flags = feature_flags || '{"stockReturns": true}' where id = a;
  perform pg_temp.does(1, '3 bags back', 'stock_return_v1', jsonb_build_object('p_workspace_id', a, 'p_request_id', pg_temp.req(), 'p_return_id', pg_temp.req(), 'p_kind', 'customer',
    'p_lines', jsonb_build_array(jsonb_build_object('return_line_id', pg_temp.req(), 'source_movement_id', m.id, 'location', m.from_location_id, 'quantity', '3', 'again', true))));
  perform pg_temp.both_sides('again 1');
  perform pg_temp.sends('3 bags again', '8 bags sold', '2027-07-16', 3, 2);
  perform pg_temp.both_sides('again 2');
  perform pg_temp.takes_in('3 bags in again', '8 bags at A', '2027-07-16', 3, 0);
  perform pg_temp.shelves(2, '3 bags in again', 3, 'HALLE-4', 2010);
  perform pg_temp.both_sides('again 3');
  insert into known select p_key, concat_ws(E'\n', string_agg(k.v, E'\n' order by k.k), (select format('delivered %s, left %s', trim_scale(sum(g.delivered)), (select trim_scale(sum(x.quantity_left)) from public.order_goods_left(o) x))
      from public.goods_delivered(a, 'order', o) g), (select format('%s invoice over %s, %s credit notes', count(*) filter (where i.id::text = pg_temp.id('A9')),
      min(i.lines #>> '{0,commercial,quantity}') filter (where i.id::text = pg_temp.id('A9')), count(*) filter (where i.credit_of_invoice_id::text = pg_temp.id('A9'))) from public.invoices i where i.workspace_id = a),
      'compared: ' || pg_temp.line_3('2027-07-01')) from known k where k.k ~ '^again [1-3]$';
end $f$;
-- person n puts what a receipt brought on the shelf as a lot of its own; what it cost in all is entered by hand
create function pg_temp.shelves(n int, p_receipt text, p_pieces int, p_code text, p_cost int) returns text language sql as $f$
  select pg_temp.does(n, p_receipt || ' on the shelf', 'put_away_receipt_v1', jsonb_build_object('p_workspace_id', pg_temp.u(100 + n), 'p_receipt_id', pg_temp.id(p_receipt), 'p_request_id', pg_temp.req(),
    'p_allocations', jsonb_build_array(jsonb_build_object('receipt_line_id', (select id from public.purchase_order_receipt_lines where receipt_id::text = pg_temp.id(p_receipt)),
      'location_id', pg_temp.place(100 + n, 'warehouse'), 'quantity', p_pieces::text, 'lot', jsonb_build_object('code', p_code), 'cost', jsonb_build_object('state', 'known', 'total_cost_minor', p_cost)))))
$f$;
do $do$
declare a uuid := pg_temp.u(101); b uuid := pg_temp.u(102); v jsonb; r record;
begin
  -- 5: A invoices the July membership of Ana at the price of now
  perform clock.move('2027-07-05 14:00+02');
  perform pg_temp.does(1, 'A6', 'create_invoice', jsonb_build_object('p_workspace_id', a, 'p_member_id', pg_temp.u(204), 'p_period', '2027-07'));
  -- the timetable of B for two months: three classes of Jonas and three of Gil
  for r in select * from (values ('Jonas', '2027-07-06'::date), ('Gil', '2027-07-13'), ('Jonas', '2027-07-20'), ('Gil', '2027-08-10'), ('Jonas', '2027-08-17'), ('Gil', '2027-08-24')) x(k, day) loop
    perform pg_temp.does(2, 'class on ' || r.day, 'session_entry_save', jsonb_build_object('p_workspace_id', b, 'p_entry_id', null, 'p_expected_revision', null, 'p_entry',
      jsonb_build_object('service_id', pg_temp.id('class'), 'practitioner_id', pg_temp.id(r.k), 'room_id', pg_temp.id('studio'), 'weekday', extract(isodow from r.day),
        'starts_local', '18:30', 'duration_minutes', 60, 'capacity', 12, 'valid_from', r.day, 'valid_until', r.day)));
  end loop;
  perform pg_temp.books('Dora', '2027-07-06');
  perform pg_temp.books('Dora', '2027-07-13');
  perform pg_temp.books('Emil', '2027-07-13');
  -- 6: Dora comes to the class of C with the pass she bought in June
  perform clock.move('2027-07-06 18:20+02');
  perform pg_temp.comes('Dora', '2027-07-06');
  -- 7: C wants the room for five days in August; A asks 30 % ahead and C takes the invoice of the deposit over
  perform clock.move('2027-07-07 09:00+02');
  perform pg_temp.orders('rent of five days', pg_temp.id('C at A'), '2027-07-07', jsonb_build_array(jsonb_build_object('line_id', gen_random_uuid(), 'description', 'Grande salle, 9 au 13 août 2027',
    'quantity', '5', 'unit_price', '149.50', 'basis', 'net', 'supply', 'property', 'base_quantity', '1', 'unit', '{"code": "day", "label": "jour"}'::jsonb)));
  v := pg_temp.does(1, 'deposit prepared', 'prepare_order_deposit_v1', jsonb_build_object('p_workspace_id', a, 'p_order_id', pg_temp.id('rent of five days'), 'p_percent', 30, 'p_amount_minor', null,
    'p_due_on', '2027-07-20'))::jsonb;
  perform pg_temp.does(1, 'A7', 'issue_order_deposit_v1', jsonb_build_object('p_workspace_id', a, 'p_order_id', pg_temp.id('rent of five days'), 'p_draft_revision', v -> 'draft_revision',
    'p_request_id', pg_temp.req()), 'invoice_id');
  perform pg_temp.does(1, 'A7 sent', 'deliver_linked_invoice_v1', jsonb_build_object('p_invoice_id', pg_temp.id('A7'), 'p_request_id', pg_temp.req()), 'state');
  perform pg_temp.takes_over(3, 'A7 at C', 'A7', '{"description": "Acompte Grande salle", "gross_cents": 26910, "net_cents": 22425, "tax_cents": 4485, "tax_rate_percent": 20, "recoverable_tax_cents": 0, "recognition_kind": "operating"}');
  -- 8: Ana brings one of her two bags of June back; it goes to its shelf, and its half of the invoice is credited
  perform clock.move('2027-07-08 09:00+02');
  perform pg_temp.credits('A8', 'A3', 1, 'Un sachet rendu');
  -- 12: C pays the deposit
  perform clock.move('2027-07-12 09:00+02');
  perform pg_temp.pays(3, 'A7 at C', 26910);
  perform pg_temp.paid(1, 'A7', 26910, '2027-07-12');
  -- 13: B orders eight bags from A, which completes the draft and confirms it
  perform clock.move('2027-07-13 09:00+02');
  perform pg_temp.linked_order('8 bags', '2027-07-13', 8, 635);
  -- in the evening Dora uses the last place of her pass, and Emil comes too
  perform clock.move('2027-07-13 18:20+02');
  perform pg_temp.comes('Dora', '2027-07-13');
  perform pg_temp.comes('Emil', '2027-07-13');
  perform pg_temp.books('Emil', '2027-07-20');
end $do$;
do $do$
declare a uuid := pg_temp.u(101); b uuid := pg_temp.u(102); r record;
begin
  -- 14: A sends the eight bags from the lot of June and invoices them; Emil pays what he has owed since June
  perform clock.move('2027-07-14 09:00+02');
  perform pg_temp.sends('8 bags sent', '8 bags sold', '2027-07-14', 8, 2);
  perform pg_temp.both_sides('bags 1');
  perform pg_temp.bills_b('A9', '8 bags sold', '2027-07-14', '{"gross_cents": 5359, "net_cents": 5080, "tax_cents": 279}');
  perform pg_temp.paid(2, 'B2', 4000, '2027-07-14');
  -- 15: B takes five and refuses three with their reason. Of its own goods a business without VAT enters what they cost with the VAT, by
  -- hand: a cost that is typed is never changed by the bill, as the cost of June was. Ben leaves the business A
  perform clock.move('2027-07-15 09:00+02');
  perform pg_temp.takes_in('5 bags', '8 bags at A', '2027-07-15', 5, 3);
  perform pg_temp.shelves(2, '5 bags', 5, 'HALLE-2', 3349);
  perform pg_temp.both_sides('bags 2');
  perform pg_temp.says(5, 'Ben leaves', format('select public.leave_workspace(%L)::text', a));
  -- 16: the three bags are back at A, which credits them; B sets the credit note against the bill. A invoices the last month of Ben and
  -- orders coffee, which comes with its freight
  perform clock.move('2027-07-16 09:00+02');
  perform pg_temp.asked('asked: the three bags sent again on their order', $q$select pg_temp.sent_again('asked: the three bags sent again on their order')$q$);
  perform pg_temp.credits('A10', 'A9', 3, 'Sachets percés');
  perform pg_temp.does(1, 'A10 sent', 'deliver_linked_invoice_v1', jsonb_build_object('p_invoice_id', pg_temp.id('A10'), 'p_request_id', pg_temp.req()), 'state');
  perform pg_temp.does(2, 'A10 at B', 'take_over_einvoice_v1', jsonb_build_object('p_workspace_id', b, 'p_inbox_id', (select id from public.einvoice_inbox where workspace_id = b
      and invoice_number = (select number from public.invoices where id::text = pg_temp.id('A10'))), 'p_request_id', pg_temp.req(), 'p_payload', jsonb_build_object('kind', 'credit_note',
    'original_document_id', pg_temp.id('A9 at B'), 'original_reference', (select number from public.invoices where id::text = pg_temp.id('A10')), 'original_date', '2027-07-16', 'lines',
    '[{"description": "Café", "gross_cents": 2010, "net_cents": 1905, "tax_cents": 105, "tax_rate_percent": 5.5, "recoverable_tax_cents": 0, "recognition_kind": "operating"}]'::jsonb)), 'purchase_id');
  perform pg_temp.does(2, 'A10 at B set against A9', 'apply_supplier_credit_note_v1', jsonb_build_object('p_workspace_id', b, 'p_credit_id', pg_temp.id('A10 at B'), 'p_revision', 1, 'p_request_id', pg_temp.req()));
  perform pg_temp.both_sides('bags 3');
  perform pg_temp.does(1, 'A11', 'create_invoice', jsonb_build_object('p_workspace_id', a, 'p_member_id', pg_temp.u(205), 'p_period', '2027-07'));
  perform pg_temp.does(1, 'order with freight', 'save_purchase_order_v1', jsonb_build_object('p_workspace_id', a, 'p_request_id', pg_temp.req(), 'p_expected_revision', 0, 'p_payload',
    jsonb_build_object('supplier_id', pg_temp.id('roaster'), 'currency', 'EUR', 'lines', jsonb_build_array(jsonb_build_object('description', 'Café en grains 250 g',
      'service_id', pg_temp.id('coffee A'), 'quantity', 24, 'unit_price_cents', 435)))), 'id');
  perform pg_temp.does(1, 'order with freight sent', 'mark_purchase_order_sent_v1', jsonb_build_object('p_workspace_id', a, 'p_order_id', pg_temp.id('order with freight'), 'p_revision', 1, 'p_request_id', pg_temp.req()));
  -- 19: three good bags are to leave A. The first three were credited, so on their order A sends nothing more and B takes nothing more in:
  -- B orders the three again, and A sends and invoices them. Ana pays the bag she kept
  perform clock.move('2027-07-19 09:00+02');
  perform pg_temp.asked('asked: 3 bags on the same order', $q$select pg_temp.sends('asked: 3 bags on the same order', '8 bags sold', '2027-07-19', 3, 2)$q$);
  perform pg_temp.asked('asked: 3 bags in on the same order', $q$select pg_temp.takes_in('asked: 3 bags in on the same order', '8 bags at A', '2027-07-19', 3, 0)$q$);
  perform pg_temp.linked_order('3 bags again', '2027-07-19', 3, 635);
  perform pg_temp.sends('3 bags sent', '3 bags again sold', '2027-07-19', 3, 2);
  perform pg_temp.both_sides('bags 4');
  perform pg_temp.bills_b('A12', '3 bags again sold', '2027-07-19', '{"gross_cents": 2010, "net_cents": 1905, "tax_cents": 105}');
  perform pg_temp.paid(1, 'A3', 790, '2027-07-19');
  -- 20: they arrive at B; Ben pays his last month; Emil comes to the class of C
  perform clock.move('2027-07-20 09:00+02');
  perform pg_temp.takes_in('3 bags', '3 bags again at A', '2027-07-20', 3, 0);
  perform pg_temp.shelves(2, '3 bags', 3, 'HALLE-3', 2010);
  perform pg_temp.both_sides('bags 5');
  perform pg_temp.paid(1, 'A11', 13000, '2027-07-20');
  perform clock.move('2027-07-20 18:20+02');
  perform pg_temp.comes('Emil', '2027-07-20');
  -- 21: Ana orders five bags for August and pays a part ahead, which makes the invoice of a deposit by itself
  perform clock.move('2027-07-21 09:00+02');
  perform pg_temp.orders('5 bags for Ana', pg_temp.u(204)::text, '2027-07-21', pg_temp.bags(5, '7.90', 'gross'));
  perform pg_temp.does(1, 'Ana pays ahead', 'record_order_payment_v1', jsonb_build_object('p_workspace_id', a, 'p_order_id', pg_temp.id('5 bags for Ana'), 'p_amount_cents', 2000, 'p_method', 'bank_transfer',
    'p_paid_on', '2027-07-21', 'p_note', '', 'p_request_id', pg_temp.req()));
  perform pg_temp.does(1, 'money of Ana confirmed', 'respond_to_event', jsonb_build_object('p_event_id', pg_temp.id('Ana pays ahead'), 'p_accept', true));
  -- 22: the coffee of the roaster arrives with its freight, and so does the bill, which is paid in August; Fay buys a pass of B
  perform clock.move('2027-07-22 09:00+02');
  perform pg_temp.does(1, '24 bags', 'record_purchase_order_receipt_v1', jsonb_build_object('p_workspace_id', a, 'p_order_id', pg_temp.id('order with freight'), 'p_revision', 2,
    'p_received_on', '2027-07-22', 'p_lines', '[{"line_no": 1, "quantity": 24}]'::jsonb, 'p_note', '', 'p_request_id', pg_temp.req()), 'receipt_id');
  perform pg_temp.shelves(1, '24 bags', 24, 'TP-912', 11350);
  perform pg_temp.does(1, 'bill with freight', 'save_purchase_draft_v1', jsonb_build_object('p_workspace_id', a, 'p_request_id', pg_temp.req(), 'p_expected_revision', 0, 'p_payload',
    jsonb_build_object('kind', 'bill', 'supplier_id', pg_temp.id('roaster'), 'original_reference', 'TP-912', 'original_date', '2027-07-22', 'payer_kind', 'unpaid', 'lines', jsonb_build_array(
      jsonb_build_object('description', 'Café en grains 250 g', 'gross_cents', 11014, 'net_cents', 10440, 'tax_cents', 574, 'tax_rate_percent', 5.5, 'recoverable_tax_cents', 574),
      jsonb_build_object('description', 'Port', 'gross_cents', 960, 'net_cents', 910, 'tax_cents', 50, 'tax_rate_percent', 5.5, 'recoverable_tax_cents', 50)))), 'purchase_id');
  perform pg_temp.does(1, 'bill with freight joined to its order', 'link_purchase_to_order_v1', jsonb_build_object('p_workspace_id', a, 'p_purchase_id', pg_temp.id('bill with freight'),
    'p_order_id', pg_temp.id('order with freight')));
  perform pg_temp.does(1, 'bill with freight handed in', 'submit_purchase_v1', jsonb_build_object('p_workspace_id', a, 'p_purchase_id', pg_temp.id('bill with freight'), 'p_revision', 1, 'p_request_id', pg_temp.req()), 'state');
  perform pg_temp.does(1, 'bill with freight approved', 'decide_purchase_v1', jsonb_build_object('p_workspace_id', a, 'p_purchase_id', pg_temp.id('bill with freight'), 'p_revision', 1, 'p_approve', true,
    'p_reason', '', 'p_request_id', pg_temp.req()), 'state');
  perform pg_temp.does(2, 'B4', 'session_entitlement_sell_v1', jsonb_build_object('p_workspace_id', b, 'p_request_id', pg_temp.req(), 'p_holder', pg_temp.id('Fay'),
    'p_product_id', pg_temp.id('pass 4'), 'p_policy', 'credit', 'p_reason', 'pays by transfer'), 'invoice_id');
  -- 28: B pays the rest of June and the July coffee in one transfer; A sees one payment for three invoices, one of them of June
  perform clock.move('2027-07-28 09:00+02');
  perform pg_temp.pays(2, 'A5 at B', 3039);
  perform pg_temp.pays(2, 'A9 at B', 3349);
  perform pg_temp.pays(2, 'A12 at B', 2010);
  perform pg_temp.does(1, 'one transfer of B', 'record_standalone_payment_v1', jsonb_build_object('p_workspace_id', a, 'p_financial_subject_id', pg_temp.id('B at A'), 'p_amount_cents', 8398, 'p_note', '',
    'p_method', 'bank_transfer', 'p_paid_on', '2027-07-28', 'p_invoice_ids', '{' || concat_ws(',', pg_temp.id('A5'), pg_temp.id('A9'), pg_temp.id('A12')) || '}', 'p_request_id', pg_temp.req()));
  perform pg_temp.does(1, 'transfer of B confirmed', 'respond_to_event', jsonb_build_object('p_event_id', pg_temp.id('one transfer of B'), 'p_accept', true));
  perform pg_temp.does(1, 'transfer of B assigned', 'apply_payment_to_invoices', jsonb_build_object('p_workspace_id', a, 'p_payment_ledger_id',
    (select id from public.ledger_entries where event_id::text = pg_temp.id('one transfer of B')), 'p_allocations', (select jsonb_agg(jsonb_build_object('invoice_id', pg_temp.id(x.k), 'amount_cents', x.cents))
      from (values ('A5', 3039), ('A9', 3349), ('A12', 2010)) x(k, cents))));
  -- 29: A invoices Ana 75 printed pages; it was 57
  perform clock.move('2027-07-29 09:00+02');
  perform pg_temp.bills(1, 'A14', pg_temp.u(204)::text, '2027-07-29', jsonb_build_array(jsonb_build_object('line_id', gen_random_uuid(), 'description', 'Impression, pages', 'quantity', '75',
    'unit_price', '0.30', 'basis', 'gross', 'supply', 'general', 'base_quantity', '1', 'unit', '{"code": "piece", "label": "p."}'::jsonb)));
  -- 30: B proposes the fee statements of July; C invoices its two classes, and B links the invoice to the statement and pays it
  perform clock.move('2027-07-30 09:00+02');
  perform public.session_attendance_close_tick();
  perform pg_temp.fees_of('2027-07-01', '2027-07-30', 'C2', '2', 'Souffle et mouvement, 06.07. und 20.07.2027', 17000);
end $do$;
select is(pg_temp.refused('2027-07-05 12:00+02'), '', 'every step of July is accepted');

-- ------------------------------------------------------------------------------------------------------- the first days of August
-- B confirms both fee statements of a month that is over; the one of Gil makes his bill, which B approves and pays
create function pg_temp.fees_confirmed(p_month date, p_bill text, p_cents int) returns void language plpgsql as $f$
declare b uuid := pg_temp.u(102); r record;
begin
  for r in select * from (values ('Jonas', 'C at B'), ('Gil', 'Gil at B')) x(who, supplier) loop
    perform pg_temp.does(2, 'fees of ' || r.who || ' ' || p_month || ' confirmed', 'session_fee_statement_confirm_v1', jsonb_build_object('p_workspace_id', b,
      'p_statement_id', pg_temp.statement(r.supplier, p_month), 'p_revision', (select revision from public.session_fee_statements where id = pg_temp.statement(r.supplier, p_month)),
      'p_request_id', pg_temp.req()), 'answer');
  end loop;
  insert into known select p_bill, document_id::text from public.session_fee_statements where id = pg_temp.statement('Gil at B', p_month);
  perform pg_temp.does(2, p_bill || ' approved', 'decide_purchase_v1', jsonb_build_object('p_workspace_id', b, 'p_purchase_id', pg_temp.id(p_bill), 'p_revision', 1, 'p_approve', true, 'p_reason', '',
    'p_request_id', pg_temp.req()), 'state');
  perform pg_temp.pays(2, p_bill, p_cents);
end $f$;
-- each owner has a month checked, makes and chooses the accounts it names as missing, and hands the invoices to the accountant
create function pg_temp.month_checked(p_month date) returns void language plpgsql as $f$
declare w uuid; v_n int; v_role text; v_account text; v_end date := (p_month + interval '1 month - 1 day')::date;
begin
  for v_n in 1..3 loop
    w := pg_temp.u(100 + v_n);
    for v_role in select d ->> 'subject' from jsonb_array_elements(pg_temp.checks(v_n, format('first check %s %s', v_n, p_month), p_month) #> '{postings,differences}') d
        where d ->> 'block' = 'unmappedRole' order by 1 loop
      v_account := pg_temp.does(v_n, 'account ' || v_role || ' ' || v_n, 'save_book_account', jsonb_build_object('p_workspace_id', w, 'p_issuer_site_id', pg_temp.site(v_n), 'p_id', null,
        'p_code', upper(v_role), 'p_name', v_role, 'p_account_type', public.book_role_account_type(v_role), 'p_is_posting', true, 'p_origin', 'manual', 'p_expected_revision', 0), 'id');
      perform pg_temp.does(v_n, 'use of ' || v_role || ' ' || v_n, 'save_book_mapping', jsonb_build_object('p_workspace_id', w, 'p_issuer_site_id', pg_temp.site(v_n), 'p_role', v_role,
        'p_account_id', v_account, 'p_effective_from', p_month, 'p_expected_revision', 0));
    end loop;
    perform pg_temp.does(v_n, format('export %s %s', v_n, p_month), 'record_book_export_v1', jsonb_build_object('p_workspace_id', w, 'p_format_id', 'generic-journal', 'p_from', p_month, 'p_to', v_end,
      'p_sha256', repeat('b', 64), 'p_bytes', 1000, 'p_rows', 10, 'p_documents', (select count(*) from public.invoices where workspace_id = w
        and (issued_at at time zone 'Europe/Paris')::date between p_month and v_end)));
  end loop;
end $f$;
-- A files its return on paper, which closes its month; the check is asked once more, and B and C close theirs
create function pg_temp.month_closed(p_month date) returns void language plpgsql as $f$
declare v_n int; v_end date := (p_month + interval '1 month - 1 day')::date;
begin
  perform pg_temp.does(1, 'return of A ' || p_month, 'save_vat_declaration', jsonb_build_object('p_workspace_id', pg_temp.u(101), 'p_period_start', p_month, 'p_period_end', v_end));
  perform pg_temp.does(1, 'return of A filed ' || p_month, 'mark_vat_declaration_submitted', jsonb_build_object('p_declaration_id',
    (select id from public.vat_declarations where workspace_id = pg_temp.u(101) and period_start = p_month), 'p_channel', 'manual', 'p_receipt', 'CA3-' || to_char(p_month, 'YYYY-MM')));
  perform clock.move((v_end + 5 + time '09:00') at time zone 'Europe/Paris');
  for v_n in 1..3 loop
    perform pg_temp.checks(v_n, format('check %s %s', v_n, p_month), p_month);
    continue when v_n = 1;
    perform pg_temp.does(v_n, format('closed %s %s', v_n, p_month), 'close_book_period_v1', jsonb_build_object('p_workspace_id', pg_temp.u(100 + v_n), 'p_from', p_month, 'p_to', v_end));
  end loop;
end $f$;
do $do$
declare a uuid := pg_temp.u(101);
begin
  -- 1: the full membership of A costs 252.50 from now on; 2: Ana's August is invoiced at that price, and B confirms the fees of July
  perform clock.move('2027-08-01 09:00+02');
  perform pg_temp.does(1, 'new price', 'replace_fee_bands', jsonb_build_object('p_workspace_id', a, 'p_bands',
    '[{"from_pct": 0, "to_pct": 50, "fee_cents": 13000, "overage_fee_cents": 0}, {"from_pct": 50, "to_pct": 100, "fee_cents": 25250, "overage_fee_cents": 0}]'::jsonb));
  perform clock.move('2027-08-02 09:00+02');
  perform pg_temp.does(1, 'A15', 'create_invoice', jsonb_build_object('p_workspace_id', a, 'p_member_id', pg_temp.u(204), 'p_period', '2027-08'));
  perform pg_temp.asked('asked: an invoice to Ben for August', $q$select pg_temp.does(1, 'asked: an invoice to Ben for August', 'create_invoice',
    jsonb_build_object('p_workspace_id', pg_temp.u(101), 'p_member_id', pg_temp.u(205), 'p_period', '2027-08'))$q$);
  perform pg_temp.fees_confirmed('2027-07-01', 'G2', 4150);
  perform clock.move('2027-08-03 09:00+02');
  perform pg_temp.month_checked('2027-07-01');
  -- 4: Ana pays the membership of July
  perform clock.move('2027-08-04 09:00+02');
  perform pg_temp.paid(1, 'A6', 24000, '2027-08-04');
  perform pg_temp.month_closed('2027-07-01');
end $do$;
select is(pg_temp.refused('2027-07-05 12:00+02'), '', 'every step up to 5 August is accepted');
insert into as_closed select '2027-07-01', * from pg_temp.answers('2027-07-01');
insert into long_as_closed select '2027-07-01', * from pg_temp.long_answers('2027-07-01');
select pg_temp.agree('2027-07-01', 'just closed');
select is((select string_agg(v, E'\n' order by k) from known where k ~ '^bags [1-5]$'), concat_ws(E'\n', 'A 8, B 8: 8 on the way, 0 accepted, 0 refused', 'A 8, B 8: 0 on the way, 5 accepted, 3 refused',
  'A 5, B 5: 0 on the way, 5 accepted, 3 refused', 'A 8, B 8: 3 on the way, 5 accepted, 3 refused', 'A 8, B 8: 0 on the way, 8 accepted, 3 refused'),
  'the coffee between A and B: sent, three bags refused, back, sent again, arrived; both sides show the same at each step');
select matches(pg_temp.id('asked: an invoice to Ben for August'), '^ERR DKN04 ', 'who left in July is not invoiced for August');
select is(pg_temp.id('asked: the three bags sent again on their order'), concat_ws(E'\n', 'A 5, B 5: 0 on the way, 5 accepted, 3 refused', 'A 8, B 8: 3 on the way, 5 accepted, 3 refused',
  'A 8, B 8: 0 on the way, 8 accepted, 3 refused', 'delivered 8, left 0', '1 invoice over 8, 0 credit notes', 'compared: '),
  'the three bags are sent again on the order they came back from, and taken in there: 8 delivered, 8 accepted, 8 invoiced');
select matches(pg_temp.id('asked: 3 bags on the same order') || ' | ' || pg_temp.id('asked: 3 bags in on the same order'), '^ERR DKJ03 .* \| ERR DKG32 ', 'once they are credited they are not open again on either side');
select is(pg_temp.documents(1, '2027-07-01'), 'INV-2027-0006 Ana MARTIN: 200.00 + 40.00 = 240.00; INV-2027-0007 Jonas Kern Bewegung: 224.25 + 44.85 = 269.10; INV-2027-0008 Ana MARTIN: -7.49 + -0.41 = -7.90; '
  || 'INV-2027-0009 Atelier Souffle: 50.80 + 2.79 = 53.59; INV-2027-0010 Atelier Souffle: -19.05 + -1.05 = -20.10; INV-2027-0011 Ben ROUX: 108.33 + 21.67 = 130.00; '
  || 'INV-2027-0012 Atelier Souffle: 19.05 + 1.05 = 20.10; INV-2027-0013 Ana MARTIN: 18.96 + 1.04 = 20.00; INV-2027-0014 Ana MARTIN: 18.75 + 3.75 = 22.50',
  'A: the nine documents of July; the month Ben leaves in is invoiced whole, and Ana still pays the old price');
select is(pg_temp.documents(2, '2027-07-01'), 'INV-2027-0004 Fay VERT: 62.00 + 0.00 = 62.00', 'B: the pass of Fay');
select is(pg_temp.documents(3, '2027-07-01'), 'INV-2027-0002 Atelier Souffle: 170.00 + 0.00 = 170.00', 'C: two classes at B');
select is(pg_temp.turnover(1, '2027-07-01'), '20 % 551.33 + 110.27; 5.5 % 62.27 + 3.42', 'A: the turnover of July for each rate');
select is(pg_temp.filed(1, '2027-07-01'), '20 % 332.58 + 66.52; 5.5 % 62.27 + 3.42', 'A: the return of July has the services and deposits that were paid and the goods that were delivered');
select is(pg_temp.filed(1, m, 'input'), v, words) from (values ('2027-06-01'::date, '5.5 % 170.00 + 9.35', 'A: the return of June deducts the VAT of the coffee it bought'),
  ('2027-07-01', '5.5 % 113.50 + 6.24', 'A: the return of July deducts the VAT of coffee and freight, delivered in July and not yet paid')) x(m, v, words);
select is(pg_temp.still_open(1, '2027-07-01'), 'customers: Ana MARTIN 262.50; suppliers: Torréfaction du Port 119.74', 'A: who still owes what; one transfer of B paid three invoices, one of them of June');
select is(pg_temp.still_open(2, '2027-07-01'), 'customers: Fay VERT 62.00; suppliers: nothing', 'B: Emil paid the rest of June, Fay is open as long as nobody found her transfer');
select is(pg_temp.still_open(3, '2027-07-01'), 'customers: nothing; suppliers: nothing', 'C: nothing is open');
select is(pg_temp.money(1, '2027-07-01'), 'in 510.98, out 0.00, fees 0.00', 'A: the money of July');
select is(pg_temp.money(2, '2027-07-01'), 'in 40.00, out 295.48, fees 0.00', 'B: the money of July as it was known when the month was closed');
select is(pg_temp.money(3, '2027-07-01'), 'in 170.00, out 269.10, fees 0.00', 'C: the money of July');
select is(pg_temp.stock(1, '2027-07-01'), '9 at 4.10, 20 at 4.25, 24 at 4.73 = 235.40', 'A: the coffee that came back lies in the lot it left, and the new lot carries its freight');
select is(pg_temp.stock(2, '2027-07-01', 2), '5 at 6.70, 3 at 6.70 = 53.59', 'B: the new coffee at what it cost with its VAT');
select is(pg_temp.fees(2, '2027-07-01'), 'Gil Serra confirmed: 41.50, generated; Jonas Kern Bewegung confirmed: 170.00, invoice', 'B: the fee statements of July');
select is(pg_temp.passes(), 'Dora 0, Emil 6, Fay 4', 'B: the pass of Dora, bought in June, is used up in July; the one of Emil goes on');
select is((select string_agg(k || ' ' || (v::jsonb ->> 'state'), ', ' order by k) from known where k ~ '^check [1-3] 2027-07'), 'check 1 2027-07-01 clean, check 2 2027-07-01 clean, check 3 2027-07-01 clean',
  'the check of each business finds no difference in July');
select is((select string_agg(format('%s %s to %s', n, p.period_from, p.period_to), '; ' order by n) from generate_series(1, 3) n
  join public.book_periods p on p.workspace_id = pg_temp.u(100 + n) and p.reopened_at is null and p.period_from = '2027-07-01'),
  '1 2027-07-01 to 2027-07-31; 2 2027-07-01 to 2027-07-31; 3 2027-07-01 to 2027-07-31', 'July is closed in all three');

-- --------------------------------------------------------------------------------------------------- after the close, and August
do $do$
declare a uuid := pg_temp.u(101); b uuid := pg_temp.u(102);
begin
  -- 6: Ana had 57 pages printed and not 75. July is closed and its return filed: A cancels the invoice by a credit note of today and issues
  -- the right one. B finds a transfer of Fay of 30 July: the closed month takes no payment, so B opens it again with the reason, enters the
  -- payment on its day, hands the books of July to the accountant once more and closes the month
  perform clock.move('2027-08-06 09:00+02');
  perform pg_temp.credits('A16', 'A14', 75, '57 pages au lieu de 75');
  perform pg_temp.bills(1, 'A17', pg_temp.u(204)::text, '2027-08-06', jsonb_build_array(jsonb_build_object('line_id', gen_random_uuid(), 'description', 'Impression, pages', 'quantity', '57',
    'unit_price', '0.30', 'basis', 'gross', 'supply', 'general', 'base_quantity', '1', 'unit', '{"code": "piece", "label": "p."}'::jsonb)));
  perform pg_temp.asked('payment of B4 on 2027-07-30', $q$select pg_temp.paid(2, 'B4', 6200, '2027-07-30')$q$);
  insert into known select 'asked: money of 30 July', v from known where k = 'payment of B4 on 2027-07-30';
  perform pg_temp.does(2, 'July opened again', 'reopen_book_period_v1', jsonb_build_object('p_workspace_id', b, 'p_period_id', (select id from public.book_periods where workspace_id = b
    and period_from = '2027-07-01'), 'p_reason', 'Virement de Fay Vert du 30 juillet oublié'));
  perform pg_temp.paid(2, 'B4', 6200, '2027-07-30');
  perform pg_temp.checks(2, 'check after the correction', '2027-07-01');
  perform pg_temp.does(2, 'July exported again', 'record_book_export_v1', jsonb_build_object('p_workspace_id', b, 'p_format_id', 'generic-journal', 'p_from', '2027-07-01', 'p_to', '2027-07-31',
    'p_sha256', repeat('c', 64), 'p_bytes', 1100, 'p_rows', 11, 'p_documents', (select count(*) from public.invoices where workspace_id = b
      and (issued_at at time zone 'Europe/Paris')::date between '2027-07-01' and '2027-07-31')));
  perform pg_temp.does(2, 'July closed again', 'close_book_period_v1', jsonb_build_object('p_workspace_id', b, 'p_from', '2027-07-01', 'p_to', '2027-07-31'));
end $do$;
select matches(pg_temp.id('asked: money of 30 July'), '^ERR DKB08 ', 'a payment dated in the closed July is refused');
select is((select string_agg(case when p.reopened_at is null then 'closed' else 'opened again: ' || p.reopen_reason end, '; ' order by p.closed_at) from public.book_periods p
  where p.workspace_id = pg_temp.u(102) and p.period_from = '2027-07-01'), 'opened again: Virement de Fay Vert du 30 juillet oublié; closed', 'B: July was opened again with its reason, and is closed');
select is((select string_agg(k || ' ' || (d ->> 'reason'), ', ' order by k collate "C") from jsonb_each(pg_temp.id('check after the correction')::jsonb) e(k, v)
  cross join lateral jsonb_array_elements(case when jsonb_typeof(v) = 'object' and jsonb_typeof(v -> 'differences') = 'array' then v -> 'differences' else '[]' end) d),
  'exports changed_after_export', 'B: after the correction the check says one thing: the books of July changed after their export, so they are exported again');
select is(pg_temp.changed('2027-07-01'), '2 money: in 40.00, out 295.48, fees 0.00, now in 102.00, out 295.48, fees 0.00' || E'\n' || '2 open: customers: Fay VERT 62.00; suppliers: nothing, now customers: nothing; suppliers: nothing',
  'the corrections change two answers for July, the money of B and what Fay owed on the 31st: the statement of a day agrees with its journal');
select is((select string_agg(n.question, ', ' order by n.question collate "C") from pg_temp.long_answers('2027-07-01') n join long_as_closed c using (business, question) where c.month = '2027-07-01' and c.answer is distinct from n.answer),
  'journal, return, statement of Fay VERT', 'and of the long answers the journal, the return and the statement of Fay, in B alone');
-- July was closed a second time in B: from here on it is what stood at that close that must not change
delete from as_closed where month = '2027-07-01' and business = 2;
insert into as_closed select '2027-07-01', * from pg_temp.answers('2027-07-01') where business = 2;
delete from long_as_closed where month = '2027-07-01' and business = 2;
insert into long_as_closed select '2027-07-01', * from pg_temp.long_answers('2027-07-01') where business = 2;
select pg_temp.agree('2027-07-01', 'after its correction');

do $do$
declare a uuid := pg_temp.u(101); b uuid := pg_temp.u(102);
begin
  -- 10: Ana fetches the five bags she paid a part of in July, and A invoices what is left; Emil and Fay come to the class of Gil
  perform clock.move('2027-08-10 09:00+02');
  perform pg_temp.sends('bags to Ana', '5 bags for Ana', '2027-08-10', 5, 1);
  perform pg_temp.invoices_order('A19', '5 bags for Ana', '2027-08-10');
  perform pg_temp.books('Emil', '2027-08-10');
  perform pg_temp.books('Fay', '2027-08-10');
  perform clock.move('2027-08-10 18:20+02');
  perform pg_temp.comes('Emil', '2027-08-10');
  perform pg_temp.comes('Fay', '2027-08-10');
  -- 12: Ana pays the pages, and A the coffee and the freight of July. The freight was not on the order, so the bill was held: A releases it
  perform clock.move('2027-08-12 09:00+02');
  perform pg_temp.paid(1, 'A17', 1710, '2027-08-12');
  perform pg_temp.asked('bill with freight paid', $q$select pg_temp.pays(1, 'bill with freight', 11974)$q$);
  insert into known select 'asked: the bill before its release', v from known where k = 'bill with freight paid';
  perform pg_temp.does(1, 'bill released', 'release_purchase_hold_v1', jsonb_build_object('p_workspace_id', a, 'p_obligation_id', o.id, 'p_revision', o.revision,
    'p_reason', 'Port convenu par téléphone', 'p_request_id', pg_temp.req())) from public.purchase_obligations o where o.purchase_id::text = pg_temp.id('bill with freight');
  perform pg_temp.pays(1, 'bill with freight', 11974);
  -- 14: the rent of C is over; A invoices it less the deposit, C takes the invoice over and pays it on the 16th
  perform clock.move('2027-08-14 09:00+02');
  perform pg_temp.invoices_order('A18', 'rent of five days', '2027-08-13');
  perform pg_temp.does(1, 'A18 sent', 'deliver_linked_invoice_v1', jsonb_build_object('p_invoice_id', pg_temp.id('A18'), 'p_request_id', pg_temp.req()), 'state');
  perform pg_temp.takes_over(3, 'A18 at C', 'A18', '{"description": "Grande salle", "gross_cents": 62790, "net_cents": 52325, "tax_cents": 10465, "tax_rate_percent": 20, "recoverable_tax_cents": 0, "recognition_kind": "operating"}');
  perform clock.move('2027-08-16 09:00+02');
  perform pg_temp.pays(3, 'A18 at C', 62790);
  perform pg_temp.paid(1, 'A18', 62790, '2027-08-16');
  -- 17: Emil and Fay come to the class of C; 20: Ana pays August
  perform pg_temp.books('Emil', '2027-08-17');
  perform pg_temp.books('Fay', '2027-08-17');
  perform clock.move('2027-08-17 18:20+02');
  perform pg_temp.comes('Emil', '2027-08-17');
  perform pg_temp.comes('Fay', '2027-08-17');
  perform clock.move('2027-08-20 09:00+02');
  perform pg_temp.paid(1, 'A15', 25250, '2027-08-20');
  -- 23: Dora, whose pass is used up, buys one place and pays it; 24: she and Fay come to the class of Gil
  perform clock.move('2027-08-23 09:00+02');
  perform pg_temp.does(2, 'B5', 'session_entitlement_sell_v1', jsonb_build_object('p_workspace_id', b, 'p_request_id', pg_temp.req(), 'p_holder', pg_temp.id('Dora'),
    'p_product_id', pg_temp.id('one place'), 'p_policy', 'credit', 'p_reason', 'pays by transfer'), 'invoice_id');
  perform pg_temp.paid(2, 'B5', 1800, '2027-08-23');
  perform pg_temp.books('Dora', '2027-08-24');
  perform pg_temp.books('Fay', '2027-08-24');
  perform clock.move('2027-08-24 18:20+02');
  perform pg_temp.comes('Dora', '2027-08-24');
  perform pg_temp.comes('Fay', '2027-08-24');
  -- 31: the fee statements of August; B adds his fares to the one of Gil. 1 September: both confirmed, G3 paid
  perform clock.move('2027-08-31 09:00+02');
  perform public.session_attendance_close_tick();
  perform pg_temp.fees_of('2027-08-01', '2027-08-31', 'C3', '1', 'Souffle et mouvement, 17.08.2027', 8500);
  perform pg_temp.does(2, 'fares of Gil', 'session_fee_statement_line_v1', jsonb_build_object('p_workspace_id', b, 'p_statement_id', pg_temp.statement('Gil at B', '2027-08-01'),
    'p_revision', (select revision from public.session_fee_statements where id = pg_temp.statement('Gil at B', '2027-08-01')), 'p_request_id', pg_temp.req(),
    'p_line', '{"kind": "adjustment", "label": "Trajets", "amount_minor": 735}'::jsonb));
  perform clock.move('2027-09-01 09:00+02');
  perform pg_temp.fees_confirmed('2027-08-01', 'G3', 9035);
  -- 3 to 5 September: checks, the return of A, August closed
  perform clock.move('2027-09-03 09:00+02');
  perform pg_temp.month_checked('2027-08-01');
  perform clock.move('2027-09-04 09:00+02');
  perform pg_temp.month_closed('2027-08-01');
end $do$;
select is(pg_temp.refused('2027-07-05 12:00+02'), '', 'every step up to 5 September is accepted');
select matches(pg_temp.id('asked: the bill before its release'), '^ERR DKX10 ', 'A: a bill above its order is paid only after somebody released it');
select is(pg_temp.documents(1, '2027-08-01'), 'INV-2027-0015 Ana MARTIN: 210.42 + 42.08 = 252.50; INV-2027-0016 Ana MARTIN: -18.75 + -3.75 = -22.50; INV-2027-0017 Ana MARTIN: 14.25 + 2.85 = 17.10; '
  || 'INV-2027-0018 Ana MARTIN: 18.48 + 1.02 = 19.50; INV-2027-0019 Jonas Kern Bewegung: 523.25 + 104.65 = 627.90',
  'A: the five documents of August, with the new price, the cancelled invoice, and both deposits taken off');
select is(pg_temp.documents(2, '2027-08-01'), 'INV-2027-0005 Dora BLANC: 18.00 + 0.00 = 18.00', 'B: one place for Dora');
select is(pg_temp.documents(3, '2027-08-01'), 'INV-2027-0003 Atelier Souffle: 85.00 + 0.00 = 85.00', 'C: one class at B');
select is(pg_temp.turnover(1, '2027-08-01'), '20 % 729.17 + 145.83; 5.5 % 18.48 + 1.02', 'A: the turnover of August for each rate');
select is(pg_temp.filed(1, '2027-08-01'), '20 % 947.92 + 189.58; 5.5 % 18.48 + 1.02', 'A: the return of August has what was paid in August, and neither the cancelled invoice nor its credit note');
select is(pg_temp.filed(1, '2027-08-01', 'input'), 'none', 'A: the coffee and the freight paid in August were deducted in July');
select is(pg_temp.still_open(1, '2027-08-01'), 'customers: Ana MARTIN 19.50; suppliers: nothing', 'A: Ana owes the rest of her five bags');
select is(pg_temp.still_open(2, '2027-08-01'), 'customers: nothing; suppliers: nothing', 'B: nothing is open');
select is(pg_temp.still_open(3, '2027-08-01'), 'customers: nothing; suppliers: nothing', 'C: nothing is open');
select is(pg_temp.money(1, '2027-08-01'), 'in 1137.50, out 119.74, fees 0.00', 'A: the money of August');
select is(pg_temp.money(2, '2027-08-01'), 'in 18.00, out 126.50, fees 0.00', 'B: the money of August');
select is(pg_temp.money(3, '2027-08-01'), 'in 85.00, out 627.90, fees 0.00', 'C: the money of August');
select is(pg_temp.stock(1, '2027-08-01'), '4 at 4.10, 20 at 4.25, 24 at 4.73 = 214.90', 'A: the five bags of Ana left the opening lot');
select is(pg_temp.stock(2, '2027-08-01', 2), '5 at 6.70, 3 at 6.70 = 53.59', 'B: the stock of July has not moved');
select is(pg_temp.fees(2, '2027-08-01'), 'Gil Serra confirmed: 90.35, generated; Jonas Kern Bewegung confirmed: 85.00, invoice', 'B: the fee statements of August, with the fares of Gil');
select is(pg_temp.passes(), 'Dora 0, Emil 4, Fay 1', 'B: the pass of Emil, bought in June, was used in three months');
select is((select string_agg(k || ' ' || (v::jsonb ->> 'state'), ', ' order by k) from known where k ~ '^check [1-3] 2027-08'), 'check 1 2027-08-01 clean, check 2 2027-08-01 clean, check 3 2027-08-01 clean',
  'the check of each business finds no difference in August');
select is((select string_agg(format('%s %s to %s', n, p.period_from, p.period_to), '; ' order by n, p.period_from) from generate_series(1, 3) n
  join public.book_periods p on p.workspace_id = pg_temp.u(100 + n) and p.reopened_at is null), (select string_agg(format('%s %s to %s', n, m::date, (m + interval '1 month - 1 day')::date), '; ' order by n, m)
    from generate_series(1, 3) n, generate_series('2027-06-01'::timestamp, '2027-08-01', '1 month') m), 'the three months are closed in all three');
select is(pg_temp.changed(m), '', format('every answer for %s reads as it did when the month was closed', to_char(m, 'YYYY-MM'))) from (values ('2027-06-01'::date), ('2027-07-01')) x(m);

-- --------------------------------------------------------------------------- what the eight comparisons find, and the three months once more
-- one fault for each, as a real error would leave it, written into the tables with their triggers off and undone; all eight are asked again
-- below, so what a fault left behind would show there
insert into as_closed select '2027-08-01', * from pg_temp.answers('2027-08-01');
insert into long_as_closed select '2027-08-01', * from pg_temp.long_answers('2027-08-01');
set constraints all immediate;
-- only the guard that refuses to hand out more of a payment than it brought is switched off; the statement reads the matches by their history
select is(pg_temp.with_fault(1, '2027-08-01', $q$insert into public.invoice_matches overriding system value select (jsonb_populate_record(x, jsonb_build_object('id', gen_random_uuid(), 'invoice_id', pg_temp.id('A19'),
  'paid_cents', 1950, 'credit_ledger_id', null, 'event_id', null, 'matched_at', clock.now()))).* from public.invoice_matches x where x.invoice_id::text = pg_temp.id('A15');
    do $x$ begin execute (select string_agg(format('alter table public.invoice_match_payments disable trigger %I', tgname), '; ') from pg_trigger where tgrelid = 'public.invoice_match_payments'::regclass
      and tgfoid = 'public.guard_payment_allocation_sum()'::regprocedure); end $x$;
    insert into public.invoice_match_payments overriding system value select (jsonb_populate_record(x, jsonb_build_object('id', gen_random_uuid(), 'invoice_id', pg_temp.id('A19'), 'amount_cents', 1950, 'matched_at',
      clock.now()))).* from public.invoice_match_payments x where x.invoice_id::text = pg_temp.id('A15')$q$),
  'A, Ana MARTIN on 2027-09-05: statement 0.00, invoices less payments 19.50; ', 'comparison 1 finds a payment matched twice');
select is(pg_temp.with_fault(2, '2027-08-01', $q$alter table public.invoices disable trigger user;
    update public.invoices set vat_totals = jsonb_set(vat_totals, '{0,percent}', '20') where id::text = pg_temp.id('A19')$q$),
  'A 2027-08, due at 20 % S: documents 966.40, return 947.92; A 2027-08, VAT due at 20 % S: documents 190.60, return 189.58; A 2027-08, due at 5.5 % S: documents 0.00, return 18.48; '
    || 'A 2027-08, VAT due at 5.5 % S: documents 0.00, return 1.02; ', 'comparison 2 finds an invoice whose VAT stands at another rate than it was posted');
select is(pg_temp.with_fault(3, '2027-08-01', $q$alter table public.stock_movements disable trigger user;
    insert into public.stock_movements overriding system value select (jsonb_populate_record(x, jsonb_build_object('id', gen_random_uuid(), 'request_id', gen_random_uuid(), 'quantity', 2))).* from public.stock_movements x
      where x.id = (select g.movement_id from public.goods_delivery_movements g join public.goods_delivery_lines l on l.id = g.delivery_line_id join public.goods_deliveries d on d.id = l.delivery_id
        where d.source_id::text = pg_temp.id('5 bags for Ana'))$q$),
  'A 2027-08: 46 pieces by the movements, 48 by what was received and delivered; ', 'comparison 3 finds a movement of goods without its delivery');
select is(pg_temp.with_fault(4, '2027-08-01', $q$alter table public.purchase_lines disable trigger user;
    alter table public.purchase_documents disable trigger user;
    update public.purchase_lines set gross_cents = gross_cents - 1, net_cents = net_cents - 1 where purchase_id::text = pg_temp.id('A18 at C')$q$),
  'C owes A on 2027-08-31: its bills -0.01, the statement of the other 0.00; INV-2027-0019 of A to C: invoice 627.90, bill 627.89; ', 'comparison 4 finds the bill of the buyer one cent off');
-- the same class in two statements cannot be tried: the table itself refuses it
select is(pg_temp.with_fault(5, '2027-07-01', $q$alter table public.purchase_documents disable trigger user;
    alter table public.purchase_lines disable trigger user;
    insert into public.purchase_documents overriding system value select (jsonb_populate_record(x, jsonb_build_object('id', pg_temp.u(999), 'original_reference', 'twice'))).* from public.purchase_documents x
      where x.id::text = pg_temp.id('G2');
    insert into public.purchase_lines overriding system value select (jsonb_populate_record(x, jsonb_build_object('id', gen_random_uuid(), 'purchase_id', pg_temp.u(999)))).* from public.purchase_lines x
      where x.purchase_id::text = pg_temp.id('G2')$q$),
  'all fees of Gil Serra: statements 173.35, bills 214.85; ', 'comparison 5 finds a second bill for the fees of one month');
-- a payment matched without an entry cannot be tried either, its column must not be empty; money the provider took can lose its entry
select is(pg_temp.with_fault(6, '2027-08-01', $q$alter table public.payment_intents disable trigger user;
    update public.payment_intents set ledger_entry_id = null where workspace_id = pg_temp.u(101)$q$),
  'A: captured_payment_uncredited, mollie intent PAY-2027-0001 captured 13000 for 2027-06, no ledger credit is associated with it; ', 'comparison 6 finds an online payment without its entry in the account');
select matches(pg_temp.with_fault(7, '2027-06-01', $q$alter table public.invoices disable trigger user;
    insert into public.invoices overriding system value select (jsonb_populate_record(x, jsonb_build_object('id', gen_random_uuid(), 'number', 'INV-2027-0099', 'issued_at', '2027-06-20 10:00+02'))).* from public.invoices x
      where x.id::text = pg_temp.id('A17')$q$),
  'now .*INV-2027-0099 Ana MARTIN: 14\.25 \+ 2\.85 = 17\.10', 'comparison 7 finds a document dated into the closed month afterwards');
select is(pg_temp.with_fault(8, '2027-08-01', $q$create policy opened on public.invoices for select to authenticated using (true)$q$),
  'the owner of A reads 8 rows of others in invoices; the owner of B reads 22 rows of others in invoices; the owner of C reads 24 rows of others in invoices; '
    || 'a customer of A reads 17 rows of others in invoices; the staff of A reads 27 rows of others in invoices; ', 'comparison 8 finds a policy that opens the invoices to everybody signed in');

select pg_temp.agree('2027-08-01', 'just closed');
select pg_temp.agree('2027-06-01', 'read again later');
select pg_temp.agree('2027-07-01', 'read again later');

-- what the money of Fay shows: the closed month had to be opened for it, and the journal of July has it
select is((select pg_temp.eur(coalesce(sum(cents), 0)) from pg_temp.journal(2, '2027-07-01', '2027-07-31') where role = 'bank' and kind = 'receipt'), '102.00', 'B: the journal of July has all the money that came in July');

-- ------------------------------------------------------------------------------------------- a sale followed from every end
-- After the three months each owner reads, signed in, the rows of the documents below with the columns open to him. Two rows are linked when
-- one names the other. From each end of a sale (the place or the hour that was booked, the invoice, the bill at the partner, the money on
-- each side) the same kinds of documents must be reached. A class and a lot belong to many sales: they are reached and not gone through.
-- Where it ends on purpose: what a freelancer sells to people of his own in a room he rents is not in the app (#5166), so the trace of the
-- room ends at his payment for it.
create temp table trace_rows (reader int, tab text, id text, txt text, hub boolean);
create temp table trace_links (a text, b text);
-- reads everything anew, each business through its owner
create function pg_temp.trace_read() returns void language plpgsql as $f$
declare t text; n int; cols text;
begin
  truncate trace_rows, trace_links;
  foreach t in array array['reservations', 'reservation_charges', 'session_bookings', 'session_entitlement_uses', 'session_entitlements', 'sessions', 'session_fee_lines', 'session_fee_statements',
      'customer_orders', 'customer_order_invoicings', 'customer_quote_deposits', 'goods_deliveries', 'goods_delivery_lines', 'goods_delivery_movements', 'stock_movements', 'stock_lots',
      'invoices', 'invoice_matches', 'invoice_match_payments', 'ledger_entries', 'payment_intents', 'einvoice_inbox', 'purchase_orders', 'purchase_order_lines', 'purchase_order_receipts',
      'purchase_order_receipt_lines', 'purchase_sources', 'purchase_documents', 'purchase_obligations', 'purchase_settlement_allocations', 'outgoing_payments'] loop
    select string_agg(quote_ident(x.attname), ', ') into cols from pg_attribute x where x.attrelid = ('public.' || t)::regclass and x.attnum > 0 and not x.attisdropped
      and has_column_privilege('authenticated', x.attrelid, x.attnum, 'select');
    continue when cols is null;
    for n in 1..3 loop
      insert into trace_rows select n, t, coalesce(e ->> 'id', md5(e::text)), e::text, t in ('sessions', 'stock_lots')
        from jsonb_array_elements(coalesce(pg_temp.reads(n, format('select jsonb_agg(to_jsonb(x)) from (select %s from public.%I) x', cols, t)), '[]')) e;
    end loop;
  end loop;
  insert into trace_links select a.id, b.id from trace_rows a join trace_rows b on a.id <> b.id and position(b.id in a.txt) > 0;
  insert into trace_links select b, a from trace_links;
end $f$;
-- the rows reached from one of them
create function pg_temp.trace_from(p_start text) returns setof trace_rows language sql stable as $f$
  with recursive r(id) as (select p_start union select l.b from r join trace_rows x on x.id = r.id and (not x.hub or x.id = p_start) join trace_links l on l.a = r.id)
  select x.* from r join trace_rows x on x.id = r.id
$f$;
-- the kinds of documents reached, for each business
create function pg_temp.trace(p_start text) returns text language sql stable as $f$
  select coalesce(string_agg(pg_temp.letter(reader) || ': ' || tabs, '; ' order by reader), 'nothing') from (select reader, string_agg(distinct tab collate "C", ', ' order by tab collate "C") as tabs
    from pg_temp.trace_from(p_start) group by reader) x
$f$;
-- the customers of A and B that the reached rows name
create function pg_temp.trace_customers(p_start text) returns text language sql stable as $f$
  select string_agg(c.who, ', ' order by c.who collate "C") from (values ('Ana', pg_temp.u(204)::text), ('Ben', pg_temp.u(205)::text), ('C at A', pg_temp.id('C at A')), ('B at A', pg_temp.id('B at A')),
      ('Dora', pg_temp.id('Dora')), ('Emil', pg_temp.id('Emil')), ('Fay', pg_temp.id('Fay'))) c(who, id) where exists (select 1 from pg_temp.trace_from(p_start) x where position(c.id in x.txt) > 0)
$f$;
-- the money that came in for an invoice, and the money that left for a bill
create function pg_temp.money_in(p_invoice text) returns text language sql stable as $f$
  select m.payment_ledger_id::text from public.invoice_matches m where m.invoice_id::text = pg_temp.id(p_invoice) order by m.matched_at limit 1
$f$;
create function pg_temp.money_out(p_bill text) returns text language sql stable as $f$
  select s.payment_id::text from public.purchase_settlement_allocations s join public.purchase_obligations o on o.id = s.obligation_id where o.purchase_id::text = pg_temp.id(p_bill) and s.payment_id is not null
   order by s.payment_id limit 1
$f$;
-- each sale with its ends
create temp table trace_ends (sale text, ending text, id text);
insert into trace_ends values
  ('place', 'the place of Dora on 15 June', pg_temp.place_of('Dora', '2027-06-15')::text), ('place', 'its invoice', pg_temp.id('B1')), ('place', 'the money at B', pg_temp.money_in('B1')),
  ('room', 'an hour C had the room', (select c.reservation_id::text from public.reservation_charges c where c.workspace_id = pg_temp.u(101) order by c.created_datetime limit 1)),
  ('room', 'the invoice of A', pg_temp.id('A4')), ('room', 'the bill at C', pg_temp.id('A4 at C')), ('room', 'the money at A', pg_temp.money_in('A4')), ('room', 'the money at C', pg_temp.money_out('A4 at C')),
  ('rent', 'the order of A', pg_temp.id('rent of five days')), ('rent', 'the deposit', pg_temp.id('A7')), ('rent', 'the invoice of A', pg_temp.id('A18')), ('rent', 'the bill at C', pg_temp.id('A18 at C')),
  ('rent', 'the money at A', pg_temp.money_in('A18')), ('rent', 'the money at C', pg_temp.money_out('A18 at C')),
  ('class', 'the fee of B for 15 June', (select l.id::text from public.session_fee_lines l where l.session_id = pg_temp.class_on('2027-06-15'))), ('class', 'the invoice of C', pg_temp.id('C1')),
  ('class', 'the bill at B', pg_temp.id('C1 at B')), ('class', 'the money at C', pg_temp.money_in('C1')), ('class', 'the money at B', pg_temp.money_out('C1 at B')),
  ('coffee', 'the order of B', pg_temp.id('order at A')), ('coffee', 'the invoice of A', pg_temp.id('A5')), ('coffee', 'the bill at B', pg_temp.id('A5 at B')), ('coffee', 'the money at A', pg_temp.money_in('A5')),
  ('coffee', 'the money at B', pg_temp.money_out('A5 at B')),
  ('online', 'the membership of Ben', pg_temp.id('A2')), ('online', 'the money at A', pg_temp.money_in('A2'));
-- what is reached from every end of a sale: one text when all ends say the same, otherwise each text with its ends
create function pg_temp.trace_sale(p_sale text) returns text language sql stable as $f$
  select case when count(*) = 1 then min(t) else string_agg(ends || ' -> ' || t, E'\n' order by ends) end
    from (select t, string_agg(ending, ', ' order by ending) as ends from (select ending, case when id is null then 'no such document' else pg_temp.trace(id) end as t from trace_ends where sale = p_sale) x group by t) y
$f$;
select pg_temp.trace_read();
select is(pg_temp.trace_sale(x.sale), x.reached, x.words) from (values
  (1, 'place', 'B: invoice_match_payments, invoice_matches, invoices, ledger_entries, session_bookings, session_entitlement_uses, session_entitlements, sessions',
    'B: a place in a class leads to the pass, its invoice and the money, and back'),
  (2, 'room', 'A: invoice_match_payments, invoice_matches, invoices, ledger_entries, reservation_charges, reservations; '
    || 'C: einvoice_inbox, outgoing_payments, purchase_documents, purchase_obligations, purchase_settlement_allocations, purchase_sources',
    'A and C: an hour in the room leads to the invoice, the bill and the money on both sides, from each of them'),
  (3, 'rent', 'A: customer_order_invoicings, customer_orders, customer_quote_deposits, invoice_match_payments, invoice_matches, invoices, ledger_entries; '
    || 'C: einvoice_inbox, outgoing_payments, purchase_documents, purchase_obligations, purchase_settlement_allocations, purchase_sources',
    'A and C: a rent that was ordered leads to its deposit, its invoice, the bills and the money on both sides'),
  (4, 'class', 'B: einvoice_inbox, outgoing_payments, purchase_documents, purchase_obligations, purchase_settlement_allocations, purchase_sources, session_fee_lines, session_fee_statements, sessions; '
    || 'C: invoice_match_payments, invoice_matches, invoices, ledger_entries', 'B and C: the class C taught leads to its fee, the invoice of C and the money on both sides'),
  (5, 'coffee', 'A: customer_order_invoicings, customer_orders, goods_deliveries, goods_delivery_lines, goods_delivery_movements, invoice_match_payments, invoice_matches, invoices, ledger_entries, stock_lots, stock_movements; '
    || 'B: einvoice_inbox, outgoing_payments, purchase_documents, purchase_obligations, purchase_order_lines, purchase_order_receipt_lines, purchase_order_receipts, purchase_orders, '
    || 'purchase_settlement_allocations, purchase_sources', 'A and B: coffee leads from the order to what left and what arrived, the invoice and the money'),
  (6, 'online', 'A: invoice_match_payments, invoice_matches, invoices, ledger_entries, payment_intents', 'A: an invoice paid online leads to the payment at the provider, and back'))
  x(n, sale, reached, words) order by x.n;
select is((select string_agg(sale || ' ' || who, ', ' order by sale collate "C") from (select sale, coalesce(string_agg(distinct pg_temp.trace_customers(id), ' / '), 'nobody') as who from trace_ends group by sale) x),
  'class nobody, coffee B at A, online Ben, place Dora, rent C at A, room C at A', 'no sale leads to another customer');

-- on the shelf of B the way back goes through the trace of the goods, which names the papers by their ids
select is((select string_agg(x.what, ', ' order by x.n) from (values (1, 'order', pg_temp.id('order at A')), (2, 'bill', pg_temp.id('A5 at B')), (3, 'payment', pg_temp.money_out('A5 at B'))) x(n, what, id)
  where position(x.id in pg_temp.reads(2, format('select public.stock_goods_trace_v1(%L, p_lot_id => %L)', pg_temp.u(102), pg_temp.lot(102, 1)))::text) > 0), 'order, bill, payment',
  'B: the coffee on its shelf leads to the order, the bill and the payment');

-- what person n reads anywhere that matches these words: table by table, and from the functions in which one business reads of another
create function pg_temp.tells(n int, p_words text) returns text language plpgsql as $f$
declare r record; v text := ''; hit text; q text;
  -- an id is random and can hold the figures of an amount between its dashes: it is taken out before the words are looked for
  an_id constant text := '[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}';
begin
  for r in
    select t.relname::text as name, format('select jsonb_agg(to_jsonb(x)) from (select %s from public.%I) x', string_agg(quote_ident(x.attname), ', '), t.relname) as q
      from pg_class t join pg_attribute x on x.attrelid = t.oid and x.attnum > 0 and not x.attisdropped and has_column_privilege('authenticated', t.oid, x.attnum, 'select')
      -- the tax rules of the world: the same for everybody, and full of numbers
      where t.relnamespace = 'public'::regnamespace and t.relkind in ('r', 'p', 'v') and t.relname <> 'tax_reference' group by t.oid, t.relname
    union all select f, format('select to_jsonb(array_agg(x)) from public.%I(%L) x', f, pg_temp.u(100 + n)) from unnest(array['counterparts_v1', 'invoice_link_deliveries_v1']) f
    union all select 'einvoice_inbox_entry_v1', format('select to_jsonb(x) from public.einvoice_inbox_entry_v1(%L) x', i.id) from public.einvoice_inbox i where i.workspace_id = pg_temp.u(100 + n)
    order by 1, 2
  loop
    select string_agg(distinct m[1], ', ' order by m[1]) into hit from regexp_matches(regexp_replace(pg_temp.reads(n, r.q)::text, an_id, '', 'g'), p_words, 'g') m;
    if hit is not null then v := v || r.name || ': ' || hit || '; '; end if;
  end loop;
  return v;
end $f$;
-- the customers of each business, and for A also its supplier, the lot and what a bag cost it, in cents and in euros
create temp table private_words (n int, words text);
insert into private_words values (1, 'Ana|Ben|MARTIN|ROUX|Torréfaction|TP-881|410|4\.10|425|4\.25|473|4\.73|17935'), (2, 'Dora|Emil|Fay|Gil|BLANC|VERT|Serra|4150|6200|14000');
create function pg_temp.tells_of(n int, p_of int[]) returns text language sql as $f$
  select pg_temp.tells(n, (select '\m(' || string_agg(words, '|' order by w.n) || ')\M' from private_words w where w.n = any(p_of)))
$f$;
select is(pg_temp.tells_of(1, '{2}'), '', 'A reads nowhere who the customers and the other teacher of B are, nor what they pay or get');
select is(pg_temp.tells_of(2, '{1}'), '', 'B reads nowhere who the customers and the supplier of A are, nor what the coffee cost A');
select is(pg_temp.tells_of(3, '{1,2}'), '', 'C reads neither in the room of A nor in the class of B');

-- two faults, each undone
create function pg_temp.trace_with(p_fault text, p_ask text) returns text language plpgsql as $f$
declare v text;
begin
  begin
    execute p_fault;
    execute p_ask into v;
    raise exception 'only tried';
  exception when others then if sqlerrm <> 'only tried' then raise; end if;
  end;
  return v;
end $f$;
select is(pg_temp.trace_with($q$alter table public.purchase_sources disable trigger user;
    update public.purchase_sources set source_id = gen_random_uuid() where purchase_id::text = pg_temp.id('C1 at B');
    select pg_temp.trace_read()$q$, $q$select pg_temp.trace(pg_temp.money_in('C1'))$q$),
  'B: einvoice_inbox; C: invoice_match_payments, invoice_matches, invoices, ledger_entries', 'a bill that lost the invoice it was made from is missed from the other end');
select matches(pg_temp.trace_with('create policy opened on public.purchase_documents for select to authenticated using (true)', $q$select pg_temp.tells_of(2, '{1}')$q$),
  'purchase_documents: .*TP-881', 'a bill of A that B could read is named');

-- a word is looked for in what a person reads, not in the random ids between it: one row everybody reads, once with each
select is(pg_temp.trace_with($q$insert into public.counter_country_operations (id, country_code, operation, regime, specification, specification_version, effective_from, evidence, outcome, reason)
    values ('0a1b2c3d-4e5f-4150-8a9b-0c1d2e3f4a5b', 'ZZ', 'issue_receipt', 'none', 'made up', '1', '2026-01-01', 'made up', 'unavailable', 'made up')$q$, $q$select pg_temp.tells_of(1, '{2}')$q$),
  '', 'an id that holds the figures of an amount of B tells nothing');
select is(pg_temp.trace_with($q$insert into public.counter_country_operations (id, country_code, operation, regime, specification, specification_version, effective_from, evidence, outcome, reason)
    values ('0a1b2c3d-4e5f-4150-8a9b-0c1d2e3f4a5b', 'ZZ', 'issue_receipt', 'none', 'made up', '1', '2026-01-01', '{"amount_cents": 4150}', 'unavailable', 'made up')$q$, $q$select pg_temp.tells_of(1, '{2}')$q$),
  'counter_country_operations: 4150; ', 'the same figures as an amount are named, also beside such an id');

select * from finish();
rollback;
