# Zarr Ecosystem and Companion Architecture

## Product roles

- **Zarr (زر)** is the company-scoped source of truth for accounting, products, warehouses, stock and management commitments.
- **Zurvan (زروان)** is an independent calendar and reminder client. It imports only approved Zarr calendar data and schedules notifications locally.
- **Maal (مال)** is a retail/store extension. Its initial integration reads the selected Zarr warehouse's product catalog and stock snapshot.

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
6. Product APIs are read-only in this milestone. They cannot post journal entries, invoices or stock movements.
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

Endpoint:

- `GET /api/ecosystem/v1/maal/snapshot`

An inventory connection must include `inventory.read` and `warehouse.read`, and must be pinned to an active warehouse. A catalog-only connection does not require a warehouse.

## Mobile companion mode

The company setting `MobileCompanionEnabled` defaults to enabled to preserve existing installations.

- When enabled, Android/iOS sign-in and device synchronization are permitted.
- When disabled, new mobile sign-ins are rejected and existing mobile device sessions are revoked.
- Windows sign-in is unaffected.
- Existing device management remains available in the Devices tab.

This switch is separate from the Zurvan and Maal product tokens.

## Offline and background behavior

The Zarr desktop UI does not need to remain open for external products to read data, provided the Zarr API host remains running and reachable. The current development default is loopback-only (`127.0.0.1:5000)); that address cannot be used by a phone or another computer. For cross-device use, deploy the API on a reachable HTTPS host or run a properly secured LAN service. Do not expose the development HTTP listener directly to the public internet.

Zurvan should keep its own local event cache and native reminder scheduler. Maal should keep its local product/stock cache and queue changes while offline.

## Data ownership and future write-back

The initial connector is deliberately read-only.

Future Maal write-back must use idempotent external transaction IDs and server-side validation before Zarr posts any accounting or stock transaction. A sale must not directly overwrite a stock balance. It must create a validated sales/stock movement through the Zarr domain service, with explicit mappings for products, warehouse, payment method and accounting accounts.

Future due-date integrations (cheques, receivables, payables and instalments) should expose read-only calendar items from their owning Zarr modules rather than duplicate those records in the calendar.

## Current implementation boundary

Implemented in this milestone:

- company-scoped connection records, hashed token storage, expiration and revocation;
- Owner/Administrator-only connection management;
- scope-checked Zurvan calendar feed;
- scope-checked Maal catalog/inventory snapshot;
- warehouse pinning for Maal inventory;
- mobile companion enable/disable policy and revocation of existing mobile sessions;
- settings UI for consent, scopes, connection management and one-time token display.

Follow-up connector work:

- Zurvan Android WorkManager sync and local AlarmManager notifications are implemented; Windows desktop connector remains pending.
- Maal secure token storage and read-only catalog/warehouse snapshot cache are implemented in the MAAL `feature/store-mvp` branch.
- hosted/Windows-service deployment profile for the Zarr API;
- Maal sale/return write-back after account and product mapping is configured.
