# Zarr Ecosystem and Companion Architecture

## Product roles

- **Zarr (زر)** is the company-scoped source of truth for accounting, products, warehouses, stock and management commitments.
- **Zurvan (زروان)** is an independent calendar and reminder client. It imports only approved Zarr calendar data and schedules notifications locally.
- **Maal (مال)** is a retail/store extension. It reads a selected Zarr warehouse snapshot and, with a separate `sales.write` grant, posts validated cash/POS sales back into Zarr accounting and stock.

Products do not access each other's SQLite databases. All cross-product exchange goes through versioned HTTPS APIs.

## Architecture

```text
Zarr Flutter client (Windows / Android)
        |
        | owner/admin consent
        v
Zarr Ecosystem Settings
  - product connection
  - field-level scopes
  - selected warehouse for Maal
  - mobile companion policy
        |
        v
Zarr ASP.NET API
  /api/ecosystem/connections
  /api/ecosystem/v1/calendar
  /api/ecosystem/v1/maal/snapshot
  /api/ecosystem/v1/maal/sales
        |
        +---- hashed, revocable product token
        |
        +---- Zurvan connector -> local calendar/reminder scheduler
        |
        +---- Maal connector -> local product/stock cache
```

## Security model

1. Only a company Owner or Administrator can create, list or revoke product connections.
2. Each connection is scoped to one company, one product and an explicit set of permissions.
3. Zarr generates a high-entropy bearer token once. Only its SHA-256 hash is stored in the database.
4. The plaintext token is shown only in the creation response. The user must copy it into the target application and store it in that application's platform secure storage.
5. Tokens expire after 365 days and can be revoked immediately from Zarr Settings.
6. Maal remains read-only unless an Owner/Administrator explicitly grants `sales.write`; this grant is warehouse-pinned and posts sales only through Zarr's domain services.
7. Financial amounts, purchase costs and inventory valuation are not granted by default.
8. The Maal inventory connection is pinned to one active warehouse belonging to the same Zarr company.

## Supported scopes

### Zurvan

| Scope | Data |
|---|---|
| `calendar.events.read` | Event titles, dates, times and status |
| `calendar.reminders.read` | Reminder lead time |
| `calendar.event-details.read` | Event descriptions |
| `calendar.finance.summary.read` | Planned and actual totals grouped by currency |
| `calendar.finance.details.read` | Per-event amount and currency |

The minimum required scope is `calendar.events.read`. The UI initially grants event and reminder access only. Finance details are opt-in.

Endpoint:

- `GET /api/ecosystem/v1/calendar?from=YYYY-MM-DD&to=YYYY-MM-DD`

Zurvan should persist imported items locally and schedule its own Windows/Android notifications. Once an item and reminder are synchronized, the Zarr desktop UI does not need to be open for the local reminder to fire.

### Maal

| Scope | Data |
|---|---|
| `catalog.read` | SKU, name, barcode, unit, sales price and tracking settings |
| `catalog.cost.read` | Default purchase cost |
| `inventory.read` | Quantity and low-stock status in the linked warehouse |
| `inventory.cost.read` | Average cost and inventory value |
| `warehouse.read` | Linked warehouse identity and name |
| `sales.write` | Post validated cash/POS sales as Zarr invoices, stock issues and accounting journals |

Endpoints:

- `GET /api/ecosystem/v1/maal/snapshot`
- `POST /api/ecosystem/v1/maal/sales`

An inventory connection must include `inventory.read` and `warehouse.read`, and must be pinned to an active warehouse. A catalog-only connection does not require a warehouse. The `sales.write` scope additionally requires `inventory.read` and `warehouse.read`; the selected warehouse is taken from the token and is never accepted from the request body.

The snapshot response includes `salesWriteEnabled`, reflecting whether the token carries the `sales.write` scope. MAAL uses this capability flag to avoid queuing sales for read-only connections.

The sale endpoint accepts a stable external sale ID, invoice date/number, base-currency code, payment method and product lines. It accepts cash and POS only; credit sales require customer/detail-account mapping. It validates the company's active base currency, creates a Zarr sales invoice and posts it through the existing sales, inventory and accounting services. A unique per-company external reference and SHA-256 payload hash make identical retries safe; reusing the same ID with different content is rejected. POS uses the configurable POS settlement account. Existing companies default this account to the cash account until an Owner configures a separate clearing account.

## Mobile companion mode

The company setting `MobileCompanionEnabled` defaults to enabled to preserve existing installations.

- When enabled, Android/iOS sign-in and device synchronization are permitted.
- When disabled, new mobile sign-ins are rejected and existing mobile device sessions are revoked.
- Windows sign-in is unaffected.
- Existing device management remains available in the Devices tab.

This switch is separate from the Zurvan and Maal product tokens.

## Offline and background behavior

The Zarr desktop UI does not need to remain open for external products to read data, provided the Zarr API host remains running and reachable. The current development default is loopback-only (`127.0.0.1:5000)); that address cannot be used by a phone or another computer. For cross-device use, deploy the API on a reachable HTTPS host or run a properly secured LAN service. Do not expose the development HTTP listener directly to the public internet.

Zurvan keeps its own local event cache and native reminder scheduler. Maal keeps its local product/stock cache and a durable local sales outbox. A completed local sale is queued in the same SQLite transaction as the sale record; MAAL attempts immediate best-effort posting after checkout and retries while MAAL is running. The Zarr desktop UI may be closed, but the HTTPS API host must remain reachable for the sale to post.

## Data ownership and future write-back

Maal's catalog and warehouse snapshot remains read-only. Sales write-back is enabled only through the separately granted `sales.write` scope.

The current write-back implementation uses a stable external sale ID plus a payload hash, server-side product/company validation, the token's pinned warehouse, Zarr's sales invoice posting service, stock movement generation and journal posting. It never overwrites a stock balance directly.

The current boundary is intentionally narrow: cash and POS sales in the company's base currency are supported. Credit sales, customer detail-account mapping, returns, tax-code mapping, and automatic stock reservations are follow-up work. Product mapping on MAAL currently uses a unique exact SKU match, falling back to a unique exact barcode match; ambiguous or missing matches are not posted.

Future due-date integrations (cheques, receivables, payables and instalments) should expose read-only calendar items from their owning Zarr modules rather than duplicate those records in the calendar.

## Current implementation boundary

Implemented in this milestone:

- company-scoped connection records, hashed token storage, expiration and revocation;
- Owner/Administrator-only connection management;
- scope-checked Zurvan calendar feed;
- scope-checked Maal catalog/inventory snapshot;
- optional warehouse-pinned `sales.write` permission and idempotent cash/POS sale posting into invoices, stock movements and accounting journals;
- warehouse pinning for Maal inventory;
- mobile companion enable/disable policy and revocation of existing mobile sessions;
- settings UI for consent, scopes, connection management and one-time token display.

Follow-up connector work:

- Zurvan Android WorkManager sync and local AlarmManager notifications are implemented; Windows desktop connector remains pending.
- MAAL local sales outbox, unique SKU/barcode mapping, base-currency check and retry path are implemented in the MAAL `feature/maal-sales-writeback` branch.
- MAAL credit/customer mapping, returns, bulk mapping and safe reassignment of existing product mappings;
- hosted/Windows-service deployment profile for the Zarr API;
