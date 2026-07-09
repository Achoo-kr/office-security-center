# Phenomena - office security center dashboard

Inventory before carving (gate G0). Natural language; only the three kinds.

## Individuals
- Company (Jiran) - the organization whose security posture is summarized.
- Account (w***@jiran.com) - an identity that can be exposed outside and active inside.
- Person (masked employee) - a person whose behavior may need investigation.
- ExternalSignal (news, review, dark web exposure) - an observation from outside the company.
- ContactSignal (mail flow, new recipient, certificate status) - an observation at the company boundary.
- InternalSignal (USB event, DLP coverage, antivirus coverage) - an observation inside managed devices.
- ActionPrompt (lock account, investigate, renew certificate, install OfficeKeeper) - an action the CEO can delegate.
- Snapshot (2026-07-09 demo data) - the time-bounded data set shown in the prototype.

## Relations
- belongs_to (Signal, Company) - the signal is about the company.
- observed_at (Signal, DateTime) - the time the signal was observed.
- severity (Signal, String) - normal, observe, check, or urgent.
- source_product (Signal, String) - ZeroDarkWeb, SpamSniper, OfficeKeeper, or external source.
- same_account (ExternalSignal, ContactSignal) - the outside exposure and inside activity point to the same account.
- suggests (Signal, ActionPrompt) - the signal implies a recommended next action.
- visible_in_snapshot (Signal, Snapshot) - the signal appears in the selected demo snapshot.

## Actions
- request view_wall (Snapshot) : (Dashboard) - user-facing request to view the fixed outside-inside dashboard.
- classify signal (Signal) : (Severity) - assign display severity to a signal.
- correlate account exposure (ExternalSignal, ContactSignal) : (CrossWallSignal) - identify a signal that crosses the wall.
- recommend prompt (Signal) : (ActionPrompt) - produce the visible next action.
