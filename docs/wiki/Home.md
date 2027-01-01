<div align="center">

**The DesKilo wiki — use it, understand it, organize its delivery, build it.**

[Interactive studio tour](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/) &nbsp;·&nbsp; [User guide](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/en.html) &nbsp;·&nbsp; [Setup guide](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/setup-en.html) &nbsp;·&nbsp; [Me space and organisations](Me-Space-and-Organisations) &nbsp;·&nbsp; [Architecture](Architecture) &nbsp;·&nbsp; [Technical reference](Technical-Reference) &nbsp;·&nbsp; [Implementation](Implementation)

</div>

> **DesKilo** is free, privacy-conscious, configurable open-source ERP software for freelancers, grocery stores, shops, studios, language schools, coworking, rentals, parking and small organizations with sites in different countries. A workspace represents a business with optional sites and resources; Me Space connects personal activities across businesses. Commerce, stock, bookings, classes, finance and connected devices share configurable workflows. It runs on Android, iPhone, iPad, macOS, Windows and the browser, on a self-hosted backend or the reference deployment operated by Florian DITTGEN. Features and external validation vary; see the capability evidence below.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/diagram-docs-map-dark.svg">
  <img src="images/diagram-docs-map-light.svg" alt="Documentation map: use it through the guide site (user guide, setup guide, demo workspace, in-app setup guide); understand it through the architecture, technical reference, product specification and decision records; build it through the implementation page, contributing, migrations and tests, and the release guide." width="100%">
</picture>

## Use it

The [interactive studio tour](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/) shows how a customer, a teacher and a studio see the same booking. Open an example in the guide to start at the relevant step, then return to the same section.

The user guide and the setup guide live on the **guide site** with five languages each, a section per screen, an audience filter, search, and screenshots from the demo workspace *Atelier du Marché* (every person and figure invented). The same guides open from the **?** buttons inside the app.

<table>
<tr>
<td width="33%" valign="top">
<img src="images/icon-documents.svg" width="44" alt=""><br>
<b><a href="https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/en.html">User guide</a></b><br>
Business and personal workflows by audience — member, customer, practitioner, administrator, owner, operator. <br><sub><a href="https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/en.html">English</a> · <a href="https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/fr.html">Français</a> · <a href="https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/de.html">Deutsch</a> · <a href="https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/es.html">Español</a> · <a href="https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/it.html">Italiano</a></sub>
</td>
<td width="33%" valign="top">
<img src="images/icon-rocket.svg" width="44" alt=""><br>
<b><a href="https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/setup-en.html">Setup guide</a></b><br>
For a future owner: what is possible, what is necessary, in which order. <br><sub><a href="https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/setup-en.html">English</a> · <a href="https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/setup-fr.html">Français</a> · <a href="https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/setup-de.html">Deutsch</a> · <a href="https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/setup-es.html">Español</a> · <a href="https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/setup-it.html">Italiano</a></sub>
</td>
<td width="33%" valign="top">
<img src="images/icon-plan.svg" width="44" alt=""><br>
<b><a href="https://fdittgen-png.github.io/deskilo/">Try it first</a></b><br>
The demo workspace: a fictional community as owner, administrator or member. Nothing you do there reaches a server. <br><sub><a href="https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/setup-en.html">In-app setup guidance</a></sub>
</td>
</tr>
</table>

## Understand it

Every feature serves the philosophy of independent businesses and connected people: **configure operations to suit the business**, **know what you owe or are owed**, **retain control of data and decisions**, and **connect personal activities across businesses without merging their records or permissions**. These pages explain how the product is built to serve them.

<table>
<tr>
<td width="33%" valign="top">
<img src="images/icon-network.svg" width="44" alt=""><br>
<b><a href="Architecture">Architecture</a></b><br>
The system in diagrams: clients, Supabase backend, layers, booking and business workflows, permissions, environments and platforms.
</td>
<td width="33%" valign="top">
<img src="images/icon-globe.svg" width="44" alt=""><br>
<b><a href="Technical-Reference">Technical reference</a></b><br>
Versions, every dependency and why, the server, all quality gates, the release pipeline, the standards implemented, the decision index.
</td>
<td width="33%" valign="top">
<img src="images/icon-wallet.svg" width="44" alt=""><br>
<b><a href="https://github.com/fdittgen-png/deskilo/blob/master/docs/SPECIFICATION.md">Product specification</a></b><br>
What the product is for and what it covers, module by module; delivery status lives in the capabilities manifest.
</td>
</tr>
</table>

