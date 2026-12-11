using System.Globalization;
using ERPAccounting.Api.Contracts;
using ERPAccounting.Api.Domain;
using ERPAccounting.Api.Infrastructure;
using Microsoft.EntityFrameworkCore;

namespace ERPAccounting.Api.Calendar;

public sealed class CalendarService(AppDbContext db)
{
    public async Task<CalendarOverviewView> GetOverviewAsync(
        Guid companyId,
        DateOnly from,
        DateOnly to,
        CancellationToken cancellationToken = default)
    {
        if (from > to)
        {
            throw new ArgumentException("From date cannot be after to date.");
        }

        var events = await db.CalendarEvents
            .AsNoTracking()
            .Where(x =>
                x.CompanyId == companyId &&
                x.EventDate >= from &&
                x.EventDate <= to)
            .OrderBy(x => x.EventDate)
            .ThenBy(x => x.StartTime)
            .ToArrayAsync(cancellationToken);

        var transactions = await db.TreasuryTransactions
            .AsNoTracking()
            .Where(x =>
                x.CompanyId == companyId &&
                x.DocumentDate >= from &&
                x.DocumentDate <= to &&
                x.Status == TreasuryTransactionStatus.Posted)
            .ToArrayAsync(cancellationToken);

        var invoices = await db.SalesInvoices
            .AsNoTracking()
            .Where(x =>
                x.CompanyId == companyId &&
                x.DocumentDate >= from &&
                x.DocumentDate <= to &&
                x.Status == SalesInvoiceStatus.Posted)
            .ToArrayAsync(cancellationToken);

        var receipts = await db.PurchaseReceipts
            .AsNoTracking()
            .Where(x =>
                x.CompanyId == companyId &&
                x.DocumentDate >= from &&
                x.DocumentDate <= to &&
                x.Status == PurchaseReceiptStatus.Posted)
            .ToArrayAsync(cancellationToken);

        var purchaseOrders = await db.PurchaseOrders
            .AsNoTracking()
            .Where(x =>
                x.CompanyId == companyId &&
                x.ExpectedDate.HasValue &&
                x.ExpectedDate.Value >= from &&
                x.ExpectedDate.Value <= to &&
                x.Status == PurchaseOrderStatus.Approved)
            .ToArrayAsync(cancellationToken);

        var currencyIds = transactions
            .Where(x => x.CurrencyId.HasValue)
            .Select(x => x.CurrencyId!.Value)
            .Concat(invoices.Where(x => x.CurrencyId.HasValue).Select(x => x.CurrencyId!.Value))
            .Concat(receipts.Where(x => x.CurrencyId.HasValue).Select(x => x.CurrencyId!.Value))
            .Concat(purchaseOrders.Where(x => x.CurrencyId.HasValue).Select(x => x.CurrencyId!.Value))
            .Distinct()
            .ToArray();

        var currencyCodes = currencyIds.Length == 0
            ? new Dictionary<Guid, string>()
            : await db.Currencies
                .AsNoTracking()
                .Where(x => x.CompanyId == companyId && currencyIds.Contains(x.Id))
                .ToDictionaryAsync(x => x.Id, x => x.Code, cancellationToken);

        var items = new List<CalendarEventView>(events.Length +
            transactions.Length + invoices.Length + receipts.Length + purchaseOrders.Length);

        items.AddRange(events.Select(MapUserEvent));

        items.AddRange(transactions.Select(x =>
        {
            var title = x.Type switch
            {
                TreasuryTransactionType.Receipt => $"دریافت ثبت‌شده {x.Number}",
                TreasuryTransactionType.Payment => $"پرداخت ثبت‌شده {x.Number}",
                _ => $"انتقال بین حساب‌ها {x.Number}"
            };
            var direction = x.Type switch
            {
                TreasuryTransactionType.Receipt => CalendarFinancialDirection.Incoming,
                TreasuryTransactionType.Payment => CalendarFinancialDirection.Outgoing,
                _ => CalendarFinancialDirection.None
            };

            return new CalendarEventView(
                x.Id,
                "TreasuryTransaction",
                title,
                x.Description,
                "FinancialActivity",
                "Posted",
                x.DocumentDate,
                null,
                null,
                true,
                null,
                x.Amount,
                x.CurrencyId is Guid currencyId && currencyCodes.TryGetValue(currencyId, out var code)
                    ? code
                    : null,
                direction.ToString(),
                "TreasuryTransaction",
                x.Id,
                null,
                x.CreatedByUserId,
                0,
                true,
                false,
                x.CreatedAt);
        }));

        items.AddRange(invoices.Select(x => new CalendarEventView(
            x.Id,
            "SalesInvoice",
            $"فاکتور فروش {x.Number}",
            x.Description,
            "SalesActivity",
            x.Status.ToString(),
            x.DocumentDate,
            null,
            null,
            true,
            null,
            x.GrandTotal,
            x.CurrencyId is Guid currencyId && currencyCodes.TryGetValue(currencyId, out var code)
                ? code
                : null,
            CalendarFinancialDirection.None.ToString(),
            "SalesInvoice",
            x.Id,
            null,
            x.CreatedByUserId,
            0,
            true,
            false,
            x.CreatedAt)));

        items.AddRange(receipts.Select(x => new CalendarEventView(
            x.Id,
            "PurchaseReceipt",
            $"رسید خرید {x.Number}",
            x.Description,
            "PurchaseActivity",
            x.Status.ToString(),
            x.DocumentDate,
            null,
            null,
            true,
            null,
            x.GrandTotal,
            x.CurrencyId is Guid currencyId && currencyCodes.TryGetValue(currencyId, out var code)
                ? code
                : null,
            CalendarFinancialDirection.None.ToString(),
            "PurchaseReceipt",
            x.Id,
            null,
            x.CreatedByUserId,
            0,
            true,
            false,
            x.CreatedAt)));

        items.AddRange(purchaseOrders.Select(x => new CalendarEventView(
            x.Id,
            "PurchaseOrder",
            $"موعد مورد انتظار سفارش خرید {x.Number}",
            x.Description,
            "PurchaseDelivery",
            x.Status.ToString(),
            x.ExpectedDate!.Value,
            null,
            null,
            true,
            null,
            x.GrandTotal,
            x.CurrencyId is Guid currencyId && currencyCodes.TryGetValue(currencyId, out var code)
                ? code
                : null,
            CalendarFinancialDirection.None.ToString(),
            "PurchaseOrder",
            x.Id,
            null,
            x.CreatedByUserId,
            0,
            true,
            false,
            x.CreatedAt)));

        items.Sort((left, right) =>
        {
            var byDate = left.EventDate.CompareTo(right.EventDate);
            if (byDate != 0) return byDate;
            return string.Compare(left.StartTime, right.StartTime, StringComparison.Ordinal);
        });

        var activeEvents = events
            .Where(x => !x.IsDeleted && x.Status != CalendarEventStatus.Cancelled)
            .ToArray();
        var commitments = activeEvents
            .Where(x => x.Type == CalendarEventType.FinancialCommitment &&
                        x.Status == CalendarEventStatus.Open)
            .ToArray();

        var summary = new CalendarSummaryView(
            items.Count(x => !x.IsDeleted),
            activeEvents.Count(x => x.Type == CalendarEventType.Task &&
                                     x.Status == CalendarEventStatus.Open),
            commitments.Count(x => x.EventDate < DateOnly.FromDateTime(DateTime.UtcNow)),
            GroupTotals(commitments
                .Where(x => x.FinancialDirection == CalendarFinancialDirection.Incoming)
                .Select(x => (x.CurrencyCode ?? "IRR", x.Amount ?? 0m))),
            GroupTotals(commitments
                .Where(x => x.FinancialDirection == CalendarFinancialDirection.Outgoing)
                .Select(x => (x.CurrencyCode ?? "IRR", x.Amount ?? 0m))),
            GroupTotals(transactions
                .Where(x => x.Type == TreasuryTransactionType.Receipt)
                .Select(x => (
                    x.CurrencyId is Guid receiptCurrencyId &&
                    currencyCodes.TryGetValue(receiptCurrencyId, out var receiptCode)
                        ? receiptCode
                        : "IRR",
                    x.Amount))),
            GroupTotals(transactions
                .Where(x => x.Type == TreasuryTransactionType.Payment)
                .Select(x => (
                    x.CurrencyId is Guid paymentCurrencyId &&
                    currencyCodes.TryGetValue(paymentCurrencyId, out var paymentCode)
                        ? paymentCode
                        : "IRR",
                    x.Amount))));

        return new CalendarOverviewView(items, summary);
    }

