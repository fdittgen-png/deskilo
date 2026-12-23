# Personal space on separate installations: evidence — #3518

Candidate: none yet. The run names its commit, the schema number and the versions of the server functions here.
Rule: this document names roles, never people, and installations by letter, never by address or key.
Scope: one person with a personal project (P) and two independent businesses (W-A and W-B), each on its own hosted
database. Status words are PASS, PARTIAL, FAIL, NOT RUN or BLOCKED. A status is only as strong as the run it names:
a local test, a stand-in or a reading of the code never turns a row into PASS.

**Every row is NOT RUN.** #3518 describes the run and what it needs; it is carried out in the app. The column "Local
test that covers a part" names what the repository proves today with three databases on one machine
(`scripts/topology_stacks.sh`, which refuses any other target). The files are in `test/topology/`, and their cases
carry numbers of their own, SEP-01 to SEP-06, which are not the rows below.

## How a result is written

Replace NOT RUN with the result and add, under the table, one entry per row that was run: the date, the commit, the
platform (web, Android, iPhone or computer), the installation letter that answered, what was expected and what was
seen. For a row about an amount, a booking or a document, name the installation it was read from: a local number
alone does not say which one. In the rows about an outage or an ended sign-in, both businesses must first answer in
the same observation. A failure becomes a step in the package that writes that code.

## Separation

| Row | Scenario | What must be seen | Status | Local test that covers a part |
|---|---|---|---|---|
| SEP-R1 | Register/sign in at P, establish W-A/W-B via current OIDC/PKCE | One canonical registration, independent native sessions/local IDs, no automatic membership/role. Actual token issuer/origin recorded without exposing tokens. | NOT RUN | `three_stacks_test.dart`: three services with distinct keys and independent local accounts (SEP-03). Seeded accounts, no registration and no external sign-in service. |
| SEP-R2 | P profile→W-A booking→return→W-B own invoice/export | Same PersonalContext/session identity remains, no `/server`/root reinitialize; records mutate/read only at intended W, P counts zero. | NOT RUN | `three_stacks_test.dart`: switching keeps the P client, subject and session (SEP-02); P holds no operational row (SEP-01). `booking_http_test.dart`: the host that was targeted is the one written. |
| SEP-R3 | Block all W network traffic after P authenticated, refresh P profile/account/personal chat | P-native functions still work; W data partial/unavailable, no global spinner/sign-out or fake zero. | NOT RUN | `topology_faults_test.dart`: with every W gateway refused, P reads and writes its profile (SEP-04). |
| SEP-R4 | Stall W-A and complete W-B | Healthy results/interactions emitted before stalled timeout, bounded concurrency/singleflight; wrong-source UUID collision absent. | NOT RUN | `topology_faults_test.dart`: W-A stalled, W-B answers while W-A hangs (SEP-02, SEP-04). |
| SEP-R5 | Block P after W has valid #2562 authority proof; direct W operation | Warm operation has zero synchronous P calls and succeeds only while local proof valid; after deadline private W APIs refuse even when Flutter is bypassed or JWT refreshed. | NOT RUN | None on three stacks. |
| SEP-R6 | Replay actual upstream P OAuth token received by W | Denied on every private P table/RPC/Storage/Edge/realtime surface; legitimate first-party P positive succeeds. Effective PUBLIC/default/definer grants checked, not just role-name assertion. | NOT RUN | `three_stacks_test.dart`: a token of one stack is refused by another (SEP-03). No delegated token of a real sign-in service. |
| SEP-R7 | Forge W-A fact for W-B/unlinked subject, replay/reorder/tombstone, partial snapshot | Spoofing refused, stale active cannot revive tombstone, partial pages do not erase people; no raw membership-graph disclosure. | NOT RUN | `three_stacks_test.dart`: a wrong target is refused before any request (SEP-03). No forged or replayed fact. |
| SEP-R8 | Set P chosen-space policy for remote W-A, equal local ID on W-B, expire facts | Correct qualified audience, no local P.members/workspaces; stale facts fail closed for dependent disclosure; accepted P chat remains independent. | NOT RUN | `personal_directory_test.dart`: equal workspace ids are two references; lapsed facts leave the directory partial. |
| SEP-R9 | Enroll permitted W-C/select it from P/create workspace | Existing creation commits at selected W; ordinary owner cannot enroll arbitrary host, P-only creation direct RPC refused; no app redesign/deployment needed just to add conforming W. | NOT RUN | `three_stacks_test.dart`: P refuses a workspace creation, a workspace host accepts it (SEP-06). |
| SEP-R10 | P personal export and W own operational exports; one host down | Correct scoped outputs, no cross-user/personal/W leak or false all-data completeness; no operational clone at P. | NOT RUN | None on three stacks. |
| SEP-R11 | P account switch/W reconnect/source identity changed at same URL during pending IO | Independent epochs fence late data/commands, changed identity quarantined, W failure never replaces P. | NOT RUN | `topology_faults_test.dart`: the account switches, or the host at the same address changes identity, while a W-A read hangs (SEP-05). |
| SEP-R12 | Previous client on new combined backend; new client on legacy source | Additive compatibility and original privacy/identity/history preserved. Unsupported legacy explicitly labelled; it cannot substitute for required conforming split hosts. | NOT RUN | None on three stacks. |

## Journeys

