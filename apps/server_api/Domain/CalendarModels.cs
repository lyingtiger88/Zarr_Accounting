namespace ERPAccounting.Api.Domain;

public enum CalendarEventType
{
    Task,
    Appointment,
    Reminder,
    FinancialCommitment
}

public enum CalendarEventStatus
{
    Open,
    Completed,
    Cancelled
}

public enum CalendarFinancialDirection
{
    None,
    Incoming,
    Outgoing
}

public sealed class CalendarEvent
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public required Guid CompanyId { get; set; }
    public required Guid CreatedByUserId { get; set; }
    public Guid? AssignedToUserId { get; set; }
    public required string Title { get; set; }
    public string? Description { get; set; }
    public CalendarEventType Type { get; set; }
    public CalendarEventStatus Status { get; set; } = CalendarEventStatus.Open;
    public required DateOnly EventDate { get; set; }
    public TimeOnly? StartTime { get; set; }
    public TimeOnly? EndTime { get; set; }
    public bool IsAllDay { get; set; } = true;
    public int? ReminderMinutesBefore { get; set; }
    public decimal? Amount { get; set; }
    public string? CurrencyCode { get; set; }
    public CalendarFinancialDirection FinancialDirection { get; set; }
    public string? LinkedEntityType { get; set; }
    public Guid? LinkedEntityId { get; set; }
    public int Revision { get; set; } = 1;
    public DateTimeOffset CreatedAt { get; set; } = DateTimeOffset.UtcNow;
    public DateTimeOffset UpdatedAt { get; set; } = DateTimeOffset.UtcNow;
    public bool IsDeleted { get; set; }
}