    public async Task<CalendarEventView> UpsertEventAsync(
        Guid companyId,
        Guid userId,
        Guid eventId,
        UpsertCalendarEventRequest request,
        CancellationToken cancellationToken = default)
    {
        if (eventId == Guid.Empty || request.Id != eventId)
        {
            throw new ArgumentException("Calendar event ID is invalid.");
        }

        var title = request.Title.Trim();
        if (title.Length == 0 || title.Length > 200)
        {
            throw new ArgumentException("Event title must contain 1 to 200 characters.");
        }

        if (request.Description is { Length: > 2000 })
        {
            throw new ArgumentException("Event description cannot exceed 2000 characters.");
        }

        if (request.ReminderMinutesBefore is < 0 or > 10080)
        {
            throw new ArgumentException("Reminder must be between 0 and 10080 minutes.");
        }

        var startTime = ParseTime(request.StartTime, "Start time");
        var endTime = ParseTime(request.EndTime, "End time");
        if (startTime.HasValue && endTime.HasValue && endTime.Value <= startTime.Value)
        {
            throw new ArgumentException("End time must be after start time.");
        }

        if (request.Type == CalendarEventType.FinancialCommitment)
        {
            if (request.Amount is null or <= 0m)
            {
                throw new ArgumentException("A financial commitment must have an amount greater than zero.");
            }

            if (request.FinancialDirection == CalendarFinancialDirection.None)
            {
                throw new ArgumentException("Choose incoming or outgoing for a financial commitment.");
            }

            if (string.IsNullOrWhiteSpace(request.CurrencyCode) ||
                request.CurrencyCode.Trim().Length > 12)
            {
                throw new ArgumentException("A valid currency code is required for a financial commitment.");
            }
        }
        else if (request.Amount.HasValue ||
                 request.FinancialDirection != CalendarFinancialDirection.None)
        {
            throw new ArgumentException("Only financial commitments can carry a forecast amount.");
        }

        if (request.LinkedEntityType is { Length: > 60 })
        {
            throw new ArgumentException("Linked entity type is too long.");
        }

        var existing = await db.CalendarEvents
            .FirstOrDefaultAsync(x => x.Id == eventId, cancellationToken);

        if (existing is not null && existing.CompanyId != companyId)
        {
            throw new InvalidOperationException("Calendar event does not belong to this company.");
        }

        if (request.AssignedToUserId is Guid assignedUserId)
        {
            var assignedUserExists = await db.Users.AnyAsync(
                x => x.Id == assignedUserId &&
                     x.CompanyId == companyId &&
                     x.IsActive,
                cancellationToken);

            if (!assignedUserExists)
            {
                throw new ArgumentException("Assigned user does not exist or is inactive.");
            }
        }

        var now = DateTimeOffset.UtcNow;
        if (existing is null)
        {
            if (request.Revision != 0)
            {
                throw new InvalidOperationException("Calendar event revision is stale. Refresh and retry.");
            }

            existing = new CalendarEvent
            {
                Id = eventId,
                CompanyId = companyId,
                CreatedByUserId = userId,
                Title = title,
                EventDate = request.EventDate,
                CreatedAt = now,
                Revision = 1
            };
            db.CalendarEvents.Add(existing);
        }
        else
        {
            if (!existing.IsDeleted &&
                request.Revision == 0 &&
                existing.CreatedByUserId == userId &&
                MatchesRequest(existing, request, startTime, endTime))
            {
                // A retry after a successful create/update whose response was lost.
                return MapUserEvent(existing);
            }

            var retryingInitialCreate = request.Revision == 0 &&
                existing.Revision == 1 &&
                existing.CreatedByUserId == userId;

            if (existing.IsDeleted ||
                (existing.Revision != request.Revision && !retryingInitialCreate))
            {
                throw new InvalidOperationException("Calendar event changed on another device. Refresh before editing.");
            }

            existing.Revision++;
        }

        existing.AssignedToUserId = request.AssignedToUserId;
        existing.Title = title;
        existing.Description = NullIfBlank(request.Description);
        existing.Type = request.Type;
        existing.Status = request.Status;
        existing.EventDate = request.EventDate;
        existing.StartTime = request.IsAllDay ? null : startTime;
        existing.EndTime = request.IsAllDay ? null : endTime;
        existing.IsAllDay = request.IsAllDay;
        existing.ReminderMinutesBefore = request.ReminderMinutesBefore;
        existing.Amount = request.Type == CalendarEventType.FinancialCommitment
            ? request.Amount
            : null;
        existing.CurrencyCode = request.Type == CalendarEventType.FinancialCommitment
            ? request.CurrencyCode!.Trim().ToUpperInvariant()
            : null;
        existing.FinancialDirection = request.Type == CalendarEventType.FinancialCommitment
            ? request.FinancialDirection
            : CalendarFinancialDirection.None;
        existing.LinkedEntityType = NullIfBlank(request.LinkedEntityType);
        existing.LinkedEntityId = request.LinkedEntityId;
        existing.UpdatedAt = now;
        existing.IsDeleted = false;

        await db.SaveChangesAsync(cancellationToken);
        return MapUserEvent(existing);
    }