| Row | Scenario | What must be seen | Status | Local test that covers a part |
|---|---|---|---|---|
| JOURNEY-01 | Physical first milestone P→W-A→P→own W-B invoice/export | Correct context/user, actual accessible native output or truthful browser Download requested, immutable financial record. | NOT RUN | `three_stacks_test.dart` (SEP-01, SEP-02), `invoice_receipt_http_test.dart`: issuing under a request id. No screen and no export file. |
| JOURNEY-02 | Zero-membership P account→Discover/account/Messages/My data/guest visit | No dummy W requirement, sensible states, actual personal functions. | NOT RUN | `three_stacks_test.dart`: the own-profile read and write reach P only (SEP-01). |
| JOURNEY-03 | Nonfavorite space→status/prod/test→return | All loaded spaces findable, correct eligibility/environment and stable personal identity. | NOT RUN | None on three stacks. |
| JOURNEY-04 | Public List→Save→optional Map→detail/contact/apply | Save isn't join/publication, provider/private-token boundary, confirmed participation at correct W. | NOT RUN | None on three stacks. |
| JOURNEY-05 | New conversation before typing→eligible remote co-member or empty P group→compose/background/send | Real #2472 P directory/facts, correct P IDs, no empty send/read-mark/duplicate command, accepted chat survives W leave/outage. | NOT RUN | `personal_directory_test.dart`: co-members list each other, a block hides both. No conversation is sent. |
| JOURNEY-06 | P saved audience→edit→concurrent change→review/save/public preview | Qualified remote scope/conflict safety, hidden keys absent, publication separate. | NOT RUN | None on three stacks. |
| JOURNEY-07 | One source outage/expired auth/filter/retry | Honest coverage/stale/unsupported/revoked distinctions, independent P/healthy W, no false zero. | NOT RUN | `topology_faults_test.dart`: one host down, the other reads live (SEP-04). |
| JOURNEY-08 | In-flight action→account/host change→late completion | Cannot affect new principal/target/draft. | NOT RUN | `topology_faults_test.dart`: a late answer never reaches the new account or host (SEP-05). |
| JOURNEY-09 | P sensitive thread or W invoice→native switcher→OAuth/share/permission interruption | Neutral snapshot/current display epoch, P not lost, no stuck cover/replay. | NOT RUN | None on three stacks: it needs a phone. |
| JOURNEY-10 | Supported old/new clients/deep links across separated and combined topologies | Correct declared capability/legacy behavior and source mapping, no default-widen migration or forced re-registration. | NOT RUN | None on three stacks. |

## Rows handed over by the closed issues

| From | What remains to be shown | Status | Local test that covers a part |
|---|---|---|---|
| #2472 | Device, accessibility and screen-reader rows of the new-conversation directory | NOT RUN | `personal_directory_test.dart`: the directory itself, no screen. |
| #2552 | Android predictive Back, keyboard, text scale; iPhone edge-back; browser Back, Forward and reload; the physical navigation run | NOT RUN | None on three stacks. |
| #2553 | My reservations read from P, W-A and W-B; large text, keyboard and screen reader | NOT RUN | `three_stacks_test.dart`: a reservation read reaches the selected W (SEP-03). |
| #2554 | SPACE-01 and CREATE-SPLIT on the three projects; the screen and accessibility matrix; HOME-02, HOME-03, SPACE-02 and SPACE-03 on devices | NOT RUN | `three_stacks_test.dart`: creation is refused at P and accepted at W (SEP-06). |
| #2555 | DISC-SPLIT with participation on the projects; widths 320, 390, 840 and 1440, text at 200 % and screen reader; real map tiles and address search | NOT RUN | None on three stacks. |
| #2556 | MSG-SPLIT and the message rows on devices | NOT RUN | None on three stacks. |
| #2557 | DATA-SPLIT and DATA-02 on three projects; XFILE-01, XFILE-02 and XFILE-03; the physical journey from P to W | NOT RUN | None on three stacks. |
| #2558 | PRIV-SPLIT, PRIV-05 and PRIV-CAS on three projects; accessibility and device rows | NOT RUN | None on three stacks. |
| #2559 | The privacy-cover and life-cycle rows on iPhone and Android; XPRIV-SPLIT | NOT RUN | `topology_faults_test.dart`: a restored app shows its window only to the account that read it (SEP-05). |
| #2561 | Start of the web, Android and iPhone builds, recorded by commit | NOT RUN | None on three stacks. |
| #2562 | The hosted sign-in replay through the interface, and replay and revocation across projects. Needs a test sign-in service, its clients and a consent step. | NOT RUN | `three_stacks_test.dart`: a token of one stack is refused by another (SEP-03). |
| #2563 | A fact produced at W, posted, received and applied at P across real projects; a lapse in real elapsed time; two live W hosts | NOT RUN | `personal_directory_test.dart`: lapsed facts, one W host offline. |
| #2564 | OP-03, after the replay proof of #2562; OP-07 on a phone | NOT RUN | `booking_http_test.dart`: a booking whose answer was lost is recovered once. |
| #2586 (1) | A report image with a real signed-in session: a readable one loads; a forbidden one says "not allowed"; a failure says "could not be read right now" | NOT RUN | None on three stacks: needs the file storage of the W project. |
| #2586 (2) | A report image requested at W-A that arrives after the switch to W-B is never shown or stored under W-B | NOT RUN | `topology_faults_test.dart`: the same rule for a stalled read, not for an image (SEP-05). |

## An installation where everything is in one project

| Row | What must be seen | Status |
|---|---|---|
| Combined | The person's space, booking, invoice and export work as before, with nothing to set up again | NOT RUN |
