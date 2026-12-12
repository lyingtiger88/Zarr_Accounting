using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using ERPAccounting.Api.Contracts;
using ERPAccounting.Api.Domain;
using ERPAccounting.Api.Infrastructure;
using Microsoft.EntityFrameworkCore;

namespace ERPAccounting.Api.Ecosystem;

public sealed class EcosystemService(AppDbContext db)
{
    private static readonly TimeSpan ConnectionLifetime = TimeSpan.FromDays(365);
    private static readonly TimeSpan LastUsedWriteInterval = TimeSpan.FromMinutes(5);

    private static readonly IReadOnlyDictionary<string, HashSet<string>> ProductScopes =
        new Dictionary<string, HashSet<string>>(StringComparer.OrdinalIgnoreCase)
        {
            ["zervan"] = new(StringComparer.OrdinalIgnoreCase)
            {
                "calendar.events.read",
                "calendar.event-details.read",
                "calendar.reminders.read",
                "calendar.finance.summary.read",
                "calendar.finance.details.read"
            },
            ["maal"] = new(StringComparer.OrdinalIgnoreCase)
            {
                "catalog.read",
                "catalog.cost.read",
                "inventory.read",
                "inventory.cost.read",
                "warehouse.read",
                "sales.write"
            }
        };

    public async Task<EcosystemCompanySettingsView> GetCompanySettingsAsync(
        Guid companyId,
        CancellationToken cancellationToken = default)
    {
        var settings = await db.EcosystemCompanySettings
            .AsNoTracking()
            .FirstOrDefaultAsync(x => x.CompanyId == companyId, cancellationToken);

        // Existing Zarr mobile installations remain enabled unless an owner
        // explicitly changes the setting.
        return new EcosystemCompanySettingsView(
            settings?.MobileCompanionEnabled ?? true);
    }

    public async Task<EcosystemCompanySettingsView> UpdateCompanySettingsAsync(
        Guid companyId,
        bool mobileCompanionEnabled,
        CancellationToken cancellationToken = default)
    {
        var settings = await db.EcosystemCompanySettings
            .FirstOrDefaultAsync(x => x.CompanyId == companyId, cancellationToken);

        if (settings is null)
        {
            settings = new EcosystemCompanySettings
            {
                CompanyId = companyId,
                MobileCompanionEnabled = mobileCompanionEnabled,
                UpdatedAt = DateTimeOffset.UtcNow
            };
            db.EcosystemCompanySettings.Add(settings);
        }
        else
        {
            settings.MobileCompanionEnabled = mobileCompanionEnabled;
            settings.UpdatedAt = DateTimeOffset.UtcNow;
        }

        if (!mobileCompanionEnabled)
        {
            var now = DateTimeOffset.UtcNow;
            var devices = await db.Devices
                .Where(x =>
                    x.CompanyId == companyId &&
                    x.Platform.ToLower() == "android" &&
                    x.TrustState != DeviceTrustState.Revoked)
                .ToArrayAsync(cancellationToken);
            var deviceIds = devices.Select(x => x.Id).ToArray();

            foreach (var device in devices)
            {
                device.TrustState = DeviceTrustState.Revoked;
                device.RevokedAt = now;
            }

            if (deviceIds.Length > 0)
            {
                var sessions = await db.AuthSessions
                    .Where(x =>
                        x.CompanyId == companyId &&
                        x.DeviceId.HasValue &&
                        deviceIds.Contains(x.DeviceId.Value) &&
                        x.RevokedAt == null)
                    .ToArrayAsync(cancellationToken);

                foreach (var session in sessions)
                {
                    session.RevokedAt = now;
                    session.RevokeReason = "MobileCompanionDisabled";
                }
            }
        }

        await db.SaveChangesAsync(cancellationToken);
        return new EcosystemCompanySettingsView(settings.MobileCompanionEnabled);
    }

    public async Task<IReadOnlyList<EcosystemConnectionView>> GetConnectionsAsync(
        Guid companyId,
        CancellationToken cancellationToken = default)
    {
        var connections = await db.EcosystemConnections
            .AsNoTracking()
            .Where(x => x.CompanyId == companyId)
            .OrderByDescending(x => x.CreatedAt)
            .ToArrayAsync(cancellationToken);

        var warehouseIds = connections
            .Where(x => x.WarehouseId.HasValue)
            .Select(x => x.WarehouseId!.Value)
            .Distinct()
            .ToArray();

        var warehouseNames = warehouseIds.Length == 0
            ? new Dictionary<Guid, string>()
            : await db.Warehouses
                .AsNoTracking()
                .Where(x => x.CompanyId == companyId && warehouseIds.Contains(x.Id))
                .ToDictionaryAsync(x => x.Id, x => x.Name, cancellationToken);

        return connections.Select(x => ToView(
            x,
            x.WarehouseId is Guid warehouseId &&
            warehouseNames.TryGetValue(warehouseId, out var name)
                ? name
                : null)).ToArray();
    }

