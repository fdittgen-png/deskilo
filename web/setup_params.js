// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup questionnaire's parameters (#2926): the options its questions
// offer, PARAM_META — how each answer is worded and checked, which
// normalize() and the WebMCP tools (setup_webmcp.js) read — and where each
// answer is explained (helpAnchorFor). Loaded after web/setup.html's own
// script.
'use strict';
// l10n-exempt-begin
// Not prose to translate. Each language's name in that language; the
// statutory VAT rate labels in each country's own language (they become the
// owner's data when proposed); and the two names the XML export and import
// fall back to, which must stay byte-identical whatever the page language.
const ENDONYMS={en:'English',fr:'Français',de:'Deutsch',es:'Español',it:'Italiano'};
const VAT_RATES={
 FR:[['Standard 20 %',20],['Intermédiaire 10 %',10],['Réduit 5,5 %',5.5],['Particulier 2,1 %',2.1]],
 DE:[['Regelsatz 19 %',19],['Ermäßigt 7 %',7]],
 BE:[['Standaard 21 %',21],['Verlaagd 12 %',12],['Verlaagd 6 %',6]],
 ES:[['General 21 %',21],['Reducido 10 %',10],['Superreducido 4 %',4]],
 IT:[['Ordinaria 22 %',22],['Ridotta 10 %',10],['Ridotta 5 %',5],['Minima 4 %',4]],
 LU:[['Normal 17 %',17],['Intermédiaire 14 %',14],['Réduit 8 %',8],['Super-réduit 3 %',3]],
 CH:[['Normal 8,1 %',8.1],['Hébergement 3,8 %',3.8],['Réduit 2,6 %',2.6]],
 AT:[['Normalsatz 20 %',20],['Ermäßigt 13 %',13],['Ermäßigt 10 %',10]],
 NL:[['Hoog 21 %',21],['Laag 9 %',9]],
 PT:[['Normal 23 %',23],['Intermédia 13 %',13],['Reduzida 6 %',6]],
 GB:[['Standard 20 %',20],['Reduced 5 %',5],['Zero 0 %',0]],
 NO:[['Alminnelig 25 %',25],['Næringsmidler 15 %',15],['Redusert 12 %',12]],
 CA:[['GST 5 % (AB/NT/NU/YT)',5],['HST 13 % (ON)',13],['HST 14 % (NS)',14],['HST 15 % (NB/NL/PE)',15],['GST+QST 14,975 % (QC)',14.975],['GST+PST 12 % (BC/MB)',12],['GST+PST 11 % (SK)',11]],
};
const XML_LEVEL_FALLBACK='Étage',XML_SEAT_FALLBACK='Place';
// l10n-exempt-end
// #711 — the currencies the app can format (decimal digits included) and the catalogue countries' time zones.
const FORMAT_LOCALES=['de_DE','de_AT','de_CH','en_GB','en_US','en_CA','en_IE','en_AU','es_ES','es_MX','fr_FR','fr_BE','fr_CA','fr_CH','it_IT','it_CH','nl_NL','nl_BE','pt_PT','pl_PL','sv_SE','da_DK','nb_NO','fi_FI','cs_CZ','hu_HU','ro_RO','el_GR','ja_JP']; // = kFormatLocales (#2488, pinned by region_defaults_test)
const REGION_CURRENCIES=()=>[...new Set(COUNTRIES.map(c=>c[1]))];
const CURRENCIES=['AUD','BGN','BRL','CAD','CHF','CNY','CZK','DKK','EUR','GBP','HKD','HRK','HUF','ILS','INR','ISK','JPY','KRW','MXN','NOK','NZD','PLN','RON','SEK','SGD','TRY','USD','ZAR'];
const TIMEZONES=[...new Set(COUNTRIES.map(c=>c[2]).concat(['America/Los_Angeles','America/Chicago','America/Denver','America/Vancouver','America/Montreal','Australia/Sydney','Asia/Tokyo','Asia/Singapore','Europe/Dublin','Atlantic/Canary','UTC']))].sort();
const SERIES=[['30','optDays',{n:30}],['60','optDays',{n:60}],['90','optDays',{n:90}],['180','optDaysDefault',{n:180}],['365','optOneYear'],['730','optYears',{n:2}],['1095','optYears',{n:3}],['1825','optYears',{n:5}],['3650','optYears',{n:10}]];
const HORIZON=[['7','optDays',{n:7}],['14','optDays',{n:14}],['30','optDays',{n:30}],['60','optDays',{n:60}],['90','optDaysDefault',{n:90}],['120','optDays',{n:120}],['180','optDays',{n:180}],['365','optOneYear'],['730','optYears',{n:2}]];
const DURATIONS=[['5','optMinutes',{n:5}],['10','optMinutes',{n:10}],['15','optMinutes',{n:15}],['30','optMinutesDefaultMin',{n:30}],['45','optMinutes',{n:45}],['60','optOneHour'],['90','optHourAndHalf'],['120','optHours',{n:2}],['180','optHours',{n:3}],['240','optHours',{n:4}],['300','optHours',{n:5}],['360','optHours',{n:6}],['480','optHours',{n:8}],['600','optHours',{n:10}],['720','optHours',{n:12}],['1440','optHoursDefaultMax',{n:24}]];
const VATPERIOD=[['month','vatPeriodMonth'],['quarter','vatPeriodQuarter'],['annual','vatPeriodAnnual']];
const ENVIRONMENTS=[['dev','envDev'],['prod','envProd']];
// #2561 L3 — the roles a coworking space's server can have (a personal home
// alone hosts no space, so the questionnaire does not offer it).
const NETWORK_ROLES=[['combined','networkCombined'],['workspace_host','networkWorkspaceHost']];
// #2562 C2a — the identity freshness a workspace server holds (platform
// settings identity.*): the lifetime is at most 15 minutes, the skew 0..30 s.
const ID_LIFETIME=[['60','optOneMinute'],['120','optMinutes',{n:2}],['300','optMinutes',{n:5}],['600','optMinutes',{n:10}],['900','optMinutes',{n:15}]];
const ID_RECONCILE=[['30','optSeconds',{n:30}],['60','optOneMinute'],['120','optMinutes',{n:2}],['300','optMinutes',{n:5}],['600','optMinutes',{n:10}],['900','optMinutes',{n:15}]];
const ID_SKEW=[['0','optSeconds',{n:0}],['5','optSeconds',{n:5}],['10','optSeconds',{n:10}],['15','optSeconds',{n:15}],['30','optSeconds',{n:30}]];
// #2472 (P) — the directory of a new discussion (platform settings
// personal.message_directory_*): entries per page 1..100, longest search 1..200.
const DIR_PAGE=[['10','optEntries',{n:10}],['25','optEntries',{n:25}],['50','optEntries',{n:50}],['100','optEntries',{n:100}]];
// #2556 — the inbox's page per source (messaging.inbox_page_size, 1..100).
const INBOX_PAGE=[['10','optEntries',{n:10}],['25','optEntries',{n:25}],['50','optEntries',{n:50}],['100','optEntries',{n:100}]];
// #2578 — rows per page of a figure's detail (bi.detail_page_size, 10..200).
// #3648 — the day a week starts on where a member chose none (locale.default_week_start).
const WEEK_START=[['locale','weekStartLocale'],['monday','weekStartMonday'],['sunday','weekStartSunday'],['saturday','weekStartSaturday']];
const BI_DETAIL_PAGE=[['10','optEntries',{n:10}],['25','optEntries',{n:25}],['50','optEntries',{n:50}],['100','optEntries',{n:100}],['200','optEntries',{n:200}]];
// #4217 — the window to send a checkout again, per provider (platform settings
// payments.resend_window_<provider>_minutes): below what the provider keeps a
// request's key (Mollie 1 h, PayPal 6 h, Stripe 24 h).
const RESEND_MOLLIE=[['15','optMinutes',{n:15}],['30','optMinutes',{n:30}],['50','optMinutes',{n:50}]];
const RESEND_PAYPAL=[['60','optOneHour'],['120','optHours',{n:2}],['240','optHours',{n:4}],['330','optMinutes',{n:330}]];
const RESEND_STRIPE=[['60','optOneHour'],['360','optHours',{n:6}],['720','optHours',{n:12}],['1380','optHours',{n:23}]];
// #4325 — how long a prepared e-invoice may wait for its dispatch before the owner is told
// (platform setting einvoice.stuck_attempt_minutes): 5 minutes to 7 days.
const EINVOICE_STUCK=[['15','optMinutes',{n:15}],['60','optOneHour'],['240','optHours',{n:4}],['1440','optDays',{n:1}],['10080','optDays',{n:7}]];
// #2563 C2 — backchannel retention (platform setting
// federation.retention_hours): 1..720 hours.
const FED_RETENTION=[['1','optOneHour'],['6','optHours',{n:6}],['24','optHours',{n:24}],['72','optHours',{n:72}],['168','optDays',{n:7}],['720','optDays',{n:30}]];
// #2563 C2 — the wait for a backchannel answer (platform setting
// federation.answer_wait_seconds): 30..600 seconds.
// #4327 — the membership facts a server sends per minute (platform setting
// federation.fact_drain_batch): 50..2000.
const FED_FACT_BATCH=[['100','optEntries',{n:100}],['250','optEntries',{n:250}],['500','optEntries',{n:500}],['1000','optEntries',{n:1000}],['2000','optEntries',{n:2000}]];
// #3732 — the support window of older apps (platform setting apps.support_window_days): 1..365 days.
const APP_SUPPORT_WINDOW=[['7','optDays',{n:7}],['14','optDays',{n:14}],['30','optDaysDefault',{n:30}],['60','optDays',{n:60}],['90','optDays',{n:90}],['180','optDays',{n:180}]];
// #3732 (K5) — the support window's question, then the channels the apps are promised on (platform settings
// apps.promises_<channel>): nothing promised, no raise of the oldest app accepted is ever due.
// #4731 — the form timings a business may turn on reach this installation within these limits.
function traceTimingEls(){return [
  selectEl(T('traceTimingsPerHour'),'traceTimings.perHour',opts(TIMINGS_PER_HOUR),T('traceTimingsPerHourHint'),null,'identity'),
  selectEl(T('traceTimingMinMs'),'traceTimings.minMs',opts(TIMING_MIN_MS),T('traceTimingMinMsHint'),null,'identity'),
  selectEl(T('traceTimingsRetention'),'traceTimings.retentionDays',opts(TIMINGS_RETENTION),T('traceTimingsRetentionHint'),null,'identity'),
  selectEl(T('traceTimingsBatchMax'),'traceTimings.batchMax',opts(TIMINGS_BATCH),T('traceTimingsBatchMaxHint'),null,'identity'),
]}
function appSupportEls(){return [
 selectEl(T('appSupportWindow'),'appSupport.windowDays',opts(APP_SUPPORT_WINDOW),T('appSupportWindowHint'),null,'identity'),
 checkbox(T('appPromisesWeb'),T('appPromisesHint'),S.appSupport.promisesWeb,v=>set('appSupport.promisesWeb',v),'','identity'),
 checkbox(T('appPromisesAndroidPlay'),T('appPromisesHint'),S.appSupport.promisesAndroidPlay,v=>set('appSupport.promisesAndroidPlay',v),'','identity'),
 checkbox(T('appPromisesAndroidFdroid'),T('appPromisesHint'),S.appSupport.promisesAndroidFdroid,v=>set('appSupport.promisesAndroidFdroid',v),'','identity'),
 checkbox(T('appPromisesIos'),T('appPromisesHint'),S.appSupport.promisesIos,v=>set('appSupport.promisesIos',v),'','identity'),
 checkbox(T('appPromisesMacos'),T('appPromisesHint'),S.appSupport.promisesMacos,v=>set('appSupport.promisesMacos',v),'','identity'),
 checkbox(T('appPromisesWindows'),T('appPromisesHint'),S.appSupport.promisesWindows,v=>set('appSupport.promisesWindows',v),'','identity'),
]}
// #4416 — the error reports apps send to this installation (platform settings trace.*): per person and hour 0..600,
// the size cap 1024..262144 bytes, the retention 1..365 days.
const TRACE_PER_HOUR=[['0','optReportsOff'],['5','optPerHour',{n:5}],['10','optPerHour',{n:10}],['20','optPerHourDefault',{n:20}],['60','optPerHour',{n:60}]];
const TRACE_MAX_BYTES=[['4096','optKilobytes',{n:4}],['16384','optKilobytesDefault',{n:16}],['65536','optKilobytes',{n:64}],['262144','optKilobytes',{n:256}]];
const TRACE_RETENTION=[['7','optDays',{n:7}],['14','optDays',{n:14}],['30','optDaysDefault',{n:30}],['90','optDays',{n:90}],['365','optOneYear']];
// #4731 — the form timings apps send to this installation (platform settings trace.timing*): per person and hour 0..20000,
// the shortest span kept 0..10000 ms, the retention 1..90 days, the spans per sending 10..1000.
const TIMINGS_PER_HOUR=[['0','optTimingsOff'],['500','optPerHour',{n:500}],['2000','optPerHourDefault',{n:2000}],['10000','optPerHour',{n:10000}]];
const TIMING_MIN_MS=[['0','optMsAll'],['20','optMs',{n:20}],['50','optMsDefault',{n:50}],['200','optMs',{n:200}],['1000','optMs',{n:1000}]];
const TIMINGS_RETENTION=[['3','optDays',{n:3}],['7','optDays',{n:7}],['14','optDaysDefault',{n:14}],['30','optDays',{n:30}],['90','optDays',{n:90}]];
const TIMINGS_BATCH=[['50','optCount',{n:50}],['200','optCountDefault',{n:200}],['1000','optCount',{n:1000}]];
const FED_ANSWER_WAIT=[['30','optSeconds',{n:30}],['60','optOneMinute'],['120','optMinutes',{n:2}],['300','optMinutes',{n:5}],['600','optMinutes',{n:10}]];
// #2863 — the supplier lookup (platform settings
// purchase.supplier_lookup_timeout_seconds 3..30 s and
// purchase.supplier_lookup_per_minute 1..120).
const SUP_LOOKUP_WAIT=[['5','optSeconds',{n:5}],['10','optSeconds',{n:10}],['15','optSeconds',{n:15}],['30','optSeconds',{n:30}]];
// #3675 — where badge sign-in works (workspace setting
// security.badge_signin_where), while kiosk enrolment is on.
const SHOP_TYPES=[['grocery','shopTypeGrocery'],['bakery','shopTypeBakery'],['butcher','shopTypeButcher'],['florist','shopTypeFlorist'],['corner_shop','shopTypeCornerShop']];
// #4361 — the defaults of item groups (workspace settings stock.group_default_tag_mode,
// stock.group_default_count_days, stock.price_rounding).
const STOCK_TAG=[['none','optTagNone'],['per_batch','optTagPerBatch'],['per_unit','optTagPerUnit']];
const STOCK_COUNT_DAYS=[['0','optNotScheduled'],['7','optDays',{n:7}],['14','optDays',{n:14}],['30','optDays',{n:30}],['90','optDays',{n:90}]];
const STOCK_ROUNDING=[['none','optRoundNone'],['0.05','optRound005'],['0.10','optRound010'],['0.99','optRound099']];
// #4362/#4359 — the days before a retired tag code is bound again (stock.tag_rebind_grace_days) and what a repeated scan does (stock.repeated_scan).
// #4184 — the counter's settings (workspace settings counter.fiscal_obligation, counter.document_channel,
// counter.customerless_sales).
const COUNTER_LIMIT=[['0','optNoLimit'],['1000','optMinorUnits',{n:1000}],['5000','optMinorUnits',{n:5000}],['10000','optMinorUnits',{n:10000}],['50000','optMinorUnits',{n:50000}]];
const COUNTER_FISCAL=[['register_required','optFiscalRequired'],['none','optFiscalNone']];
const COUNTER_CHANNEL=[['share','optChannelShare'],['print','optChannelPrint'],['both','optChannelBoth']];
const COUNTER_CUSTOMERLESS=[['allowed','optCustomerlessAllowed'],['refused','optCustomerlessRefused']];
// #4448 — till layouts: the most cells one layout holds (counter.layout_max_cells) and whether a cashier reorders keys on their device (counter.layout_cashier_reorder).
// #4476 — the largest discount a cashier gives on a till line (counter.max_discount_percent); 0 = none.
const COUNTER_MAX_DISCOUNT=[['0','optPercentDefault',{n:0}],['5','optPercent',{n:5}],['10','optPercent',{n:10}],['20','optPercent',{n:20}],['50','optPercent',{n:50}]];
// #4454 — till boards: how long the code that connects a board is valid (counter.terminal_pair_minutes) and how many wrong presentations spend it (counter.terminal_pair_attempts).
const COUNTER_PAIR_MINUTES=[['2','optMinutes',{n:2}],['5','optMinutesDefault',{n:5}],['10','optMinutes',{n:10}],['15','optMinutes',{n:15}]];
const COUNTER_PAIR_ATTEMPTS=[['3','optAttempts',{n:3}],['5','optAttemptsDefault',{n:5}],['10','optAttempts',{n:10}]];
// #4454 — how long a cashier who authorized a till board sells on it before authorizing it again (counter.terminal_operator_minutes).
const COUNTER_OPERATOR_MINUTES=[['15','optMinutes',{n:15}],['30','optMinutesDefault',{n:30}],['60','optMinutes',{n:60}]];
const COUNTER_LAYOUT_CELLS=[['100','optCells',{n:100}],['200','optCells',{n:200}],['400','optCells',{n:400}],['600','optCells',{n:600}]];
const STOCK_TAG_GRACE=[['0','optAtOnce'],['7','optDays',{n:7}],['30','optDays',{n:30}],['90','optDays',{n:90}]];
const STOCK_REPEAT=[['add_one','optAddOne'],['ask_quantity','optAskQuantity']];
// #4364 — bulk tag reads: the most tags one read keeps (stock.tag_read_max_tags) and whether a piece of an untracked item counts as one (stock.tag_read_unit_as_quantity).
const STOCK_TAG_READ=[['200','optTags',{n:200}],['500','optTags',{n:500}],['1000','optTags',{n:1000}],['2000','optTags',{n:2000}]];
// #4295 — cycle counts: the value from which a place's holding of an item is high value (workspace
// setting stock.cycle_count_high_value_minor, in minor units) and the days a task may stay open
// past its due date before the inbox says it is overdue (stock.cycle_count_overdue_days).
const STOCK_CYCLE_VALUE=[['10000','optMinorUnits',{n:10000}],['50000','optMinorUnits',{n:50000}],['100000','optMinorUnits',{n:100000}],['500000','optMinorUnits',{n:500000}]];
const STOCK_CYCLE_OVERDUE=[['3','optDays',{n:3}],['7','optDays',{n:7}],['14','optDays',{n:14}],['30','optDays',{n:30}]];
// #4431 — the expiry report: how many days after the reference date it looks ahead (stock.expiry_horizon_days).
const STOCK_EXPIRY_HORIZON=[['7','optDays',{n:7}],['14','optDays',{n:14}],['30','optDaysDefault',{n:30}],['60','optDays',{n:60}],['90','optDays',{n:90}]];
// #4373 — selling offline: the longest offline period, the most sales per session, the price difference allowed (counter.offline_*).
const COUNTER_OFFLINE_MINUTES=[['60','optMinutes',{n:60}],['120','optMinutes',{n:120}],['240','optMinutesDefault',{n:240}],['480','optMinutes',{n:480}],['1440','optMinutes',{n:1440}]];
const COUNTER_OFFLINE_SALES=[['50','optSales',{n:50}],['100','optSales',{n:100}],['200','optSalesDefault',{n:200}],['500','optSales',{n:500}]];
const COUNTER_OFFLINE_TOLERANCE=[['0','optPercentDefault',{n:0}],['2','optPercent',{n:2}],['5','optPercent',{n:5}],['10','optPercent',{n:10}]];
// #3632 — booking a session: when booking opens and closes, the cancellation deadline and what a late cancellation or a
// no-show costs, the places one person may hold, the waiting list, how long a place offered from it is held, until when a
// freed place goes to the next person, and the smallest class with the hour it is checked (sessions.*).
// #4620 — the main activity that comes first, for the staff and for the members (menu.staff_first_activity,
// menu.member_first_activity), while the business chooses the order (mainActivitiesOrder).
const MENU_STAFF_FIRST=[['calendar','optActivityCalendarDefault'],['reserve','optActivityReserve'],['classes','optActivityClasses'],['till','optActivityTill']];
const MENU_MEMBER_FIRST=[['reserve','optActivityReserveDefault'],['calendar','optActivityCalendar'],['classes','optActivityClasses']];
const SESSION_OPENS=[['7','optDays',{n:7}],['14','optDaysDefault',{n:14}],['30','optDays',{n:30}],['60','optDays',{n:60}]];
const SESSION_CLOSES=[['0','optAtStart'],['30','optMinutes',{n:30}],['60','optMinutes',{n:60}],['120','optMinutes',{n:120}]];
const SESSION_CANCEL=[['2','optHours',{n:2}],['12','optHoursDefault',{n:12}],['24','optHours',{n:24}],['48','optHours',{n:48}]];
const SESSION_COST=[['credit','optSessionSpent'],['nothing','optSessionGivenBack']];
const SESSION_PLACES=[['0','optNoLimit'],['2','optPlaces',{n:2}],['5','optPlaces',{n:5}],['10','optPlaces',{n:10}]];
const SESSION_PROMOTE=[['0','optAtStart'],['60','optMinutesDefault',{n:60}],['180','optMinutes',{n:180}],['1440','optMinutes',{n:1440}]];
const SESSION_HOLD=[['15','optMinutes',{n:15}],['30','optMinutesDefault',{n:30}],['60','optMinutes',{n:60}],['240','optMinutes',{n:240}]];
const SESSION_MINIMUM=[['0','optNoMinimum'],['2','optPeople',{n:2}],['3','optPeople',{n:3}],['5','optPeople',{n:5}]];
const SESSION_MIN_CHECK=[['1','optHours',{n:1}],['2','optHoursDefault',{n:2}],['6','optHours',{n:6}],['24','optHours',{n:24}]];
const STOCK_SEP=[['-','stockSepDash'],['.','stockSepDot'],['/','stockSepSlash'],[':','stockSepColon']];
const BADGE_WHERE=[['enrolled_kiosks','badgeWhereKiosks'],['any_device','badgeWhereAnyDevice']];
const SUP_LOOKUP_RATE=[['5','optPerMinute',{n:5}],['10','optPerMinute',{n:10}],['20','optPerMinute',{n:20}],['60','optPerMinute',{n:60}],['120','optPerMinute',{n:120}]];
// #2571 — a US space's own longer retention (workspace setting
// retention.us_years, 0..30 years; it extends the rule, never shortens it).
const RET_US_YEARS=[['0','retUsRule'],['5','optYears',{n:5}],['6','optYears',{n:6}],['7','optYears',{n:7}],['10','optYears',{n:10}]];
// #4291 — how long a quote stays valid (workspace settings
// quotes.default_validity_days 1..365 and quotes.max_validity_days 1..1825).
const QUOTE_VALIDITY=[['14','optDays',{n:14}],['30','optDaysDefault',{n:30}],['60','optDays',{n:60}],['90','optDays',{n:90}],['180','optDays',{n:180}],['365','optOneYear']];
const QUOTE_MAX_VALIDITY=[['90','optDays',{n:90}],['180','optDays',{n:180}],['365','optOneYear'],['730','optYears',{n:2}],['1825','optYears',{n:5}]];
// #2380 — the bank statement import: bank.import_max_bytes (64 KiB..20 MiB),
// bank.import_max_lines (100..20000), bank.match_window_days (1..366).
const BANK_MAX_BYTES=[['1048576','optMegabytes',{n:1}],['5242880','optMegabytes',{n:5}],['10485760','optMegabytes',{n:10}],['20971520','optMegabytes',{n:20}]];
const BANK_MAX_LINES=[['1000','optMovements',{n:1000}],['5000','optMovements',{n:5000}],['10000','optMovements',{n:10000}],['20000','optMovements',{n:20000}]];
const BANK_WINDOW=[['14','optDays',{n:14}],['30','optDays',{n:30}],['60','optDaysDefault',{n:60}],['90','optDays',{n:90}],['180','optDays',{n:180}],['366','optOneYear']];
const DIR_QUERY=[['60','optCharacters',{n:60}],['120','optCharacters',{n:120}],['200','optCharacters',{n:200}]];
const NUMDATE=[['none','numDateNone'],['year','numDateYear'],['year_month','numDateYearMonth']];
const NUMRESET=[['never','numResetNever'],['yearly','numResetYearly'],['monthly','numResetMonthly']];
// #1320 — a number never restarts more often than it prints its date,
// or it would print a number already handed out (the server refuses these pairs).
const RESETS_FOR={none:['never'],year:['never','yearly'],year_month:['never','yearly','monthly']};
const resetsFor=s=>RESETS_FOR[s.numbering.datePart]||['never'];
function numResets(){const ok=resetsFor(S);return NUMRESET.filter(([v])=>ok.includes(v))}
function numResetHint(){return S.numbering.datePart==='year_month'?'':T('numResetHint')}
// #2355 — the VAT tax point: the country's legal rule, the invoice date
// (France's option for the debits) or cash. The app keeps only what the
// seller's country allows.
const VATEXIGIBILITY=[['standard','exigStandard'],['invoice','exigInvoice'],['cash','exigPayment']];
const OUTSIDE=[['charged','outsideCharged','outsideChargedDesc'],['free','outsideFree','outsideFreeDesc'],['walkup_only','outsideWalkup','outsideWalkupDesc'],['off','outsideOff','outsideOffDesc']];
const outsideOpts=()=>OUTSIDE.map(([v,n,d])=>[v,T(n)+' — '+T(d)]);
const outsideName=v=>{const o=OUTSIDE.find(x=>x[0]===v);return o?T(o[1]):''};
const GRAN=[['half_day','granHalfDay'],['full_day','granFullDay'],['hours','granHours'],['minutes_60','granMinutes60'],['minutes_30','granMinutes30'],['minutes_15','granMinutes15'],['minutes_5','granMinutes5'],['flexible','granFlexible']];
const granName=v=>{const g=GRAN.find(x=>x[0]===v);return g?T(g[1]):''};
const LANGS=[['','langSenderApp'],['fr'],['en'],['de'],['es'],['it']];
const langOpts=()=>LANGS.map(([v,k])=>[v,k?T(k):ENDONYMS[v]]);
// #3852 — the paper choices of the country's row: '' follows the country,
// then the papers it allows when there are several; the hint says why when
// there is one only.
const paperName=p=>T(p==='Letter'?'identityPaperLetter':'identityPaperA4');
const paperCountry=()=>COUNTRIES.find(c=>c[0]===(S&&S.country))||['','','','','A4',['A4','Letter']];
const paperOpts=()=>{const c=paperCountry();return[['',T('identityPaperFollows',{paper:paperName(c[4]),country:countryName(c[0])})],...(c[5].length>1?c[5].map(p=>[p,paperName(p)]):[])]};
const paperHint=()=>{const c=paperCountry();return c[5].length>1?T('identityPaperHint'):T(PAYMENT_SLIP_COUNTRIES.includes(c[0])?'identityPaperOnlySlip':'identityPaperOnly',{paper:paperName(c[5][0])})};
// #4497 — what a 0 % VAT rate is (UNCL5305: zero-rated, exempt, outside the scope), and the exemption reason a rate
// of category E or O names: the VATEX codes of deskilo_invoice_model's vatRateExemptionCodes, mirrored here
// (test/lint/vatex_codes_parity_test.dart keeps the two equal). The label and the legal wording are setup texts.
const VAT_ZERO_CATEGORIES=[['Z','vatCatZero'],['E','vatCatExempt'],['O','vatCatOutside']];
const VAT_EXEMPTIONS=[['E','VATEX-EU-79-C','vatex79cLabel','vatex79cText'],['E','VATEX-EU-132','vatex132Label','vatex132Text'],['E','VATEX-EU-143','vatex143Label','vatex143Text'],['E','VATEX-EU-148','vatex148Label','vatex148Text'],['E','VATEX-EU-151','vatex151Label','vatex151Text'],['E','VATEX-EU-309','vatex309Label','vatex309Text'],['O','VATEX-EU-O','vatexOLabel','vatexOLabel']];
const VAT_GROUPS=[['standard','vatGroupStandard'],['intermediate','vatGroupIntermediate'],['reduced','vatGroupReduced'],['super_reduced','vatGroupSuperReduced'],['zero','vatGroupZero'],['exempt','vatGroupExempt'],['not_subject','vatGroupNotSubject'],['deposit','vatGroupDeposit'],['excise','vatGroupExcise']];
// ISO weekday numbers; the short names come from the browser, in the page language.
const WD=['1','2','3','4','5','6','7'];
function weekdayName(v){try{return new Intl.DateTimeFormat(LANG,{weekday:'short',timeZone:'UTC'}).format(new Date(Date.UTC(2024,0,parseInt(v))))}catch(e){return v}}

