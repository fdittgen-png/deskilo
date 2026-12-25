-- SPDX-License-Identifier: AGPL-3.0-or-later
-- One request creates a business with all its answers: the business and its twin carry the kind, its functions, the
-- answers, the place in VAT and the default rate. Whatever is refused leaves nothing behind, and the same request again
-- answers with the same business and writes nothing. Rolled back.
begin;
select plan(33);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009931' || lpad(n::text, 4, '0'))::uuid;
$$;
-- what is asked of the kind [p_code], its profile as it is now
create function pg_temp.kind(p_code text) returns jsonb language sql stable as $$
  select jsonb_build_object('kind', k.code, 'more_kinds', '', 'shop_type', case when k.code = 'shop' then 'bakery' end,
    'profile_version', k.profile_version, 'profile_digest', k.profile_digest, 'flags', k.feature_profile)
    from public.business_kinds k where k.code = p_code
$$;
-- registered for VAT with [p_defaults] of two rates marked as the default
create function pg_temp.tax(p_defaults int default 1) returns jsonb language sql immutable as $$
  select jsonb_build_object('regime', 'vat_registered', 'rates', jsonb_build_array(
    jsonb_build_object('label', 'Standard', 'percent', 20, 'category', 'S', 'is_default', p_defaults > 0),
    jsonb_build_object('label', 'Reduced', 'percent', 10, 'category', 'S', 'is_default', p_defaults > 1)))
$$;
-- person [p_who] (null: nobody) sends request [p_request]: the answer, or the code and the detail it was refused with
create function pg_temp.creates(p_who int, p_request int, p_kind jsonb, p_tax jsonb default null, p_country text default 'FR',
  p_twin boolean default true, p_setup jsonb default '{"answers": {"sells_goods": false, "vat_registered": true}, "levels": {"money": "basic"}, "answer_sources": {"sells_goods": "kind", "vat_registered": "owner"}, "level_sources": {"money": "kind"}, "undecided": ["sells_goods"], "catalogue_version": 1}')
returns jsonb language plpgsql as $f$
declare v jsonb; d text;
begin
  perform set_config('request.jwt.claims', case when p_who is null then '{"role": "authenticated"}'
    else jsonb_build_object('sub', pg_temp.u(p_who), 'role', 'authenticated', 'aal', 'aal2')::text end, true);
  set local role authenticated;
  begin
    v := public.create_business_v1(pg_temp.u(p_request), 'One request', p_country, 'EUR', 'Europe/Paris', 'prod', p_twin, null,
      '{"moneyTab": true}'::jsonb, p_kind, p_setup, p_tax);
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := jsonb_build_object('refused', sqlstate, 'detail', coalesce(d, ''));
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
-- what person [p_who] has: businesses, memberships, requests
create function pg_temp.has(p_who int) returns text language sql as $$
  select concat_ws(' ', (select count(*) from public.workspaces w where w.created_by = pg_temp.u(p_who)),
    (select count(*) from public.members m where m.user_id = pg_temp.u(p_who)),
    (select count(*) from public.workspace_creation_requests r where r.created_by = pg_temp.u(p_who)))
$$;
create temp table made (name text primary key, answer jsonb);
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'one-request-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 5) n;

-- ── the business and its twin ──
insert into made values ('service', pg_temp.creates(1, 11, pg_temp.kind('service'), pg_temp.tax()));
create temp view pair as select w.* from public.workspaces s join public.workspaces w on w.pair_id = s.pair_id
 where s.id = (select (answer ->> 'workspace_id')::uuid from made where name = 'service');
