namespace ERPAccounting.Api.Contracts;

using ERPAccounting.Api.Domain;

public sealed record CreateEcosystemConnectionRequest(
    string ProductKey,
    string DisplayName,
    IReadOnlyList<string> Scopes,
    Guid? WarehouseId = null);

public sealed record EcosystemConnectionView(
    Guid Id,
    string ProductKey,
    string DisplayName,
    IReadOnlyList<string> Scopes,
    Guid? WarehouseId,
    string? WarehouseName,
    string Status,
    DateTimeOffset CreatedAt,
    DateTimeOffset ExpiresAt,
    DateTimeOffset? LastUsedAt);

public sealed record CreatedEcosystemConnectionView(
    EcosystemConnectionView Connection,
    string AccessToken);

public sealed record EcosystemCompanySettingsView(
    bool MobileCompanionEnabled);

public sealed record UpdateEcosystemCompanySettingsRequest(
    bool MobileCompanionEnabled);

public sealed record EcosystemCalendarItemView(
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
    bool IsReadOnly,
    DateTimeOffset UpdatedAt);

public sealed record EcosystemCalendarFeedView(
    IReadOnlyList<EcosystemCalendarItemView> Items,
    CalendarSummaryView? Summary,
    DateTimeOffset GeneratedAtUtc);

public sealed record EcosystemMaalProductView(
    Guid Id,
    string Sku,
    string Name,
    string? Barcode,
    string UnitName,
    ProductKind Kind,
    bool TrackInventory,
    decimal SalesPrice,
    decimal? DefaultPurchasePrice,
    bool IsActive,
    InventoryTrackingMode TrackingMode,
    decimal MinimumStock);

public sealed record EcosystemMaalInventoryView(
    Guid ProductId,
    string Sku,
    string ProductName,
    Guid WarehouseId,
    string WarehouseName,
    decimal Quantity,
    decimal? AverageCost,
    decimal? InventoryValue,
    decimal MinimumStock,
    bool IsLowStock);

public sealed record EcosystemMaalSnapshotView(
    Guid CompanyId,
    Guid? WarehouseId,
    string? WarehouseName,
    IReadOnlyList<EcosystemMaalProductView> Products,
    IReadOnlyList<EcosystemMaalInventoryView> Inventory,
    string BaseCurrencyCode,
    string BaseCurrencyName,
    string? BaseCurrencySymbol,
    bool SalesWriteEnabled,
    DateTimeOffset GeneratedAtUtc);

public sealed record EcosystemMaalSaleLineRequest(
    Guid ProductId,
    decimal Quantity,
    decimal UnitPrice,
    decimal DiscountAmount,
    decimal TaxAmount);

public sealed record EcosystemMaalSaleRequest(
    string ExternalSaleId,
    string InvoiceNumber,
    DateOnly DocumentDate,
    string PaymentMethod,
    string CurrencyCode,
    IReadOnlyList<EcosystemMaalSaleLineRequest> Lines);

public sealed record EcosystemMaalSaleResult(
    string ExternalSaleId,
    Guid InvoiceId,
    string InvoiceNumber,
    Guid? JournalEntryId,
    string? JournalNumber,
    decimal GrandTotal,
    bool AlreadyProcessed,
    DateTimeOffset? PostedAt);