// ------------------------------------------------------------------ parameters (WebMCP)
// What an agent may ask about and set: every scalar answer in DEFAULTS, plus
// every switch in FEATURES (those need no row: key, default, REQUIRES and
// words all come from FEATURES, REQUIRES and the catalogue). A row says how
// the answer is worded and checked: [path, label key, kind, options]. Kinds:
// text, bool, enum (options = answers => allowed values, the current
// answers when none are given), int / num (options =
// {min,max}), time, date, color, days, dates. `needs` names the switch that
// makes the question appear in the UI; `secret` hides the value from
// get_answers. A new scalar answer is a row here (or a reasoned entry in
// PARAM_EXCLUDED) — the harness fails otherwise — and no tool changes.
const PARAM_META=[
 ['name','identityName','text'],['environment','identityEnvironment','enum',()=>ENVIRONMENTS.map(x=>x[0])],
 ['country','identityCountry','enum',()=>COUNTRIES.map(c=>c[0])],['currency','identityCurrency','enum',()=>CURRENCIES.slice()],
 ['timezone','identityTimezone','enum',()=>TIMEZONES.slice()],['language','identityLanguage','enum',()=>LANGS.map(x=>x[0])],
 ['paper','identityPaper','enum',()=>['','A4','Letter']],
 ['network.roles','networkRoles','enum',()=>NETWORK_ROLES.map(x=>x[0])],['network.homeUrl','networkHomeUrl','text'],['network.homeKey','networkHomeKey','text'],
 ['address','identityAddress','text'],['brandColor','identityBrandColor','color'],
 ['enrolment.accepting','enrolAccepting','bool'],['enrolment.lifetime','enrolLifetime','enum',()=>ID_LIFETIME.map(x=>x[0])],
 ['enrolment.reconcile','enrolReconcile','enum',()=>ID_RECONCILE.map(x=>x[0])],['enrolment.skew','enrolSkew','enum',()=>ID_SKEW.map(x=>x[0])],
 ['directory.pageSize','dirPageSize','enum',()=>DIR_PAGE.map(x=>x[0])],['directory.queryLength','dirQueryLength','enum',()=>DIR_QUERY.map(x=>x[0])],
 ['quotes.defaultValidity','quoteDefaultValidity','enum',()=>QUOTE_VALIDITY.map(x=>x[0]),{needs:'customerQuotes'}],['quotes.maxValidity','quoteMaxValidity','enum',()=>QUOTE_MAX_VALIDITY.map(x=>x[0]),{needs:'customerQuotes'}],
 ['paymentResend.mollie','resendMollie','enum',()=>RESEND_MOLLIE.map(x=>x[0]),{needs:'moneyTab'}],['paymentResend.paypal','resendPaypal','enum',()=>RESEND_PAYPAL.map(x=>x[0]),{needs:'moneyTab'}],
 ['paymentResend.stripe','resendStripe','enum',()=>RESEND_STRIPE.map(x=>x[0]),{needs:'moneyTab'}],['einvoiceStuck.minutes','einvoiceStuck','enum',()=>EINVOICE_STUCK.map(x=>x[0]),{needs:'moneyTab'}],
 ['federation.retentionHours','fedRetention','enum',()=>FED_RETENTION.map(x=>x[0])],
 ['federation.answerWait','fedAnswerWait','enum',()=>FED_ANSWER_WAIT.map(x=>x[0])],
 ['federation.factBatch','fedFactBatch','enum',()=>FED_FACT_BATCH.map(x=>x[0])],
 ['appSupport.windowDays','appSupportWindow','enum',()=>APP_SUPPORT_WINDOW.map(x=>x[0])],
 // #3732 (K5) — the channels the apps are promised on (platform settings apps.promises_<channel>).
 ['appSupport.promisesWeb','appPromisesWeb','bool'],['appSupport.promisesAndroidPlay','appPromisesAndroidPlay','bool'],['appSupport.promisesAndroidFdroid','appPromisesAndroidFdroid','bool'],
 ['appSupport.promisesIos','appPromisesIos','bool'],['appSupport.promisesMacos','appPromisesMacos','bool'],['appSupport.promisesWindows','appPromisesWindows','bool'],
 ['traceReports.perHour','traceReportsPerHour','enum',()=>TRACE_PER_HOUR.map(x=>x[0])],
 ['traceReports.maxBytes','traceReportMaxBytes','enum',()=>TRACE_MAX_BYTES.map(x=>x[0])],
 ['traceReports.retentionDays','traceReportRetention','enum',()=>TRACE_RETENTION.map(x=>x[0])],
 ['traceTimings.perHour','traceTimingsPerHour','enum',()=>TIMINGS_PER_HOUR.map(x=>x[0])],
 ['traceTimings.minMs','traceTimingMinMs','enum',()=>TIMING_MIN_MS.map(x=>x[0])],
 ['traceTimings.retentionDays','traceTimingsRetention','enum',()=>TIMINGS_RETENTION.map(x=>x[0])],
 ['traceTimings.batchMax','traceTimingsBatchMax','enum',()=>TIMINGS_BATCH.map(x=>x[0])],
 ['inbox.pageSize','inboxPageSize','enum',()=>INBOX_PAGE.map(x=>x[0])],
 ['bi.detailPageSize','biDetailPageSize','enum',()=>BI_DETAIL_PAGE.map(x=>x[0]),{needs:'moneyTab'}],
 ['badgeSecurity.failureLimit','badgeFailureLimit','num',{min:1,max:50}],
 ['badgeSecurity.signinWhere','badgeSigninWhere','enum',()=>BADGE_WHERE.map(x=>x[0]),{needs:'badgeSignIn'}],
 // #3824 — whether a move may leave less than nothing at a place (workspace setting stock.allow_negative).
 ['stock.allowNegative','stockAllowNegative','bool',null,{needs:'stockManagement'}],
 // #4365 — whether goods are sold by weight (workspace setting stock.weighed_goods).
 ['stock.weighedGoods','stockWeighedGoods','bool',null,{needs:'stockManagement'}],
 // #4433 — the place goods sold on an invoice leave from, by its code (workspace setting stock.invoice_sale_place).
 ['stock.invoiceSalePlace','stockInvoiceSalePlace','text',null,{needs:'stockManagement'}],
 // #4492 — the place the till sells from, by its code (workspace setting counter.selling_place); a till can name its own in the app.
 ['counter.sellingPlace','counterSellingPlace','text',null,{needs:'counterReceipts'}],
 // #4293 — the character between the levels of a place address (workspace setting stock.address_separator).
 ['stock.addressSeparator','stockAddressSeparator','enum',()=>STOCK_SEP.map(x=>x[0]),{needs:'stockManagement'}],
 ['stock.tagGrace','stockTagGrace','enum',()=>STOCK_TAG_GRACE.map(x=>x[0]),{needs:'stockTags'}],['stock.repeatedScan','stockRepeatedScan','enum',()=>STOCK_REPEAT.map(x=>x[0]),{needs:'stockScanning'}],['stock.tagReadMax','stockTagReadMax','enum',()=>STOCK_TAG_READ.map(x=>x[0]),{needs:'stockTagReads'}],['stock.tagReadQuantity','stockTagReadQuantity','bool',null,{needs:'stockTagReads'}],
 ['stock.tagMode','stockGroupTagMode','enum',()=>STOCK_TAG.map(x=>x[0]),{needs:'stockItemGroups'}],['stock.countDays','stockGroupCountDays','enum',()=>STOCK_COUNT_DAYS.map(x=>x[0]),{needs:'stockItemGroups'}],['stock.priceRounding','stockGroupRounding','enum',()=>STOCK_ROUNDING.map(x=>x[0]),{needs:'stockItemGroups'}],
 ['counter.fiscalObligation','counterFiscal','enum',()=>COUNTER_FISCAL.map(x=>x[0]),{needs:'counterReceipts'}],
 ['menu.staffFirst','menuStaffFirst','enum',()=>MENU_STAFF_FIRST.map(x=>x[0]),{needs:'mainActivitiesOrder'}],['menu.memberFirst','menuMemberFirst','enum',()=>MENU_MEMBER_FIRST.map(x=>x[0]),{needs:'mainActivitiesOrder'}],['sessions.opensDays','sessionsOpens','enum',()=>SESSION_OPENS.map(x=>x[0]),{needs:'sessions'}],['sessions.closesMinutes','sessionsCloses','enum',()=>SESSION_CLOSES.map(x=>x[0]),{needs:'sessions'}],['sessions.cancelHours','sessionsCancel','enum',()=>SESSION_CANCEL.map(x=>x[0]),{needs:'sessions'}],['sessions.lateCost','sessionsLateCost','enum',()=>SESSION_COST.map(x=>x[0]),{needs:'sessions'}],['sessions.noShowCost','sessionsNoShowCost','enum',()=>SESSION_COST.map(x=>x[0]),{needs:'sessions'}],['sessions.maxPlaces','sessionsMaxPlaces','enum',()=>SESSION_PLACES.map(x=>x[0]),{needs:'sessions'}],['sessions.promoteUntilMinutes','sessionsPromote','enum',()=>SESSION_PROMOTE.map(x=>x[0]),{needs:'sessions'}],['sessions.offerHoldMinutes','sessionsOfferHold','enum',()=>SESSION_HOLD.map(x=>x[0]),{needs:'sessions'}],['sessions.minParticipants','sessionsMinimum','enum',()=>SESSION_MINIMUM.map(x=>x[0]),{needs:'sessions'}],['sessions.minCheckHours','sessionsMinCheck','enum',()=>SESSION_MIN_CHECK.map(x=>x[0]),{needs:'sessions'}],['sessions.waitingList','sessionsWaitingList','bool',null,{needs:'sessions'}],['counter.blindCount','counterBlind','bool',null,{needs:'counterTillSessions'}],['counter.byDenomination','counterByDenomination','bool',null,{needs:'counterTillSessions'}],['counter.paidOutLimit','counterPaidOutLimit','enum',()=>COUNTER_LIMIT.map(x=>x[0]),{needs:'counterTillSessions'}],['counter.offlineMinutes','counterOfflineMinutes','enum',()=>COUNTER_OFFLINE_MINUTES.map(x=>x[0]),{needs:'counterOfflineCash'}],['counter.offlineSales','counterOfflineSales','enum',()=>COUNTER_OFFLINE_SALES.map(x=>x[0]),{needs:'counterOfflineCash'}],['counter.offlineTolerance','counterOfflineTolerance','enum',()=>COUNTER_OFFLINE_TOLERANCE.map(x=>x[0]),{needs:'counterOfflineCash'}],['counter.documentChannel','counterChannel','enum',()=>COUNTER_CHANNEL.map(x=>x[0]),{needs:'counterReceipts'}],['counter.customerless','counterCustomerless','enum',()=>COUNTER_CUSTOMERLESS.map(x=>x[0]),{needs:'counterReceipts'}],['counter.layoutMaxCells','counterLayoutMaxCells','enum',()=>COUNTER_LAYOUT_CELLS.map(x=>x[0]),{needs:'counterTillLayout'}],['counter.layoutCashierReorder','counterLayoutCashierReorder','bool',null,{needs:'counterTillLayout'}],['counter.maxDiscount','counterMaxDiscount','enum',()=>COUNTER_MAX_DISCOUNT.map(x=>x[0]),{needs:'counterTillSessions'}],['counter.terminalPairMinutes','counterTerminalPairMinutes','enum',()=>COUNTER_PAIR_MINUTES.map(x=>x[0]),{needs:'counterEmbeddedTerminal'}],['counter.terminalPairAttempts','counterTerminalPairAttempts','enum',()=>COUNTER_PAIR_ATTEMPTS.map(x=>x[0]),{needs:'counterEmbeddedTerminal'}],['counter.terminalOperatorMinutes','counterTerminalOperatorMinutes','enum',()=>COUNTER_OPERATOR_MINUTES.map(x=>x[0]),{needs:'counterEmbeddedTerminal'}],
 ['stock.cycleHighValue','stockCycleHighValue','enum',()=>STOCK_CYCLE_VALUE.map(x=>x[0]),{needs:'stockCycleCounts'}],['stock.cycleOverdue','stockCycleOverdue','enum',()=>STOCK_CYCLE_OVERDUE.map(x=>x[0]),{needs:'stockCycleCounts'}],['stock.expiryHorizon','stockExpiryHorizon','enum',()=>STOCK_EXPIRY_HORIZON.map(x=>x[0]),{needs:'stockExpiryReport'}],
 ['supplierLookup.timeout','supLookupWait','enum',()=>SUP_LOOKUP_WAIT.map(x=>x[0])],
 ['supplierLookup.perMinute','supLookupRate','enum',()=>SUP_LOOKUP_RATE.map(x=>x[0])],
 ['retention.usYears','retUsYears','enum',()=>RET_US_YEARS.map(x=>x[0])],
 ['bank.maxBytes','bankMaxBytes','enum',()=>BANK_MAX_BYTES.map(x=>x[0]),{needs:'bankImport'}],
 ['bank.maxLines','bankMaxLines','enum',()=>BANK_MAX_LINES.map(x=>x[0]),{needs:'bankImport'}],
 ['bank.matchWindow','bankMatchWindow','enum',()=>BANK_WINDOW.map(x=>x[0]),{needs:'bankImport'}],
 ['records.hostingCountry','recordsHostingCountry','enum',()=>['',...COUNTRIES.map(c=>c[0])]],['records.craReference','recordsCraReference','text'],['region.currency','regionCurrency','enum',REGION_CURRENCIES],['region.country','regionCountry','enum',()=>COUNTRIES.map(c=>c[0])],['region.locale','regionLocale','enum',()=>FORMAT_LOCALES.slice()],['region.weekStart','regionWeekStart','enum',()=>WEEK_START.map(x=>x[0])],['map.tiles','mapTiles','text'],['map.geocoder','mapGeocoder','text'],
 ['whatsapp','membersWhatsapp','text',null,{needs:'whatsappIntegration'}],
 ['weekdays','availOpenDays','days'],
 ['granularity','availGranularity','enum',(s=S)=>(on('workingHours',s)?GRAN:GRAN.filter(([v])=>v==='half_day'||v==='full_day')).map(x=>x[0])],
 ['dayStart','availDayStart','time'],['boundary','availBoundary','time'],['dayEnd','availDayEnd','time'],['closures','availClosures','dates'],
 ['halfDayHours','availHalfDayHours','num',{min:0}],['fullDayHours','availFullDayHours','num',{min:0}],
 ['deskOpacity','planDeskOpacity','int',{min:20,max:100}],
 ['horizonDays','availHorizon','enum',()=>HORIZON.map(x=>x[0])],['seriesDays','availSeries','enum',()=>SERIES.map(x=>x[0])],['minDuration','availMinDuration','enum',()=>DURATIONS.map(x=>x[0])],['maxDuration','availMaxDuration','enum',()=>DURATIONS.map(x=>x[0])],
 ['policies.allowPast','availAllowPast','bool',null,{needs:'bookingPolicies'}],['policies.adminCheckout','availAdminCheckout','bool',null,{needs:'bookingPolicies'}],
 ['policies.outsideHours','availOutsideHours','enum',()=>OUTSIDE.map(x=>x[0]),{needs:'bookingPolicies'}],
 ['policies.simultaneous','availSimultaneous','int',{min:1},{needs:'bookingPolicies'}],
 ['policies.legendProfile','availLegendProfile','enum',()=>['full','simple'],{needs:'bookingPolicies'}],
 ['invites.fr','membersInvites','text'],['invites.en','membersInvites','text'],['invites.de','membersInvites','text'],['invites.es','membersInvites','text'],['invites.it','membersInvites','text'],
 ['einvoice.url','einvoiceUrl','text'],['einvoice.token','einvoiceToken','text',null,{secret:true}],['einvoice.header','einvoiceHeader','text'],['einvoice.field','einvoiceField','text'],
 ['einvoice.uatUrl','einvoiceUatUrl','text'],['einvoice.uatToken','einvoiceUatToken','text',null,{secret:true}],['einvoice.devUrl','einvoiceDevUrl','text'],['einvoice.devToken','einvoiceDevToken','text',null,{secret:true}],
 ['einvoice.customerUrl','einvoiceCustomerUrl','text'],['einvoice.customerToken','einvoiceCustomerToken','text',null,{secret:true}],['einvoice.customerHeader','einvoiceCustomerHeader','text'],['einvoice.customerField','einvoiceCustomerField','text'],
 ['vatPeriod','legalVatPeriod','enum',()=>VATPERIOD.map(x=>x[0])],
 ['landTax.option','legalOptionToTax','bool'],['landTax.date','legalOptionDate','date'],['landTax.ref','legalOptionRef','text'],['landTax.bare','legalBareLetting','bool'],['landTax.qst','legalQstNumber','text'],['landTax.quick','legalQuickMethod','bool'],
 ['freeLevel','billingFreeLevel','bool'],
 ['pay.iban','payIbanIntl','text'],['pay.qr_iban','payQrIban','text'],['pay.reference','payReference','text'],['pay.wero','payWero','text'],['pay.lydia','payLydia','text'],['pay.wise','payWise','text'],
 ['businessKind','identityBusinessKind','enum',()=>['coworking','studio','practice','salon','freelancer','shop','service']],
 // #4365 — the type of shop a business of the kind shop is (workspace setting business.shop_type).
 ['business.shopType','businessShopType','enum',()=>SHOP_TYPES.map(x=>x[0])],
 ['org','legalOrg','enum',()=>['association','company']],['customerCapacity','legalCustomerCapacity','enum',()=>['','business','consumer']],
 ['vatRegime','legalVatRegime','enum',()=>['not_subject','exempt','registered']],['vatExigibility','legalVatExigibility','enum',()=>VATEXIGIBILITY.map(x=>x[0])],
 ['numbering.prefix','fieldPrefix','text'],['numbering.datePart','colDate','enum',()=>NUMDATE.map(x=>x[0])],['numbering.digits','fieldDigits','int',{min:1}],
 ['numbering.reset','numReset','enum',(s=S)=>resetsFor(s)],
 ['memberNumbering.prefix','fieldPrefix','text'],['memberNumbering.digits','fieldDigits','int',{min:1}],
 ['regNumber','legalRegNumber','text'],['vatId','legalVatId','text'],['exemption','legalExemption','text'],['street','fieldStreet','text'],['postal','fieldPostal','text'],['city','fieldCity','text'],['subdivision','fieldRegion','text'],
 ['mentions.legalForm','mentionLegalForm','text'],['mentions.legalFormCode','mentionLegalFormCode','enum',(s=S)=>['',...legalFormList(s).map(e=>e[0])]],['mentions.shareCapital','mentionShareCapital','int',{min:0}],['mentions.terms','mentionTerms','text'],['mentions.penalty','mentionPenalty','text'],['mentions.recovery','mentionRecovery','text'],['mentions.escompte','mentionEscompte','text'],['mentions.insurance','mentionInsurance','text'],['mentions.special','mentionSpecial','text'],
 ['reminders.levels','dunningLevels','int',{min:0},{needs:'dunning'}],['reminders.firstDays','dunningFirstDays','int',{min:0},{needs:'dunning'}],['reminders.betweenDays','dunningBetweenDays','int',{min:0},{needs:'dunning'}],
 ['reminders.automatic','dunningAutomatic','bool',null,{needs:'paymentReminders'}],
 ['validation.required','rolesRequired','int',{min:1}],['validation.ownerSignOff','rolesOwnerAlways','bool'],
 ['autoValidate.owner','rolesAutoOwner','bool'],['autoValidate.admin','rolesAutoAdmin','bool'],
];
// #4535 — the legal forms of the country, the same list the app offers (window.SETUP_REGISTRY.legalForms, generated from the
// jurisdiction add-ons): [code, abbreviation, national name, takes a share capital, association]. A country without a list keeps the free text.
function legalFormList(s=S){return (window.SETUP_REGISTRY.legalForms||{})[s.country]||[]}
// The mention an invoice prints, composed as the app composes it: the abbreviation, then the share capital in the seller's language
// (the page's own: a legal form is a national term, SARL stays SARL). With no form picked it is the text typed.
function legalMention(s=S){
 const m=s.mentions,e=legalFormList(s).find(x=>x[0]===m.legalFormCode);
 if(!e)return m.legalForm||'';
 const units=m.shareCapital===''||m.shareCapital==null?NaN:parseInt(m.shareCapital,10);
 if(!e[3]||!(units>=0))return e[1];
 let amount=String(units);
 try{amount=new Intl.NumberFormat(LANG,{style:'currency',currency:s.currency||'EUR',maximumFractionDigits:0}).format(units)}catch(x){}
 return (window.SETUP_REGISTRY.legalFormPhrases[LANG]||window.SETUP_REGISTRY.legalFormPhrases.en).replace('{form}',e[1]).replace('{amount}',amount)}