    public async Task<bool> DeleteEventAsync(
        Guid companyId,
        Guid eventId,
        int revision,
        CancellationToken cancellationToken = default)
    {
        var existing = await db.CalendarEvents
            .FirstOrDefaultAsync(
                x => x.Id == eventId && x.CompanyId == companyId,
                cancellationToken);

        if (existing is null)
        {
            return false;
        }

        if (existing.IsDeleted)
        {
            return true;
        }

        if (existing.Revision != revision)
        {
            throw new InvalidOperationException("Calendar event changed on another device. Refresh before deleting.");
        }

        existing.IsDeleted = true;
        existing.Revision++;
        existing.UpdatedAt = DateTimeOffset.UtcNow;
        await db.SaveChangesAsync(cancellationToken);
        return true;
    }

    private static bool MatchesRequest(
        CalendarEvent existing,
        UpsertCalendarEventRequest request,
        TimeOnly? startTime,
        TimeOnly? endTime)
    {
        return existing.Title == request.Title.Trim() &&
               existing.Description == NullIfBlank(request.Description) &&
               existing.Type == request.Type &&
               existing.Status == request.Status &&
               existing.EventDate == request.EventDate &&
               existing.StartTime == (request.IsAllDay ? null : startTime) &&
               existing.EndTime == (request.IsAllDay ? null : endTime) &&
               existing.IsAllDay == request.IsAllDay &&
               existing.ReminderMinutesBefore == request.ReminderMinutesBefore &&
               existing.Amount == (request.Type == CalendarEventType.FinancialCommitment
                   ? request.Amount
                   : null) &&
               existing.CurrencyCode == (request.Type == CalendarEventType.FinancialCommitment
                   ? request.CurrencyCode?.Trim().ToUpperInvariant()
                   : null) &&
               existing.FinancialDirection == (request.Type == CalendarEventType.FinancialCommitment
                   ? request.FinancialDirection
                   : CalendarFinancialDirection.None) &&
               existing.LinkedEntityType == NullIfBlank(request.LinkedEntityType) &&
               existing.LinkedEntityId == request.LinkedEntityId &&
               existing.AssignedToUserId == request.AssignedToUserId;
    }

