-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_unknown_notice(p_transmission uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  t public.invoice_transmissions;
  v_actor uuid;
  v_n integer;
begin
  select * into t from public.invoice_transmissions where id = p_transmission for share;
  if t.id is null or t.phase not in ('prepared', 'uncertain') then return false; end if;
  select m.id into v_actor from public.members m
   where m.workspace_id = t.workspace_id and m.is_owner and m.status = 'active'
   order by m.joined_at, m.id limit 1;
  if v_actor is null then return false; end if;
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (t.workspace_id, 'einvoice_outcome_unknown', 'created', v_actor, v_actor,
          jsonb_build_object('transmission', t.id, 'invoice_id', t.invoice_id, 'phase', t.phase,
                             'provider', t.provider, 'destination', t.destination,
                             'environment', t.environment),
          'applied')
  on conflict ((payload ->> 'transmission')) where type = 'einvoice_outcome_unknown' and not (payload ? 'ended') do nothing;
  get diagnostics v_n = row_count;
  return v_n > 0;
end;
$function$