// #4535 — the legal form: picked from the country's list, the capital beside it and the mention as an invoice prints it; the text
// is typed only for a form the list lacks ("Other") or in a country with no list.
function legalFormInputs(){
 const list=legalFormList();
 if(!list.length)return [input(T('mentionLegalForm'),'mentions.legalForm',T('mentionLegalFormHint'))];
 const e=list.find(x=>x[0]===S.mentions.legalFormCode);
 const out=[selectEl(T('mentionLegalFormCode'),'mentions.legalFormCode',[['',T('mentionLegalFormOther')],...list.map(x=>[x[0],x[1]+' — '+x[2]])],'',v=>{if(!list.some(x=>x[0]===v&&x[3]))set('mentions.shareCapital','')},'legal')];
 if(e&&e[3])out.push(input(T('mentionShareCapital',{currency:S.currency}),'mentions.shareCapital','','number','','legal'));
 out.push(e?h('p',{class:'hint'},T('mentionLegalFormPrinted',{mention:legalMention()})):input(T('mentionLegalForm'),'mentions.legalForm',T('mentionLegalFormHint')));
 return out}
// #3904 — the answers marked secret (the e-invoice tokens) stay in this tab:
// what the page keeps in the browser's storage carries them empty, so after a
// reload they are not set until typed again or imported from the file.
const SECRET_PATHS=PARAM_META.filter(m=>m[4]&&m[4].secret).map(m=>m[0]);
function persistable(s){
 if(!s||typeof s!=='object')return s;
 const out=JSON.parse(JSON.stringify(s));
 for(const path of SECRET_PATHS){const keys=path.split('.');const last=keys.pop();
  const o=keys.reduce((a,k)=>a&&typeof a==='object'?a[k]:undefined,out);
  if(o&&typeof o==='object'&&last in o)o[last]=''}
 return out}
