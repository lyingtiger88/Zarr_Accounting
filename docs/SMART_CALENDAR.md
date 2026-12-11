# Zarr Smart Management Calendar

## Purpose

The Smart Management Calendar is a time-oriented workspace over Zarr's existing business records. It does not replace accounting documents and never creates a second copy of a receipt, payment, sales invoice or purchase receipt merely to display it on a calendar.

## Architecture

```text
Flutter Calendar UI (Windows / Android)
        |
        v
CalendarSyncService
  |                 |
  | online          | offline
  v                 v
ASP.NET Calendar API  Local SQLite calendar_items
  |
  v
CalendarService
  |-- User-authored calendar_events
  |-- Posted treasury transactions (read-only timeline)
  |-- Posted sales invoices (read-only timeline)
  |-- Posted purchase receipts (read-only timeline)
  |-- Approved purchase orders with expected dates
  |
  v
SQLite / PostgreSQL through EF Core
```

### User-authored events

The server entity `CalendarEvent` stores:

- company and creator ownership
- optional assigned user
- title, description and event type
- Solar Hijri-compatible event date (stored as a Gregorian `DateOnly`)
- optional start/end times and all-day flag
- reminder lead time in minutes
- optional financial commitment amount, currency and direction
- optional linked entity metadata
- revision number, update timestamp and soft-delete state

Supported user event types are tasks, appointments, reminders and financial commitments. Financial commitments require a positive amount, a currency code and an incoming/outgoing direction. Forecast totals are grouped by currency; unlike-currency values are never added together.

### System-generated timeline items

The API also returns read-only timeline items derived from existing records:

- posted treasury receipts, payments and transfers
- posted sales invoices
- posted purchase receipts
- approved purchase orders with an expected delivery date

These items carry their original entity ID and source type. The calendar UI opens a read-only detail view for them. The original financial module remains the only place where the underlying document can be changed or reversed.

A sales invoice or purchase receipt is shown as business activity, not automatically treated as a cash receipt/payment. Only posted treasury receipts and payments contribute to actual cash-flow totals. This avoids overstating cash flow when a credit sale or purchase has not yet been settled.

## API

All endpoints require a valid Zarr bearer session and are company-scoped.

| Method | Endpoint | Purpose |
|---|---|---|
| GET | `/api/calendar/overview?from=YYYY-MM-DD&to=YYYY-MM-DD` | User events, system timeline and summary |
| PUT | `/api/calendar/events/{id}` | Create or update an event |
| DELETE | `/api/calendar/events/{id}?revision=N` | Soft-delete an event |

Write access follows the existing sales/inventory writer roles. The API validates event ownership, assigned users, event times, reminder bounds, financial commitment amounts and currency requirements.

### Revision and deletion semantics

- A new client event is sent with revision `0`; the server stores revision `1`.
- An update must present the current revision; successful updates increment it.
- A stale update or delete returns a conflict rather than silently overwriting another device's changes.
- Deletes are soft deletes so offline clients can receive tombstones during the next pull.

## Offline-first client

The local SQLite database advances to schema version 13 and adds `calendar_items`.

- User events are stored locally before network synchronization.
- Pending create/update/delete operations are retried by `CalendarSyncService`.
- The last server overview is cached for offline display.
- System-generated items are refreshed by date range and are read-only.
- Demo mode stores calendar events locally and does not send them to the API.

## Current UI

- Persian Solar Hijri month grid and selected-day agenda
- event-type filters and event markers
- task completion and event deletion
- financial commitment editor with currency and direction
- planned inflow/outflow and actual receipt/payment summaries grouped by currency
- overdue commitment and open-task counters
- in-app reminder banner when a reminder window is active
- dashboard navigation and quick-action entry

## Delivery stages

### Stage 1 — Calendar foundation (implemented)

- Domain model, contracts, EF Core mapping and non-destructive SQLite/PostgreSQL schema bootstrap
- Authenticated API endpoints and company isolation
- Revision-aware create/update/delete
- Local SQLite cache and pending offline synchronization
- Persian calendar UI, financial timeline, summary cards and dashboard integration
- Automated service tests

### Stage 2 — More financial due dates

Implement cheque due dates, receivable/payable schedules and contract instalments in their owning modules, then expose them as read-only calendar items. Do not infer settlement dates from invoice dates.

### Stage 3 — Notification delivery and recurrence

Add OS-level notifications for Windows and Android, notification permission/settings, recurring events, snooze and per-user reminder preferences. The current reminder banner is in-app only; it is not a background notification service.

### Stage 4 — Management intelligence

Add role-aware assignment and views, holiday/business-day rules, approval deadlines, cash-flow horizon analysis and anomaly alerts. Forecasts must remain currency-aware and clearly distinguish confirmed treasury transactions from planned commitments.

## Known boundaries

- Automatic cheque/receivable/payable due-date events await those source modules; the current roadmap still marks cheque and due-date tracking as incomplete.
- The current client displays in-app reminder banners while the calendar is open. It does not promise reminders while the application is closed.
- The calendar does not create accounting journal entries. Financial postings continue through the existing accounting and treasury workflows.
