-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (built-in net_<days> profiles made from the days suppliers already state, and those suppliers pointed at them; one trigger on
--  suppliers; supplier_payment_term_days restated from 1003 to read the profile first; no column is dropped)
--
-- #4522 (FIN-15, PR b, item 8) -- a supplier's payment terms are a profile too, so its days can later leave the table.
--   * payment_term_net_profile(business, days): the business's built-in profile `net_<days>` (due that many days after the bill's
--     date, no end of month, no discount), made the first time it is needed. A built-in profile keeps no label: the app names it
--     by its days. Its code never collides with a profile a person makes (those are `p_...`, 1013).
--   * Every supplier that states days and no profile is pointed at the net_<days> profile of its business.
--   * From now on a supplier written with days and no profile gets that profile, whoever writes it; a change of its days moves it
--     to the matching net_<days> profile while it is on one, and never moves a profile a person chose.
--   * supplier_payment_term_days reads the supplier's profile first, then its days: the one reader of a supplier's terms keeps its
--     signature, its rights and its null for a supplier that states none.
--   * suppliers.payment_term_days stays (item 9 drops it, in its own migration, after an agreement check).

-- the business's built-in net_<days> profile, made the first time it is needed; null for no days
create or replace function public.payment_term_net_profile(p_workspace_id uuid, p_days int)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  v_id uuid;
begin
  if p_workspace_id is null or p_days is null then
    return null;
  end if;
  insert into public.payment_term_profiles (workspace_id, code, built_in, sort_order, due_days)
  values (p_workspace_id, 'net_' || p_days, true, 500 + p_days, p_days)
  on conflict (workspace_id, code) do nothing;
  select p.id into v_id from public.payment_term_profiles p where p.workspace_id = p_workspace_id and p.code = 'net_' || p_days;
  return v_id;
end;
$fn$;
revoke execute on function public.payment_term_net_profile(uuid, int) from public, anon, authenticated;

-- a supplier's days and its profile agree: days and no profile take net_<days>; new days move a supplier that is on a net_
-- profile to the matching one; a profile a person chose stays
create or replace function public.suppliers_payment_term_profile_follow()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if new.payment_term_days is null then
    return new;
  end if;
  if new.payment_term_profile_id is null
     or (tg_op = 'UPDATE'
         and new.payment_term_days is distinct from old.payment_term_days
         and new.payment_term_profile_id is not distinct from old.payment_term_profile_id
         and exists (select 1 from public.payment_term_profiles p
                      where p.id = old.payment_term_profile_id and p.built_in and p.code like 'net\_%')) then
    new.payment_term_profile_id := public.payment_term_net_profile(new.workspace_id, new.payment_term_days);
  end if;
  return new;
end;
$fn$;
revoke execute on function public.suppliers_payment_term_profile_follow() from public, anon, authenticated;
drop trigger if exists suppliers_payment_term_profile_follow on public.suppliers;
create trigger suppliers_payment_term_profile_follow
  before insert or update of payment_term_days, payment_term_profile_id on public.suppliers
  for each row execute function public.suppliers_payment_term_profile_follow();

-- ── the suppliers that state days today ────────────────────────────────────────────────────────────────
update public.suppliers s
   set payment_term_profile_id = public.payment_term_net_profile(s.workspace_id, s.payment_term_days)
 where s.payment_term_days is not null and s.payment_term_profile_id is null;

-- restates 1003: the days a bill of [p_supplier_id] is due after its date -- its profile's, else its own -- or null when it states
-- none: the one reader of a supplier's terms
create or replace function public.supplier_payment_term_days(p_supplier_id uuid)
returns int language sql stable security definer set search_path = public as $fn$
  select coalesce(p.due_days, s.payment_term_days)
    from public.suppliers s
    left join public.payment_term_profiles p on p.id = s.payment_term_profile_id and p.workspace_id = s.workspace_id
   where s.id = p_supplier_id and s.workspace_id in (select public.workspaces_permitting(array['viewFinances', 'manageBilling']));
$fn$;
revoke execute on function public.supplier_payment_term_days(uuid) from public, anon;
grant execute on function public.supplier_payment_term_days(uuid) to authenticated;

select public.set_deskilo_schema_version(1060);
