namespace ERPAccounting.Api.Domain;

public sealed class EcosystemConnection
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public required Guid CompanyId { get; set; }
    public required Guid CreatedByUserId { get; set; }
    public required string ProductKey { get; set; }
    public required string DisplayName { get; set; }
    public required string ScopesJson { get; set; }
    public Guid? WarehouseId { get; set; }
    public required string TokenHash { get; set; }
    public DateTimeOffset CreatedAt { get; set; } = DateTimeOffset.UtcNow;
    public required DateTimeOffset ExpiresAt { get; set; }
    public DateTimeOffset? LastUsedAt { get; set; }
    public DateTimeOffset? RevokedAt { get; set; }
}

public sealed class EcosystemCompanySettings
{
    public required Guid CompanyId { get; set; }
    public bool MobileCompanionEnabled { get; set; } = true;
    public DateTimeOffset UpdatedAt { get; set; } = DateTimeOffset.UtcNow;
}
