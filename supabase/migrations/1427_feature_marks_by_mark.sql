-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- Saving the switches looks only at the marks that are stored.
--
-- The trigger of 1409 joined every stored switch with every function of the registry and asked for each pair whether the
-- function is on: in a business that stores all its switches a save ran into the time limit of the server, and no function
-- could be switched any more. A business stores few marks or none, so the marks are now taken first, one by one, and the
-- registry is asked by its key. What a mark is and how long it stays is as it was.
-- restates 1409: 8 of 24 lines change
create or replace function public.workspaces_feature_marks()
returns trigger language plpgsql set search_path to 'public' as $$
declare
  v_flags jsonb;
  v_mark text;
  v_key text;
begin
  if coalesce(current_setting('deskilo.feature_marks', true), '') = 'write' then
    return new;
  end if;
  v_flags := public.feature_flags_without_marks(new.feature_flags);
  if tg_op = 'UPDATE' then
    for v_mark in select m.key from jsonb_each(coalesce(old.feature_flags, '{}'::jsonb)) m
                   where m.key ~ 'WithoutNeeds$' and m.value = 'true'::jsonb loop
      v_key := left(v_mark, -length('WithoutNeeds'));
      if public.feature_raw(v_flags, v_key)
         and exists (select 1 from public.feature_registry_entries e cross join lateral unnest(e.also_needs) n(key)
                      where e.feature_key = v_key and not public.feature_effective_in(v_flags, n.key)) then
        v_flags := coalesce(v_flags, '{}'::jsonb) || jsonb_build_object(v_mark, true);
      end if;
    end loop;
  end if;
  new.feature_flags := v_flags;
  return new;
end;
$$;
revoke execute on function public.workspaces_feature_marks() from public, anon, authenticated;

select public.set_deskilo_schema_version(1427);
