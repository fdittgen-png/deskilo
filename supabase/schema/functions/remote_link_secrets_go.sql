-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_secrets_go()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_kept jsonb := case when tg_op = 'DELETE' then '{}'::jsonb else to_jsonb(new) end;
begin
  delete from vault.secrets s
   using jsonb_each_text(to_jsonb(old)) o
   where o.key like '%\_secret\_id' and o.value is not null and v_kept ->> o.key is distinct from o.value and s.id = o.value::uuid
     -- keys both agreed to have passed from the handshake to the link
     and not exists (select 1 from public.remote_business_links l where s.id in (l.out_secret_id, l.in_secret_id));
  return null;
end;
$function$