    private static IReadOnlyList<CalendarCurrencyTotalView> GroupTotals(
        IEnumerable<(string CurrencyCode, decimal Amount)> values)
    {
        return values
            .GroupBy(x => x.CurrencyCode, StringComparer.OrdinalIgnoreCase)
            .OrderBy(x => x.Key, StringComparer.OrdinalIgnoreCase)
            .Select(x => new CalendarCurrencyTotalView(
                x.Key,
                x.Sum(value => value.Amount)))
            .ToArray();
    }

    private static CalendarEventView MapUserEvent(CalendarEvent item)
    {
        return new CalendarEventView(
            item.Id,
            "User",
            item.Title,
            item.Description,
            item.Type.ToString(),
            item.Status.ToString(),
            item.EventDate,
            item.StartTime?.ToString("HH:mm", CultureInfo.InvariantCulture),
            item.EndTime?.ToString("HH:mm", CultureInfo.InvariantCulture),
            item.IsAllDay,
            item.ReminderMinutesBefore,
            item.Amount,
            item.CurrencyCode,
            item.FinancialDirection.ToString(),
            item.LinkedEntityType,
            item.LinkedEntityId,
            item.AssignedToUserId,
            item.CreatedByUserId,
            item.Revision,
            false,
            item.IsDeleted,
            item.UpdatedAt);
    }

    private static TimeOnly? ParseTime(string? value, string fieldName)
    {
        if (string.IsNullOrWhiteSpace(value)) return null;

        if (TimeOnly.TryParseExact(
                value.Trim(),
                ["H:mm", "HH:mm", "H:mm:ss", "HH:mm:ss"],
                CultureInfo.InvariantCulture,
                DateTimeStyles.None,
                out var parsed))
        {
            return parsed;
        }

        throw new ArgumentException($"{fieldName} must use HH:mm format.");
    }

    private static string? NullIfBlank(string? value)
    {
        var trimmed = value?.Trim();
        return string.IsNullOrEmpty(trimmed) ? null : trimmed;
    }
}
