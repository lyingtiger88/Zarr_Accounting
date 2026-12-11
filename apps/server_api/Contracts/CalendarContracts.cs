namespace ERPAccounting.Api.Contracts;

using ERPAccounting.Api.Domain;

public sealed record UpsertCalendarEventRequest(
    Guid Id,
    string Title,
    string? Description,
    CalendarEventType Type,
    CalendarEventStatus Status,
    DateOnly EventDate,
    string? StartTime,
    string? EndTime,
    bool IsAllDay,
    int? ReminderMinutesBefore,
    decimal? Amount,
    string? CurrencyCode,
    CalendarFinancialDirection FinancialDirection,
    string? LinkedEntityType,
    Guid? LinkedEntityId,
    Guid? AssignedToUserId,
    int Revision);

public sealed record CalendarEventView(
    Guid Id,
    string SourceType,
    string Title,
    string? Description,
    string Type,
    string Status,
    DateOnly EventDate,
    string? StartTime,
    string? EndTime,
    bool IsAllDay,
    int? ReminderMinutesBefore,
    decimal? Amount,
    string? CurrencyCode,
    string FinancialDirection,
    string? LinkedEntityType,
    Guid? LinkedEntityId,
    Guid? AssignedToUserId,
    Guid CreatedByUserId,
    int Revision,
    bool IsReadOnly,
    bool IsDeleted,
    DateTimeOffset UpdatedAt);

public sealed record CalendarSummaryView(
    int EventCount,
    int OpenTasks,
    int OverdueCommitments,
    decimal PlannedIncoming,
    decimal PlannedOutgoing,
    decimal ActualReceipts,
    decimal ActualPayments);

public sealed record CalendarOverviewView(
    IReadOnlyList<CalendarEventView> Items,
    CalendarSummaryView Summary);