// Answers kept by an earlier version of the page lose their secrets before
// the page reads them.
try{const kept=localStorage.getItem(LS);if(kept)localStorage.setItem(LS,JSON.stringify(persistable(JSON.parse(kept))))}catch(e){}
// Answers the tools do not set one by one, and why. Lists of records
// (floor plan, members, tariffs, rates) and the permission matrix are
// edited in the UI; the VAT rates are offered through seedVatRates.
const PARAM_EXCLUDED={
 sites:'collection',levels:'collection',accessories:'collection',services:'collection',tiers:'collection',subLevels:'collection',packages:'collection',
 vatRates:'collection',members:'collection',perms:'collection',permsV:'internal',domains:'collection',features:'switches',
 journey:'the plain questions (#2868): one answer sets every level through its rules, which one answer at a time cannot express; the switches they tick are offered one by one',
 'mentions.register':'no question of its own in the UI (the registration number is regNumber)','landTax.facilities':'no question of its own in the UI yet','pay.paypal_me':'unlabelled in the UI','pay.bank_name':'unlabelled in the UI',
 'pay.account_number':'unlabelled in the UI','pay.bank_code':'unlabelled in the UI','pay.bic':'unlabelled in the UI',
};

// ------------------------------------------------------------------ help
// #2331 — where each answer lands. 'import': the app applies it when the
// file is imported. 'app': the import cannot carry it, so it is typed in the
// app. 'file': written into the file for your records and for this page,
// never read by the app (secrets never travel). Keyed by the answer's path;
// what is not listed is applied by the import. The review step lists every
// 'app' and 'file' answer as what remains to do in the app.
const DEST={businessKind:'app',business:'app',name:'app',environment:'app',network:'app',enrolment:'app',directory:'app',federation:'app',inbox:'app',supplierLookup:'app',badgeSecurity:'app',stock:'app',retention:'app',bank:'app',quotes:'app',records:'app',map:'app',region:'app',bi:'app',members:'app',einvoice:'file'};
const DEST_TEXT={import:['destImport','destImportHint'],app:['destApp','destAppHint'],file:['destFile','destFileHint']};
const destOf=path=>DEST[String(path||'').split('.')[0]]||'import';
// Where each answer lives in the app, and the guide section that explains it
// (an anchor id of docs/guide, which is the section's id on the guide site).
const HELP={
 identity:['helpAppIdentity','user.space.overview'],
 region:['helpAppRegion','user.workspace.settings.currency-timezone'],
 language:['helpAppLanguage','user.workspace.settings.language'],
 paper:['helpAppPaper','user.workspace.settings.paper'],
 features:['helpAppFeatures','user.features.processes'],
 businessKind:['helpAppBusinessKind','user.workspace.settings.business-kind'],
 availability:['helpAppAvailability','user.workspace.availability.open-weekdays'],
 hours:['helpAppHours','user.workspace.availability.working-hours'],
 booking:['helpAppBooking','user.workspace.availability.policies'],
 limits:['helpAppLimits','user.workspace.availability.limits'],
 plan:['helpAppPlan','user.space.editor.rooms'],
 whole:['helpAppWhole','user.reserve.whole-space'],
 tags:['helpAppTags','user.badges.nfc'],
 billing:['helpAppBilling','user.money.billing.fee-bands'],
 packages:['helpAppPackages','user.money.billing.packages'],
 services:['helpAppServices','user.money.services.overview'],
 supplyClass:['helpAppServices','user.money.services.supply'],
 pay:['helpAppPay','user.money.payments.methods'],
 online:['helpAppOnline','user.money.payments.provider'],
 legal:['helpAppLegal','user.money.legal.identity'],
 vat:['helpAppVat','user.money.vat.regime'],
 einvoice:['helpAppEinvoice','user.money.einvoice.overview'],
 dunning:['helpAppDunning','user.money.reminders.rules'],
 roles:['helpAppRoles','user.roles.matrix'],
 validation:['helpAppValidation','user.validation.overview'],
 members:['helpAppMembers','user.members.list'],
 invites:['helpAppInvites','user.members.invite'],
 whatsapp:['helpAppWhatsapp','user.workspace.settings.whatsapp-group'],
 kiosk:['helpAppKiosk','user.kiosk.mode'],
 privacy:['helpAppPrivacy','user.privacy.visibility'],
 consent:['helpAppConsent','user.privacy.consent'],
 negotiations:['helpAppNegotiations','user.members.negotiation'],
 supplies:['helpAppSupplies','user.money.expense'],
 scheduled:['helpAppScheduled','user.money.expenses.schedule'],
 faces:['helpAppFaces','user.money.overview'],
 reminders_auto:['helpAppRemindersAuto','user.money.reminders.automatic'],
 documents:['helpAppDocuments','user.documents.add'],
 messages:['helpAppMessages','user.collaborate.messages'],
 calendar:['helpAppCalendar','user.reserve.calendar'],
 scopes:['helpAppScopes','user.validation.who-may'],
 template:['helpAppTemplate','user.money.reports.invoice-template'],
};
// A feature's own guide section, shown right on its row (features step + summary).
const FEATURE_HELP={calendarTab:'calendar',calendarHub:'calendar',eventsTab:'validation',moneyTab:'faces',financeFaces:'faces',
 services:'services',accessorySupplements:'services',onlinePayments:'online',invoicing:'dunning',invoicePdfTemplate:'template',
 dunning:'dunning',paymentReminders:'reminders_auto',supplyExpenses:'supplies',scheduledExpenses:'scheduled',priceNegotiations:'negotiations',
 validationScopes:'scopes',memberNotifications:'messages',membersDirectory:'whatsapp',whatsappIntegration:'whatsapp',
 documents:'documents',kioskMode:'kiosk',nfcBadges:'tags',qrBadges:'kiosk',badgeSignIn:'kiosk',kioskMemberPhotos:'kiosk',
 nfcSeatTags:'tags',spaceQrCodes:'whole',levelBooking:'whole',adminLevelAssign:'whole',bookingPolicies:'booking',
 workingHours:'availability',roleManagement:'roles',roleAssignment:'roles',coOwner:'roles',deletionRequests:'validation',
 vatManagement:'vat',vatDeclarations:'vat',einvoiceCustomerDelivery:'einvoice',memberReports:'faces',
 regionalFormats:'region',dataAccessLog:'privacy',memberDataExport:'privacy',privacyRecords:'privacy',planMemberPhotos:'plan',planObjectDelete:'plan',planDecor:'plan'};
const STEP_HELP={identity:'identity',levels:'features',features:'features',availability:'availability',plan:'plan',billing:'billing',services:'services',pay:'pay',accounting:'pay',legal:'legal',roles:'validation',members:'members',summary:'features',review:'identity'};
// The guide section a ? or ⓘ opens, as [app location key, anchor]: the
// answer's own (HELP), else its feature's (FEATURE_HELP), else its step's
// (STEP_HELP).
function helpAnchorFor({step,feature,key}){const k=[key,FEATURE_HELP[feature],STEP_HELP[step]].find(x=>x&&HELP[x]);return k?HELP[k]:null}
