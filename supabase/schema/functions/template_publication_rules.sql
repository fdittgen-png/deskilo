-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.template_publication_rules()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'identity', jsonb_build_object('allowed', true,
      'strip_keys', jsonb_build_array('address', 'street', 'postal_code', 'city',
        'vat_id', 'legal_id', 'tax_exemption_reason', 'vat_account',
        'invoice_legal', 'whatsapp_group'),
      'reason', 'only the default language and the VAT regime travel; the address, legal identifiers, legal mentions and the WhatsApp group are the source''s own'),
    'vat', jsonb_build_object('allowed', true),
    'tariffs', jsonb_build_object('allowed', true),
    'services', jsonb_build_object('allowed', true),
    'packages', jsonb_build_object('allowed', true),
    'accessories', jsonb_build_object('allowed', true),
    'floor_plan', jsonb_build_object('allowed', true,
      'reason', 'prices, image paths, the background and the site are removed by strip_template_plan; names are kept because the merge matches by name'),
    'sites', jsonb_build_object('allowed', false,
      'reason', 'sites carry street addresses, legal identifiers and VAT numbers'),
    'booking_rules', jsonb_build_object('allowed', true),
    'validation_rules', jsonb_build_object('allowed', true),
    'roles', jsonb_build_object('allowed', true,
      'reason', 'the role matrix only; nothing assigns a role to a person'),
    'payment_instructions', jsonb_build_object('allowed', false,
      'reason', 'bank details are the source''s own'),
    'reminders', jsonb_build_object('allowed', true),
    'document_design', jsonb_build_object('allowed', false,
      'reason', 'a design points at the source''s own image library in storage; it travels with the report design exchange instead'),
    'document_links', jsonb_build_object('allowed', false,
      'reason', 'links to the source''s own documents'),
    'closure_days', jsonb_build_object('allowed', true),
    'invitations', jsonb_build_object('allowed', true, 'opt_in', true,
      'reason', 'on explicit opt-in only, and never while a text still names the source space or its people (0279)'),
    'number_sequences', jsonb_build_object('allowed', true,
      'reason', 'formats only; counters never travel (#1295)'),
    'lexicon', jsonb_build_object('allowed', true),
    'branding', jsonb_build_object('allowed', true,
      'reason', 'colours only; an emblem never leaves its workspace (#1289)'),
    'field_definitions', jsonb_build_object('allowed', true,
      'reason', 'the questions and their wording; an answer is a fact about a person and never travels (#1288)'),
    'workspace_roles', jsonb_build_object('allowed', true,
      'reason', 'the definitions only; a role that arrives holds nobody until an owner gives it to somebody (#1505)'),
    'credit_products', jsonb_build_object('allowed', true,
      'reason', 'the catalogue only; what a member bought and what they spent stay with that member (#1271)'),
    'business_kinds', jsonb_build_object('allowed', true),
    'business_settings', jsonb_build_object('allowed', true,
      'reason', 'choices and numbers only; no text, no amount and nothing of a till, the law or the installation'),
    'setup_answers', jsonb_build_object('allowed', true,
      'reason', 'yes, no and levels only; who answered and when stays'),
    'units', jsonb_build_object('allowed', true),
    'class_rooms', jsonb_build_object('allowed', true,
      'reason', 'the rooms and their rules; the place on the plan and who hires them stay'),
    'activities', jsonb_build_object('allowed', true,
      'reason', 'without the people who teach them'),
    'passes', jsonb_build_object('allowed', true,
      'reason', 'the catalogue only; what a member bought stays with that member'),
    'features', jsonb_build_object('allowed', true)
  );
$function$