    public async Task<CreatedEcosystemConnectionView> CreateConnectionAsync(
        Guid companyId,
        Guid userId,
        CreateEcosystemConnectionRequest request,
        CancellationToken cancellationToken = default)
    {
        var productKey = request.ProductKey.Trim().ToLowerInvariant();
        if (!ProductScopes.TryGetValue(productKey, out var allowedScopes))
        {
            throw new ArgumentException("محصول انتخاب‌شده در اکوسیستم زر پشتیبانی نمی‌شود.");
        }

        var displayName = request.DisplayName.Trim();
        if (displayName.Length is < 2 or > 120)
        {
            throw new ArgumentException("نام اتصال باید بین ۲ تا ۱۲۰ نویسه باشد.");
        }

        var requestedScopes = request.Scopes
            .Where(x => !string.IsNullOrWhiteSpace(x))
            .Select(x => x.Trim().ToLowerInvariant())
            .Distinct(StringComparer.OrdinalIgnoreCase)
            .OrderBy(x => x, StringComparer.OrdinalIgnoreCase)
            .ToArray();

        if (requestedScopes.Length == 0 ||
            requestedScopes.Any(x => !allowedScopes.Contains(x)))
        {
            throw new ArgumentException("مجوزهای انتخاب‌شده برای این محصول معتبر نیستند.");
        }

        if (productKey == "zervan" &&
            !requestedScopes.Contains("calendar.events.read", StringComparer.OrdinalIgnoreCase))
        {
            throw new ArgumentException("برای اتصال زروان، دسترسی خواندن رویدادهای تقویم الزامی است.");
        }

        if (productKey == "maal" &&
            !requestedScopes.Contains("catalog.read", StringComparer.OrdinalIgnoreCase))
        {
            throw new ArgumentException("برای اتصال مال، دسترسی خواندن کاتالوگ کالا الزامی است.");
        }

        if (requestedScopes.Contains("catalog.cost.read", StringComparer.OrdinalIgnoreCase) &&
            !requestedScopes.Contains("catalog.read", StringComparer.OrdinalIgnoreCase))
        {
            throw new ArgumentException("نمایش بهای خرید به مجوز کاتالوگ کالا نیاز دارد.");
        }

        if (requestedScopes.Contains("inventory.cost.read", StringComparer.OrdinalIgnoreCase) &&
            !requestedScopes.Contains("inventory.read", StringComparer.OrdinalIgnoreCase))
        {
            throw new ArgumentException("نمایش ارزش موجودی به مجوز خواندن موجودی نیاز دارد.");
        }

        if (requestedScopes.Contains("sales.write", StringComparer.OrdinalIgnoreCase) &&
            (!requestedScopes.Contains("catalog.read", StringComparer.OrdinalIgnoreCase) ||
             !requestedScopes.Contains("inventory.read", StringComparer.OrdinalIgnoreCase) ||
             !requestedScopes.Contains("warehouse.read", StringComparer.OrdinalIgnoreCase)))
        {
            throw new ArgumentException("برای ثبت فروش مال، دسترسی موجودی و انبار انتخاب‌شده نیز الزامی است.");
        }

        if (requestedScopes.Contains("inventory.read", StringComparer.OrdinalIgnoreCase))
        {
            if (!requestedScopes.Contains("warehouse.read", StringComparer.OrdinalIgnoreCase))
            {
                throw new ArgumentException("برای نمایش موجودی، مجوز مشاهده انبار نیز لازم است.");
            }

            if (request.WarehouseId is not Guid warehouseId)
            {
                throw new ArgumentException("برای دسترسی موجودی، انبار مرتبط را انتخاب کنید.");
            }

            var warehouseExists = await db.Warehouses.AnyAsync(
                x => x.Id == warehouseId &&
                     x.CompanyId == companyId &&
                     x.IsActive,
                cancellationToken);
            if (!warehouseExists)
            {
                throw new ArgumentException("انبار انتخاب‌شده متعلق به این شرکت نیست یا غیرفعال است.");
            }
        }
        else if (request.WarehouseId.HasValue)
        {
            throw new ArgumentException("انتخاب انبار فقط همراه با مجوز خواندن موجودی مجاز است.");
        }

        var token = "zarr_int_" + Base64Url(RandomNumberGenerator.GetBytes(32));
        var now = DateTimeOffset.UtcNow;
        var connection = new EcosystemConnection
        {
            CompanyId = companyId,
            CreatedByUserId = userId,
            ProductKey = productKey,
            DisplayName = displayName,
            ScopesJson = JsonSerializer.Serialize(requestedScopes),
            WarehouseId = request.WarehouseId,
            TokenHash = HashToken(token),
            CreatedAt = now,
            ExpiresAt = now.Add(ConnectionLifetime)
        };

        db.EcosystemConnections.Add(connection);
        await db.SaveChangesAsync(cancellationToken);

        string? warehouseName = null;
        if (connection.WarehouseId is Guid id)
        {
            warehouseName = await db.Warehouses
                .Where(x => x.Id == id && x.CompanyId == companyId)
                .Select(x => x.Name)
                .FirstOrDefaultAsync(cancellationToken);
        }

        return new CreatedEcosystemConnectionView(
            ToView(connection, warehouseName),
            token);
    }