## Me space and connected businesses

How one person's **Me** gathers every business they belong to, and how businesses connect (organisations of houses abroad, supplier and teacher links, the public directory), drawn from the Demo's businesses: [Me space and organisations](Me-Space-and-Organisations).

How **My places** is put together, and how the example businesses of a server come to stand there: [My places and the example businesses](My-Places-and-Examples).

## Build it

See [CI and automation](CI-and-Automation) for merge gates, test shards, database checks, releases, artifacts, and troubleshooting.
The Developers documentation covers **project organization as well as technical implementation**. Start with [AI project architecture](AI-Project-Architecture) for the principles, human/agent collaboration, guided delivery cycle, evidence and knowledge flows. Use the [Actor user guide and prompts](Technical-Reference#process-actors-and-role-prompts) to understand each responsibility, prepare an assignment and hand over its result. The [delivery pipeline](Delivery-Pipeline) shows how the team of agents builds and what proved itself, and the [first prompt](Agent-Team-Prompt) starts such a team in any repository. The team runs either in windows on a Mac or from an app with machines in the cloud: [Two ways of working](Two-Ways-of-Working) starts both.

<table>
<tr>
<td width="33%" valign="top">
<img src="images/icon-tune.svg" width="44" alt=""><br>
<b><a href="Implementation">Implementation</a></b><br>
Repository map, the hard rules, building on every platform, migrations, tests, CI and the release trains, step by step.
</td>
<td width="33%" valign="top">
<img src="images/icon-heart.svg" width="44" alt=""><br>
<b><a href="https://github.com/fdittgen-png/deskilo/blob/master/CONTRIBUTING.md">Contributing</a></b><br>
Ways to help — code, tests, translations, documentation, pilots — and how a change travels from issue to merge.
</td>
<td width="33%" valign="top">
<img src="images/icon-server.svg" width="44" alt=""><br>
<b><a href="https://github.com/fdittgen-png/deskilo/blob/master/docs/guides/OPERATIONS.md">Operate it</a></b><br>
Instance health, backup, restore, upgrades and recovery for whoever runs a server.
</td>
</tr>
</table>

## Reference in the repository

| What | Where |
|---|---|
| Product specification | [`docs/SPECIFICATION.md`](https://github.com/fdittgen-png/deskilo/blob/master/docs/SPECIFICATION.md) |
| Capabilities and evidence | [`docs/product/CAPABILITIES.md`](https://github.com/fdittgen-png/deskilo/blob/master/docs/product/CAPABILITIES.md) |
| Architecture decision records | [`docs/decisions/`](https://github.com/fdittgen-png/deskilo/tree/master/docs/decisions) |
| Contribution rules | [`CONTRIBUTING.md`](https://github.com/fdittgen-png/deskilo/blob/master/CONTRIBUTING.md) · [`docs/AGENT_RULES.md`](https://github.com/fdittgen-png/deskilo/blob/master/docs/AGENT_RULES.md) |
| SQL schema, RLS and RPCs | [`supabase/migrations/`](https://github.com/fdittgen-png/deskilo/tree/master/supabase/migrations) |
| Source | [`lib/`](https://github.com/fdittgen-png/deskilo/tree/master/lib) — one folder per feature |

<div align="center">

Project-owned wiki and documentation: AGPL-3.0-or-later under the [documentation license](https://github.com/fdittgen-png/deskilo/blob/master/DOCUMENTATION-LICENSE.md), subject to third-party notices. AGPL-3.0-or-later © 2026 Florian DITTGEN — free for associations, collectives and individuals; a company that modifies it publishes its changes or buys a [commercial licence](https://github.com/fdittgen-png/deskilo/blob/master/COMMERCIAL-LICENCE.md) (ADR 0031). Sibling project of [Sparkilo](https://github.com/fdittgen-png/tankstellen).

</div>