select is((select answer - 'workspace_id' from made where name = 'service'), '{"replayed": false, "left_off": []}'::jsonb, 'the business is made, nothing left off');
select is((select count(*)::int from pair), 2, 'it has a twin');
select is((select string_agg(distinct public.setting_value(id, 'business.kind') #>> '{}', ',') from pair), 'service', 'both are of the kind that was chosen');
select is((select count(*)::int from pair p, public.business_kinds k, jsonb_each(k.feature_profile) f
            where k.code = 'service' and public.feature_raw(p.feature_flags, f.key) is distinct from (f.value)::boolean), 0, 'both have the functions of the kind');
select is((select count(*)::int from pair p join public.workspace_setup_journeys j on j.workspace_id = p.id
            where j.answers = '{"sells_goods": false, "vat_registered": true}' and j.levels = '{"money": "basic"}'
              and j.answer_sources ->> 'vat_registered' = 'owner' and j.undecided_answers = array['sells_goods'] and j.catalogue_version = 1), 2, 'both keep the answers and where they came from');
select is((select count(*)::int from pair where vat_regime = 'vat_registered' and vat_regime_confirmed_at is not null), 2, 'both are registered for VAT, confirmed');
select is((select string_agg(r.percent::int || ' ' || r.label, ',') from pair p join public.vat_rates r on r.id = public.workspace_default_vat_rate_id(p.id)), '20 Standard,20 Standard', 'both have the default rate');
select is((select string_agg(b.from_pct || '-' || b.to_pct || ' ' || b.fee_cents, ',') from pair p join public.fee_bands b on b.workspace_id = p.id), '0-100 0,0-100 0', 'without places there is one fee, nothing yet');

-- ── the same request again ──
create temp table before as select (select jsonb_agg(to_jsonb(p) order by p.id) from pair p) as w,
  (select jsonb_agg(to_jsonb(r) order by r.id) from pair p join public.vat_rates r on r.workspace_id = p.id) as r,
  (select count(*) from public.configuration_choice_events e join pair p on p.id = e.workspace_id) as e;
insert into made values ('again', pg_temp.creates(1, 11, pg_temp.kind('shop'), pg_temp.tax()));
select is((select answer from made where name = 'again'), (select answer || '{"replayed": true}' from made where name = 'service'), 'the same request answers with the same business');
select is(pg_temp.has(1), '2 2 1', 'and there is one business with its twin');
select is((select jsonb_agg(to_jsonb(p) order by p.id) from pair p), (select w from before), 'neither business was written again');
select is((select jsonb_agg(to_jsonb(r) order by r.id) from pair p join public.vat_rates r on r.workspace_id = p.id), (select r from before), 'nor their rates');
select is((select count(*) from public.configuration_choice_events c join pair p on p.id = c.workspace_id), (select b.e from before b), 'nor what was chosen');

-- ── the request id of another person is their own ──
insert into made values ('other', pg_temp.creates(2, 11, pg_temp.kind('coworking'), '{"regime": "exempt"}', 'FR', false, null));
select is((select (answer ->> 'replayed')::boolean from made where name = 'other'), false, 'another person with the same request id makes a business of their own');
select isnt((select answer ->> 'workspace_id' from made where name = 'other'), (select answer ->> 'workspace_id' from made where name = 'service'), 'and is not told of the first one');
create temp view theirs as select w.* from public.workspaces w where w.created_by = pg_temp.u(2);
select is((select string_agg(vat_regime || ' ' || (vat_regime_confirmed_at is not null), ',') from theirs), 'exempt true', 'a small business without VAT is an answer too, confirmed');
select is((select count(*)::int from theirs t join public.vat_rates r on r.workspace_id = t.id), 0, 'and brings no rate');
select is((select count(*)::int from theirs t join public.fee_bands b on b.workspace_id = t.id), 3, 'with places the shares stay');
select is((select count(*)::int from theirs t join public.workspace_setup_journeys j on j.workspace_id = t.id), 0, 'no answers sent, none stored');

insert into made values ('club', pg_temp.creates(5, 51, pg_temp.kind('association'), '{"regime": "not_subject"}', 'FR', false, null));
select is((select vat_regime || ' ' || (vat_regime_confirmed_at is not null) from public.workspaces where created_by = pg_temp.u(5)), 'not_subject true', 'and so is an association outside VAT');

-- ── a refusal leaves nothing behind ──
select is(pg_temp.creates(3, 31, pg_temp.kind('service') || '{"profile_digest": "older"}') ->> 'refused', 'DKX11', 'a profile that changed since it was read is refused');
select is((pg_temp.creates(3, 31, pg_temp.kind('service') || '{"profile_version": 999}') ->> 'detail')::jsonb, '{"problem": "profile_changed"}'::jsonb, 'and says so');
select is(pg_temp.creates(3, 32, pg_temp.kind('service') || '{"kind": "observatory"}') ->> 'refused', 'DKX11', 'an unknown kind is refused');
select isnt(pg_temp.creates(3, 33, pg_temp.kind('service'), pg_temp.tax(2)) ->> 'refused', null, 'two default rates are refused');
select isnt(pg_temp.creates(3, 34, jsonb_set(pg_temp.kind('service'), '{flags,moneyTab}', '"perhaps"')) ->> 'refused', null, 'a function that is neither on nor off is refused');
select is(pg_temp.creates(3, 35, pg_temp.kind('service'), '{"regime": "perhaps"}') ->> 'refused', 'DKN02', 'a place in VAT nobody knows is refused');
select is(pg_temp.has(3), '0 0 0', 'after six refusals there is no business, no member and no request');
select is(pg_temp.creates(3, 31, pg_temp.kind('service')) ->> 'replayed', 'false', 'the refused request can be sent again');
select is(pg_temp.creates(null, 41, pg_temp.kind('service')) ->> 'refused', 'DKN01', 'nobody signed in is refused');

-- ── a country without a till ──
insert into made values ('shop', pg_temp.creates(4, 42, pg_temp.kind('shop'), null, 'PT', false));
select is((select answer -> 'left_off' from made where name = 'shop'), '["counterReceipts", "counterTillSessions"]'::jsonb, 'in Portugal the answer names the till as left off');
select is(pg_temp.creates(4, 42, pg_temp.kind('shop'), null, 'PT', false) -> 'left_off', '["counterReceipts", "counterTillSessions"]'::jsonb, 'and again when the request is sent again');
select is((select string_agg(concat_ws(' ', public.feature_raw(w.feature_flags, 'counterReceipts'), w.vat_regime_confirmed_at is null, public.setting_value(w.id, 'business.shop_type') #>> '{}'), ',')
             from public.workspaces w where w.created_by = pg_temp.u(4)), 'f t bakery', 'the till is off, the type of shop is kept, VAT was not asked');

-- ── the plans the app ships ──
select is((select bool_and((s.value ->> 'x')::int >= (d.value ->> 'x')::int
                       and (s.value ->> 'x')::int + case when s.value ->> 'orientation' in ('n', 's') then 6 else 4 end
                           <= (d.value ->> 'x')::int + (d.value ->> 'w')::int)
             from public.workspace_templates t, jsonb_array_elements(t.floor_plan) l, jsonb_array_elements(l.value -> 'offices') o,
                  jsonb_array_elements(o.value -> 'desks') d, jsonb_array_elements(d.value -> 'seats') s
            where t.owner_workspace_id is null), true, 'every seat of a plan the app ships stands on its desk');
select * from finish();
rollback;
