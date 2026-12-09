<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/readme/hero-dark.svg">
  <img src="docs/readme/hero-light.svg" alt="DesKilo — your space, working together. Configurable business management, commerce, bookings and shared finances." width="100%">
</picture>

<br>

**[Discover DesKilo](https://fdittgen-png.github.io/deskilo/welcome/)** &nbsp;·&nbsp; **[Try the demo](https://fdittgen-png.github.io/deskilo/)** &nbsp;·&nbsp; **[User guide](https://fdittgen-png.github.io/deskilo/guide/en.html)** &nbsp;·&nbsp; **[Build your own space](https://fdittgen-png.github.io/deskilo/guide/setup-en.html)** &nbsp;·&nbsp; [Releases](https://github.com/fdittgen-png/deskilo/releases) &nbsp;·&nbsp; [Roadmap](https://github.com/fdittgen-png/deskilo/issues?q=is%3Aissue+is%3Aopen+label%3Aepic)

[![Quality checks](https://img.shields.io/github/actions/workflow/status/fdittgen-png/deskilo/quality.yml?branch=master&label=quality&style=flat-square)](https://github.com/fdittgen-png/deskilo/actions/workflows/quality.yml) [![License: AGPL v3](https://img.shields.io/badge/license-AGPL--3.0--or--later-0f766e?style=flat-square)](LICENSE) [![Flutter](https://img.shields.io/badge/Flutter-3.47.5-2e3d5c?style=flat-square&logo=flutter&logoColor=white)](https://flutter.dev) [![Dart](https://img.shields.io/badge/Dart-3.12.2-2e3d5c?style=flat-square&logo=dart&logoColor=white)](https://dart.dev) ![Languages](https://img.shields.io/badge/EN_·_FR_·_DE_·_ES_·_IT-d32f2f?style=flat-square) ![Status](https://img.shields.io/badge/status-beta-e0902c?style=flat-square)

<a href="https://fdittgen-png.github.io/deskilo/welcome/"><img alt="Discover DesKilo — the project's home page" src="https://img.shields.io/badge/Home%20page-0f766e?style=for-the-badge&logo=googlechrome&logoColor=white"></a> <a href="https://fdittgen-png.github.io/deskilo/"><img alt="Open the web app" src="https://img.shields.io/badge/Web%20app-1b2236?style=for-the-badge&logo=googlechrome&logoColor=white"></a> <a href="https://play.google.com/apps/testing/de.deskilo.app"><img alt="Join the Android closed test" src="https://img.shields.io/badge/Android%20closed%20test-1b2236?style=for-the-badge&logo=googleplay&logoColor=white"></a> <a href="https://testflight.apple.com/join/RgFX9zBe"><img alt="Join the iPhone beta on TestFlight" src="https://img.shields.io/badge/TestFlight%20beta-1b2236?style=for-the-badge&logo=apple&logoColor=white"></a>

</div>

<br>

> **Run your business, your way.** DesKilo is a configurable open-source business management and ERP platform for small businesses and self-organized communities, combining commerce, stock, bookings, finances and personal workspace access. Coworking remains a first-class use case.

<br>

## Philosophy: independent businesses, connected people

DesKilo starts from a simple principle: people should be able to work, trade, share resources and cooperate without surrendering control of their business, data or identity. A business should adapt its software to its operations, not adapt its operations to its software.

| Principle | How DesKilo translates it into software |
|---|---|
| One person, many roles | **Me Space** connects a person's memberships, bookings, communications and financial relationships across businesses and connected servers, without merging business permissions. |
| A business is not a building | A workspace represents a business; sites and bookable resources represent its physical operations. Organizations can connect businesses in different countries and currencies. |
| Configure rather than fork | Business kinds, feature dependencies, roles, reference data and setup guidance let operators choose relevant processes without requiring every module. |
| Connect the real economy | Booking, classes, purchasing, stock, sales, invoicing and payments belong to related business workflows rather than isolated applications. |
| Transparency and accountability | Shared financial records, approvals, audit history, server-enforced permissions and explicit data-integrity contracts protect consistency and responsibility. |
| Independence and accessibility | AGPL source, self-hosting or hosted deployment, multilingual cross-platform clients and explicit privacy controls reduce dependence on a single vendor. |
| Open to devices and assistants | Device integration and MCP/WebMCP extend the same business workflows; permissions and validation remain authoritative on the server. |

### Who is it for?

- **Stores:** grocery stores, village groceries, convenience stores, independent shops and specialty retailers.
- **Independent professionals:** freelancers, consultants, teachers and practitioners.
- **Classes and appointments:** yoga, gymnastics, fitness, language lessons, courses, massage and wellness studios.
- **Shared and rented resources:** coworking, office and room rentals, parking and associations.
- **Organizations:** businesses with multiple sites or related businesses across countries.

For example, an independent yoga teacher may operate a business, teach for a studio, rent a coworking desk and receive payments from customers. Me Space is the personal point of continuity, while each business retains its own configuration, records and access rules. These scenarios describe the product model; verify individual workflow availability in the current [process catalogue](docs/design/process-catalogue.md) and [capability evidence](docs/product/CAPABILITIES.md).

Connected retail workflows include till sessions, inventory, receiving, labels and device pairing. ESP32 firmware, Wi-Fi electronic price tags and specific peripherals must be qualified by their implementation and hardware-validation status, not assumed production-ready.

## Three questions, answered

<table>
<tr>
<td width="33%" valign="top" align="center">
<img src="docs/readme/icon-plan.svg" width="56" alt=""><br>
<h3>Where can I work?</h3>
A live floor plan shows every place and who holds it, for any day. Book a half-day, a desk or a whole room; check in and out.
</td>
<td width="33%" valign="top" align="center">
<img src="docs/readme/icon-wallet.svg" width="56" alt=""><br>
<h3>What do I owe?</h3>
One transparent ledger per member: subscription, extra use, shared expenses and payments — the same figures for the member and for whoever runs the space.
</td>
<td width="33%" valign="top" align="center">
<img src="docs/readme/icon-roles.svg" width="56" alt=""><br>
<h3>Who needs to approve this?</h3>
Roles, invitations and confirmations by the people the community named, with a history of every decision.
</td>
</tr>
</table>

<p align="center">
  <img src="docs/readme/screens.jpg" alt="The DesKilo demo workspace: a member's home, the day view of the floor plan, decisions waiting for confirmation and a monthly statement." width="100%">
  <br>
  <sub>The demo workspace <em>Atelier du Marché</em> — every person and every figure is invented.</sub>
</p>

## Business and community capabilities

<table>
<tr>
<td width="33%" valign="top">
<img src="docs/readme/icon-plan.svg" width="44" alt=""><br>
<b>Find and book a place</b><br>
Visual floor plans, live occupancy, recurring bookings, check-in and check-out, opening hours and closure rules.
</td>
<td width="33%" valign="top">
<img src="docs/readme/icon-wallet.svg" width="44" alt=""><br>
<b>Membership, fairly</b><br>
Plans, allowances, day packages, overage rules and per-member settings; statements, reminders and payments recorded or collected online.
</td>
<td width="33%" valign="top">
<img src="docs/readme/icon-documents.svg" width="44" alt=""><br>
<b>Documents that look right</b><br>
Invoices and corrections, VAT, PDF statements and reports, accounting exports and a designer for your own layouts.
</td>
</tr>
<tr>
<td width="33%" valign="top">
<img src="docs/readme/icon-tune.svg" width="44" alt=""><br>
<b>Run it your way</b><br>
A floor-plan editor, modules with declared dependencies, wording, colours and a pattern that tell your space apart, configuration import and export.
</td>
<td width="33%" valign="top">
<img src="docs/readme/icon-network.svg" width="44" alt=""><br>
<b>Be found, find others</b><br>
A shared directory and map where a space publishes a page on purpose; one personal account (<em>Me</em>) across all your spaces, on this server and on servers you connect.
</td>
<td width="33%" valign="top">
<img src="docs/readme/icon-chat.svg" width="44" alt=""><br>
<b>Talk, privately</b><br>
A messenger in <em>Me</em>: conversations, groups, references to bookings and invoices, message requests, a block list and a visibility matrix you control.
</td>
</tr>
</table>

Also: a members directory, QR/NFC check-in and kiosk mode for a wall tablet, business analytics, reminders and push notifications. Availability depends on the workspace's configuration, device capabilities and connected services.

## Business workflows beyond coworking

| Workflow | Implemented scope (configuration and permissions apply) |
|---|---|
| Retail and counter sales | Till sessions, cash counts, receipts, configurable till layouts, cash-only offline sales and supported network receipt printers. |
| Goods and inventory | Items and groups, units and conversions, receiving, transfers, returns, counts, reorder points, lots, expiry and barcode/tag tracking. |
| Purchasing | Suppliers, purchase orders, deliveries, supplier bills, foreign-currency purchases and payables. |
| Sales and services | Catalogue, promotions, sales orders, invoices, credit notes, deliveries and service sessions (classes, appointments and courses). |
| Organizations | A head business and houses with their own country and currency rules; personal access remains distinct from business permissions. |

These are beta capabilities described in the [generated process catalogue](docs/design/process-catalogue.md), not a claim of production readiness or fiscal certification. Device pairing does not establish that a particular embedded terminal is ready for production. Validate hardware, payment providers and statutory workflows independently.

## From idea to first business workflow

<table>
<tr>
<td width="33%" valign="top">
<h3>1 · Look around</h3>
Open the <a href="https://fdittgen-png.github.io/deskilo/">web app</a> and choose <em>Explore the demo workspace</em>: a fictional community, as owner, administrator or member. Nothing you do there reaches a server.
</td>
<td width="33%" valign="top">
<h3>2 · Build your space</h3>
Follow the <a href="https://fdittgen-png.github.io/deskilo/guide/setup-en.html">Setup Guide</a>: choose a business kind, configure its relevant processes, roles and reference data, and add sites or resources when needed.
</td>
<td width="33%" valign="top">
<h3>3 · Invite people</h3>
Share the workspace ID or a QR code. Invite the relevant people and test the first business workflow: a booking, class, purchase or sale, depending on configuration. The <a href="https://fdittgen-png.github.io/deskilo/guide/en.html">User Guide</a> covers every screen, by audience.
</td>
</tr>
</table>

The [setup questionnaire](https://fdittgen-png.github.io/deskilo/setup.html) lets a community prepare its booking, membership and governance rules in a browser, with an accountant if it helps, before touching the app.

## Where it runs

| Platform | Status |
|---|---|
| **Web** | Available in the browser. It is the live application: it needs a sign-in and workspace access. *Demo* is a separate, self-contained workspace with no backend behind it. |
| **Android** | [Closed test](https://play.google.com/apps/testing/de.deskilo.app) on Google Play; access depends on tester enrollment. |
| **iPhone / iPad** | [Public beta through TestFlight](https://testflight.apple.com/join/RgFX9zBe). |
| **macOS · Windows** | Build and release workflows are included; installers are attached to [releases](https://github.com/fdittgen-png/deskilo/releases). |

## Your data, your instance — or the shared one

DesKilo's schema, access policies, server functions and client code are in this repository. There are two ways to run it, and they can be combined:

<table>
<tr>
<td width="50%" valign="top">
<img src="docs/readme/icon-server.svg" width="44" alt=""><br>
<b>Self-hosted</b><br>
A community uses its own hosted Supabase project, or operates Supabase itself, and points the app at that backend through <b>Settings → Advanced → Server</b>. Its workspaces, members and conversations live on that instance only.
</td>
<td width="50%" valign="top">
<img src="docs/readme/icon-globe.svg" width="44" alt=""><br>
<b>The reference deployment</b><br>
The app's default backend is operated by Florian DITTGEN. Spaces created there can optionally publish a page in the <b>shared directory</b> hosted on it, so people looking for a space can find yours; publishing is an explicit owner action and can be withdrawn. A person who belongs to spaces on several servers can connect them and see them in one <em>Me</em>.
</td>
</tr>
</table>

On either, each profile field has its own default audience, which the person can narrow or widen: name and photo are shown to people who share a space with them, who may start a conversation with them defaults to the same people, and profession and bio, WhatsApp and e-mail, and presence are shown to nobody until the person chooses. In the application, a conversation is readable only by its participants: a business owner or admin role alone opens no one else's conversation. Messages are **not end-to-end encrypted**: whoever operates the server a conversation lives on can technically reach its database. See the [privacy policy](PRIVACY.md) for these roles, and for what an external assistant you connect can receive.

<details>
<summary><b>Privacy, push notifications and costs</b></summary>

<br>

The code includes workspace-scoped server permissions, personal-data export and deletion flows, and access-log features. Hosting location, access management, retention and backups depend on the operator's setup. These controls support privacy-conscious operation; compliance depends on how the instance is configured and used.

Store builds use Firebase Cloud Messaging for push notifications. A separate build without Google services is prepared for F-Droid; whether it is published there yet is stated in one place, the [F-Droid status](docs/guides/fdroid.md#status). See the [privacy policy](https://fdittgen-png.github.io/deskilo/privacy.html) for the project's published data-handling information.

The software is free and stays free: there is no software license fee. Hosting by the author, the reference deployment included, is free for everyone until 31 December 2027. From 1 January 2028 it stays free up to five active subscribers (eight for nonprofits) and is paid above that (planned: from €29 a month on the shared server, from €79 on an isolated project); running your own instance never has a fee. Customisations, including exclusive features, can be commissioned from the author. Your own hosting, payment processing and other external services may have their own costs. The shared directory on the reference deployment is run by one person on a best-effort basis: if you need guarantees about availability or data location, run your own instance.

</details>

## Honest about maturity

DesKilo has substantial implemented functionality and is being refined through dogfooding. It is best suited today to communities **willing to run a pilot**, verify their own workflows and contribute feedback. Public store releases, integration validation, usability and operational hardening remain active work.

<details>
<summary><b>What needs particular care when planning a pilot</b></summary>

<br>

| Area | Current scope |
|---|---|
| **Membership and financial records** | The code includes billing rules, member ledgers, reconciliation, invoice history and database invariants. This is community management software; accounting acceptance needs validation for the operator's own use. |
| **Online payments** | Provider integration code exists for Stripe, PayPal, Mollie and Wero, including hosted checkout and webhook handling. CI runs the real order handler against a local provider stub; live provider reliability is still being validated. Confirm the complete payment and reconciliation flow with your provider before relying on it; recorded payments support pilots in the meantime. |
| **Electronic invoicing and accounting exports** | Structured invoice generation and export code is present. Real provider transmission and acceptance by accounting systems need validation for each intended setup; the project makes no certification claim. |
| **Deployment and recovery** | Instance tooling, migration checks and backup/restore procedures are provided. Running a community instance still requires someone responsible for configuration, upgrades and recovery. |

</details>

Follow the [open issues](https://github.com/fdittgen-png/deskilo/issues?q=is%3Aissue+is%3Aopen) and the [latest quality-check runs](https://github.com/fdittgen-png/deskilo/actions/workflows/quality.yml) for the current state of work and validation.

## Documentation

<table>
<tr>
<td width="33%" valign="top">
<img src="docs/readme/icon-documents.svg" width="44" alt=""><br>
<b><a href="https://fdittgen-png.github.io/deskilo/guide/en.html">User guide</a></b><br>
Every screen, by audience — member, administrator, owner, operator — with screenshots from the demo workspace.<br><sub><a href="https://fdittgen-png.github.io/deskilo/guide/en.html">English</a> · <a href="https://fdittgen-png.github.io/deskilo/guide/fr.html">Français</a> · <a href="https://fdittgen-png.github.io/deskilo/guide/de.html">Deutsch</a> · <a href="https://fdittgen-png.github.io/deskilo/guide/es.html">Español</a> · <a href="https://fdittgen-png.github.io/deskilo/guide/it.html">Italiano</a></sub>
</td>
<td width="33%" valign="top">
<img src="docs/readme/icon-rocket.svg" width="44" alt=""><br>
<b><a href="https://fdittgen-png.github.io/deskilo/guide/setup-en.html">Setup guide</a></b><br>
For a future owner: what is possible, what is necessary and in which order, from the first booking to invoicing.<br><sub><a href="https://fdittgen-png.github.io/deskilo/guide/setup-en.html">English</a> · <a href="https://fdittgen-png.github.io/deskilo/guide/setup-fr.html">Français</a> · <a href="https://fdittgen-png.github.io/deskilo/guide/setup-de.html">Deutsch</a> · <a href="https://fdittgen-png.github.io/deskilo/guide/setup-es.html">Español</a> · <a href="https://fdittgen-png.github.io/deskilo/guide/setup-it.html">Italiano</a></sub>
</td>
<td width="33%" valign="top">
<img src="docs/readme/icon-server.svg" width="44" alt=""><br>
<b><a href="docs/guides/OPERATIONS.md">Operations</a></b><br>
Instance health, backup, restore, upgrades and recovery for whoever runs a server.<br><sub><a href="docs/guides/RELEASING.md">Releasing</a> · <a href="docs/guides/fdroid.md">F-Droid</a></sub>
</td>
</tr>
<tr>
<td width="33%" valign="top">
<img src="docs/readme/icon-network.svg" width="44" alt=""><br>
<b><a href="docs/wiki/Architecture.md">Architecture</a></b><br>
Client structure, the Supabase data model, security and platform choices.
</td>
<td width="33%" valign="top">
<img src="docs/readme/icon-tune.svg" width="44" alt=""><br>
<b><a href="docs/wiki/Implementation.md">Implementation</a></b><br>
Repository layout, code generation, migrations, testing and how to build on every platform.
</td>
<td width="33%" valign="top">
<img src="docs/readme/icon-globe.svg" width="44" alt=""><br>
<b><a href="docs/wiki/Technical-Reference.md">Technical reference</a></b><br>
Versions, dependencies, quality gates, release trains, standards implemented and the decision records.
</td>
</tr>
</table>

<p align="center">
<a href="docs/product/CAPABILITIES.md">Capabilities and evidence</a> &nbsp;·&nbsp; <a href="docs/SPECIFICATION.md">Product specification</a> &nbsp;·&nbsp; <a href="docs/decisions/">Decision records</a> &nbsp;·&nbsp; <a href="https://github.com/fdittgen-png/deskilo/wiki">Project wiki</a>
</p>

## Run or develop your own deployment

A working deployment needs the **full Supabase backend**: PostgreSQL and migrations, Auth, Storage, Realtime and the required Edge Functions. Authentication redirects, service credentials and backups also need configuration.

1. Read [How to run your own server](https://fdittgen-png.github.io/deskilo/guide/en.html#user.backend.how) in the user guide for the in-app wizard and how to point the app at your instance, and the [setup guide](https://fdittgen-png.github.io/deskilo/guide/setup-en.html) for what to decide first. The reference deployment uses hosted Supabase; operating the Supabase platform itself is a separate infrastructure task.
2. Follow [Building & running](docs/wiki/Implementation.md#building--running) for the pinned Flutter setup, localization/code generation and platform build instructions.
3. Connect the client to your instance, configure the workspace, and follow the [operations guide](docs/guides/OPERATIONS.md) for health checks, backup, restore and upgrades.

For a local development backend, the repository supports the Supabase CLI workflow described in [Backend / migrations](docs/wiki/Implementation.md#backend--migrations). Review the [release guide](docs/guides/RELEASING.md) when distributing builds.

<details>
<summary><b>Engineering approach</b></summary>

<br>

The client is organized by feature and uses **Flutter/Dart, Riverpod, Freezed, GoRouter and Material 3**. Supabase supplies Auth, PostgreSQL, Storage and Realtime; Edge Functions handle server-side integrations. A shared client keeps the mobile, browser and desktop experiences in one codebase, while platform capabilities and distribution still require their own validation.

PostgreSQL carries core authorization and consistency rules, including booking conflict protection and financial invariants. This gives concurrent clients a shared source of truth and makes the database part of the application that must be tested and upgraded with care.

The [quality workflow](.github/workflows/quality.yml) is configured to exercise:

- Flutter analysis, tests, localization checks and coverage;
- architecture, accessibility and security checks;
- migration replay onto a fresh database and PostgreSQL authorization/invariant tests;
- competing booking requests, financial reconciliation and webhook idempotency;
- a database backup/restore drill.

The test inventory (`dart run tool/test_inventory.dart`, published with every CI run), [domain invariants](docs/domain/INVARIANTS.md) and [architecture decisions](docs/decisions/) make that work inspectable. Check the latest CI run for actual results on the current commit.

</details>

## Join the project

<table>
<tr>
<td width="72" valign="top"><img src="docs/readme/icon-heart.svg" width="56" alt=""></td>
<td valign="top">

DesKilo is built in the open and there is room for you. **Run a pilot** with your community and tell us what got in the way. **Translate** or improve the guides. **Test** a build on your device. **Write code**: it is issue-first, with focused pull requests, conventional commits and appropriate tests.

Useful bug reports include the app version, platform, relevant workspace rules, reproduction steps and expected behavior, with personal information removed. Read [CONTRIBUTING.md](CONTRIBUTING.md) and the [project rules](docs/AGENT_RULES.md) before starting work.

</td>
</tr>
</table>

<p align="center">
<a href="https://github.com/fdittgen-png/deskilo/issues?q=is%3Aissue+is%3Aopen"><img alt="Browse the open issues" src="https://img.shields.io/badge/Browse%20open%20issues-0f766e?style=for-the-badge&logo=github&logoColor=white"></a> <a href="CONTRIBUTING.md"><img alt="Read the contributing guide" src="https://img.shields.io/badge/Contributing%20guide-1b2236?style=for-the-badge"></a> <a href="https://fdittgen-png.github.io/deskilo/guide/setup-en.html"><img alt="Start your own space" src="https://img.shields.io/badge/Start%20your%20own%20space-d32f2f?style=for-the-badge"></a>
</p>

DesKilo is a sibling project of [Sparkilo](https://github.com/fdittgen-png/tankstellen).

## License

Project-owned documentation is licensed under the same terms as the app; see [Documentation license](DOCUMENTATION-LICENSE.md) for scope and third-party notices.

[AGPL-3.0-or-later](LICENSE) © 2026 Florian DITTGEN. **Anyone who uses, modifies or redistributes the code must credit the author** — keep the copyright notices and show *"Based on DesKilo by Florian DITTGEN"* in the app's legal notices ([additional term, AGPL §7(b)](LICENSE-EXCEPTIONS.md#5-credit-the-author-additional-term-agpl-7b)). It comes with an [app-store exception](LICENSE-EXCEPTIONS.md), a [commercial licence](COMMERCIAL-LICENCE.md) for companies that would rather not publish their changes, and a [trademark policy](TRADEMARK.md) for the name. Free for associations, collectives and individuals; a for-profit company that modifies it either publishes its changes or buys a commercial licence.
