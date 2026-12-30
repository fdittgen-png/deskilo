-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- A file with customers, suppliers or items is brought on the day of its business: the page shows that day. What the lines say of people
-- is emptied after the days that really passed, so a chosen date neither empties them at once nor keeps them for ever. For a business
-- without a chosen date nothing changes: business_now is now(), and the new column stays empty.

-- audience: all row readers
alter table public.take_on_batches add column values_since timestamptz;
comment on column public.take_on_batches.values_since is 'The real moment the file came, for a business on a chosen date; empty where brought_at is that moment. The days until its lines are emptied count from it.';

create function public.take_on_values_since() returns trigger
language plpgsql security definer set search_path to 'public' as $function$
declare
  v_moment timestamptz := public.business_now(new.workspace_id);
begin
  -- A row that comes from another server, or from a real day, keeps what it says.
  if tg_op = 'INSERT' and (new.values_since is not null or new.brought_at <> v_moment) then return new; end if;
  new.values_since := case when v_moment <> now() then now() end; -- real time: people's data is kept for real days
  return new;
end
$function$;
revoke execute on function public.take_on_values_since() from public, anon, authenticated;
comment on function public.take_on_values_since() is 'Keeps the real moment beside the day of the business when a file is brought on a chosen date.';

-- the day of the business first, then the real moment beside it: triggers run by their name
create trigger a0_business_time before insert on public.take_on_batches for each row when (coalesce(current_setting('deskilo.clock', true), '') <> '-') execute function public.business_time_stamp('brought_at');
create trigger a1_values_since before insert or update of brought_at on public.take_on_batches for each row when (coalesce(current_setting('deskilo.clock', true), '') <> '-') execute function public.take_on_values_since();

-- Replaces one place of a function; a function that somebody changed there meanwhile stops here instead of being changed in half.
create or replace function pg_temp.patch(p_function text, p_old text, p_new text) returns void language plpgsql as $fn$
declare
  v text;
begin
  select pg_get_functiondef(p.oid) into strict v from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = p_function;
  if (length(v) - length(replace(v, p_old, ''))) <> length(p_old) then
    raise exception '%: the anchor is not there exactly once', p_function using errcode = 'DKG11';
  end if;
  execute replace(v, p_old, p_new);
end
$fn$;
revoke execute on function pg_temp.patch(text, text, text) from public, anon;
select pg_temp.patch('take_on_rows_refill', 'set brought_at = now(),', 'set brought_at = public.business_now(p_batch.workspace_id),');
select pg_temp.patch('take_on_values_purge', 'and b.brought_at < now() -', 'and coalesce(b.values_since, b.brought_at) < now() -');

select public.set_deskilo_schema_version(1543);