    public async Task<bool> RevokeConnectionAsync(
        Guid companyId,
        Guid connectionId,
        CancellationToken cancellationToken = default)
    {
        var connection = await db.EcosystemConnections
            .FirstOrDefaultAsync(
                x => x.Id == connectionId && x.CompanyId == companyId,
                cancellationToken);

        if (connection is null) return false;
        if (connection.RevokedAt.HasValue) return true;

        connection.RevokedAt = DateTimeOffset.UtcNow;
        await db.SaveChangesAsync(cancellationToken);
        return true;
    }

    public async Task<EcosystemConnection?> ResolveConnectionAsync(
        string? accessToken,
        string expectedProduct,
        CancellationToken cancellationToken = default)
    {
        if (string.IsNullOrWhiteSpace(accessToken) ||
            !accessToken.StartsWith("zarr_int_", StringComparison.Ordinal))
        {
            return null;
        }

        var tokenHash = HashToken(accessToken);
        var normalizedProduct = expectedProduct.Trim().ToLowerInvariant();
        var now = DateTimeOffset.UtcNow;
        // TokenHash is unique and high entropy. Apply DateTimeOffset/status
        // checks after materializing one row for SQLite/PostgreSQL parity.
        var connection = await db.EcosystemConnections
            .FirstOrDefaultAsync(
                x => x.TokenHash == tokenHash,
                cancellationToken);

        if (connection is null ||
            connection.ProductKey != normalizedProduct ||
            connection.RevokedAt.HasValue ||
            connection.ExpiresAt <= now)
        {
            return null;
        }

        if (!connection.LastUsedAt.HasValue ||
            now - connection.LastUsedAt.Value >= LastUsedWriteInterval)
        {
            connection.LastUsedAt = now;
            await db.SaveChangesAsync(cancellationToken);
        }

        return connection;
    }

    public static bool HasScope(EcosystemConnection connection, string scope)
    {
        try
        {
            var scopes = JsonSerializer.Deserialize<string[]>(connection.ScopesJson)
                ?? [];
            return scopes.Contains(scope, StringComparer.OrdinalIgnoreCase);
        }
        catch (JsonException)
        {
            return false;
        }
    }

    public static IReadOnlyList<string> GetScopes(EcosystemConnection connection)
    {
        try
        {
            return JsonSerializer.Deserialize<string[]>(connection.ScopesJson) ?? [];
        }
        catch (JsonException)
        {
            return [];
        }
    }

    private static EcosystemConnectionView ToView(
        EcosystemConnection connection,
        string? warehouseName)
    {
        var status = connection.RevokedAt.HasValue
            ? "Revoked"
            : connection.ExpiresAt <= DateTimeOffset.UtcNow
                ? "Expired"
                : "Connected";

        return new EcosystemConnectionView(
            connection.Id,
            connection.ProductKey,
            connection.DisplayName,
            GetScopes(connection),
            connection.WarehouseId,
            warehouseName,
            status,
            connection.CreatedAt,
            connection.ExpiresAt,
            connection.LastUsedAt);
    }

    private static string HashToken(string token)
        => Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(token)));

    private static string Base64Url(byte[] value)
        => Convert.ToBase64String(value)
            .TrimEnd('=')
            .Replace('+', '-')
            .Replace('/', '_');
}
