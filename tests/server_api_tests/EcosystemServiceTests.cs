using System.Security.Cryptography;
using System.Text;
using ERPAccounting.Api.Contracts;
using ERPAccounting.Api.Domain;
using ERPAccounting.Api.Ecosystem;
using ERPAccounting.Api.Infrastructure;
using Microsoft.Data.Sqlite;
using Microsoft.EntityFrameworkCore;
using Xunit;

namespace ERPAccounting.Api.Tests;

public sealed class EcosystemServiceTests
{
    [Fact]
    public async Task ZervanConnectionIssuesOneTimeScopedTokenAndCanBeRevoked()
    {
        await using var fixture = await TestFixture.CreateAsync();
        var service = new EcosystemService(fixture.Db);

        var created = await service.CreateConnectionAsync(
            fixture.Company.Id,
            fixture.User.Id,
            new CreateEcosystemConnectionRequest(
                "zervan",
                "تقویم زروان",
                ["calendar.events.read", "calendar.reminders.read"]));

        Assert.StartsWith("zarr_int_", created.AccessToken);
        Assert.Equal("Connected", created.Connection.Status);
        Assert.Contains("calendar.events.read", created.Connection.Scopes);
        Assert.DoesNotContain(
            created.AccessToken,
            (await fixture.Db.EcosystemConnections.SingleAsync()).TokenHash);

        var resolved = await service.ResolveConnectionAsync(
            created.AccessToken,
            "zervan");
        Assert.NotNull(resolved);
        Assert.True(EcosystemService.HasScope(resolved!, "calendar.events.read"));
        Assert.False(EcosystemService.HasScope(resolved!, "calendar.finance.details.read"));
        Assert.Null(await service.ResolveConnectionAsync(created.AccessToken, "maal"));

        Assert.True(await service.RevokeConnectionAsync(
            fixture.Company.Id,
            created.Connection.Id));
        Assert.Null(await service.ResolveConnectionAsync(created.AccessToken, "zervan"));
    }

    [Fact]
    public async Task MaalInventoryConnectionIsBoundToOneCompanyWarehouse()
    {
        await using var fixture = await TestFixture.CreateAsync();
        var service = new EcosystemService(fixture.Db);

        var created = await service.CreateConnectionAsync(
            fixture.Company.Id,
            fixture.User.Id,
            new CreateEcosystemConnectionRequest(
                "maal",
                "مال - فروشگاه مرکزی",
                ["catalog.read", "inventory.read", "warehouse.read"],
                fixture.Warehouse.Id));

        Assert.Equal(fixture.Warehouse.Id, created.Connection.WarehouseId);
        Assert.Equal(fixture.Warehouse.Name, created.Connection.WarehouseName);

        await Assert.ThrowsAsync<ArgumentException>(() =>
            service.CreateConnectionAsync(
                fixture.Company.Id,
                fixture.User.Id,
                new CreateEcosystemConnectionRequest(
                    "maal",
                    "مال بدون انبار",
                    ["catalog.read", "inventory.read", "warehouse.read"])));

        var otherCompany = new Company { Name = "شرکت دیگر" };
        fixture.Db.Companies.Add(otherCompany);
        var otherWarehouse = new Warehouse
        {
            CompanyId = otherCompany.Id,
            Code = "OTHER",
            Name = "انبار شرکت دیگر"
        };
        fixture.Db.Warehouses.Add(otherWarehouse);
        await fixture.Db.SaveChangesAsync();

        await Assert.ThrowsAsync<ArgumentException>(() =>
            service.CreateConnectionAsync(
                fixture.Company.Id,
                fixture.User.Id,
                new CreateEcosystemConnectionRequest(
                    "maal",
                    "مال با انبار غیرمجاز",
                    ["catalog.read", "inventory.read", "warehouse.read"],
                    otherWarehouse.Id)));
    }

    [Fact]
    public async Task MaalSalesWriteScopeRequiresInventoryAndPinnedWarehouse()
    {
        await using var fixture = await TestFixture.CreateAsync();
        var service = new EcosystemService(fixture.Db);

        await Assert.ThrowsAsync<ArgumentException>(() =>
            service.CreateConnectionAsync(
                fixture.Company.Id,
                fixture.User.Id,
                new CreateEcosystemConnectionRequest(
                    "maal",
                    "فروش بدون موجودی",
                    ["catalog.read", "sales.write"])));

        await Assert.ThrowsAsync<ArgumentException>(() =>
            service.CreateConnectionAsync(
                fixture.Company.Id,
                fixture.User.Id,
                new CreateEcosystemConnectionRequest(
                    "maal",
                    "فروش بدون کاتالوگ",
                    ["inventory.read", "warehouse.read", "sales.write"],
                    fixture.Warehouse.Id)));

        await Assert.ThrowsAsync<ArgumentException>(() =>
            service.CreateConnectionAsync(
                fixture.Company.Id,
                fixture.User.Id,
                new CreateEcosystemConnectionRequest(
                    "maal",
                    "فروش بدون مجوز انبار",
                    ["catalog.read", "inventory.read", "sales.write"],
                    fixture.Warehouse.Id)));

        await Assert.ThrowsAsync<ArgumentException>(() =>
            service.CreateConnectionAsync(
                fixture.Company.Id,
                fixture.User.Id,
                new CreateEcosystemConnectionRequest(
                    "maal",
                    "فروش بدون انبار انتخاب‌شده",
                    ["catalog.read", "inventory.read", "warehouse.read", "sales.write"])));

        var created = await service.CreateConnectionAsync(
            fixture.Company.Id,
            fixture.User.Id,
            new CreateEcosystemConnectionRequest(
                "maal",
                "فروشگاه مجاز",
                ["catalog.read", "inventory.read", "warehouse.read", "sales.write"],
                fixture.Warehouse.Id));

        Assert.Contains("sales.write", created.Connection.Scopes);
        Assert.Equal(fixture.Warehouse.Id, created.Connection.WarehouseId);
    }

    [Fact]
    public async Task MobileCompanionCanBeDisabledAndRevokesExistingAndroidSessions()
    {
        await using var fixture = await TestFixture.CreateAsync();
        var device = new TrustedDevice
        {
            CompanyId = fixture.Company.Id,
            UserId = fixture.User.Id,
            DeviceName = "Android phone",
            Platform = "Android",
            TrustState = DeviceTrustState.Trusted
        };
        fixture.Db.Devices.Add(device);
        var session = new AuthSession
        {
            CompanyId = fixture.Company.Id,
            UserId = fixture.User.Id,
            DeviceId = device.Id,
            AccessTokenHash = Convert.ToHexString(
                SHA256.HashData(Encoding.UTF8.GetBytes("access-token"))),
            RefreshTokenHash = Convert.ToHexString(
                SHA256.HashData(Encoding.UTF8.GetBytes("refresh-token"))),
            AccessExpiresAt = DateTimeOffset.UtcNow.AddMinutes(30),
            RefreshExpiresAt = DateTimeOffset.UtcNow.AddDays(30)
        };
        fixture.Db.AuthSessions.Add(session);
        await fixture.Db.SaveChangesAsync();

        var service = new EcosystemService(fixture.Db);
        var settings = await service.UpdateCompanySettingsAsync(
            fixture.Company.Id,
            mobileCompanionEnabled: false);

        Assert.False(settings.MobileCompanionEnabled);
        Assert.Equal(
            "Revoked",
            (await fixture.Db.Devices.SingleAsync()).TrustState.ToString());
        Assert.NotNull((await fixture.Db.AuthSessions.SingleAsync()).RevokedAt);

        var defaultSettings = await service.GetCompanySettingsAsync(fixture.Company.Id);
        Assert.False(defaultSettings.MobileCompanionEnabled);

        await service.UpdateCompanySettingsAsync(
            fixture.Company.Id,
            mobileCompanionEnabled: true);
        Assert.True((await service.GetCompanySettingsAsync(fixture.Company.Id))
            .MobileCompanionEnabled);
    }

    [Fact]
    public async Task UnknownOrOverPrivilegedScopesAreRejected()
    {
        await using var fixture = await TestFixture.CreateAsync();
        var service = new EcosystemService(fixture.Db);

        await Assert.ThrowsAsync<ArgumentException>(() =>
            service.CreateConnectionAsync(
                fixture.Company.Id,
                fixture.User.Id,
                new CreateEcosystemConnectionRequest(
                    "zervan",
                    "زروان",
                    ["calendar.events.read", "accounting.journal.write"])));

        await Assert.ThrowsAsync<ArgumentException>(() =>
            service.CreateConnectionAsync(
                fixture.Company.Id,
                fixture.User.Id,
                new CreateEcosystemConnectionRequest(
                    "unknown",
                    "محصول ناشناس",
                    ["calendar.events.read"])));

        await Assert.ThrowsAsync<ArgumentException>(() =>
            service.CreateConnectionAsync(
                fixture.Company.Id,
                fixture.User.Id,
                new CreateEcosystemConnectionRequest(
                    "maal",
                    "دسترسی بهای خرید بدون کاتالوگ",
                    ["catalog.cost.read"])));

        await Assert.ThrowsAsync<ArgumentException>(() =>
            service.CreateConnectionAsync(
                fixture.Company.Id,
                fixture.User.Id,
                new CreateEcosystemConnectionRequest(
                    "maal",
                    "ارزش موجودی بدون مجوز موجودی",
                    ["catalog.read", "inventory.cost.read"])));
    }

    private sealed class TestFixture : IAsyncDisposable
    {
        private TestFixture(
            SqliteConnection connection,
            AppDbContext db,
            Company company,
            AppUser user,
            Warehouse warehouse)
        {
            Connection = connection;
            Db = db;
            Company = company;
            User = user;
            Warehouse = warehouse;
        }

        private SqliteConnection Connection { get; }
        public AppDbContext Db { get; }
        public Company Company { get; }
        public AppUser User { get; }
        public Warehouse Warehouse { get; }

        public static async Task<TestFixture> CreateAsync()
        {
            var connection = new SqliteConnection("Data Source=:memory:");
            await connection.OpenAsync();
            var options = new DbContextOptionsBuilder<AppDbContext>()
                .UseSqlite(connection)
                .Options;
            var db = new AppDbContext(options);
            await db.Database.EnsureCreatedAsync();

            var company = new Company { Name = "شرکت آزمایشی" };
            db.Companies.Add(company);
            var user = new AppUser
            {
                CompanyId = company.Id,
                Username = "ecosystem-owner",
                DisplayName = "مدیر",
                PasswordHash = "test-hash",
                Role = UserRole.Owner
            };
            db.Users.Add(user);
            var warehouse = new Warehouse
            {
                CompanyId = company.Id,
                Code = "MAIN",
                Name = "انبار مرکزی"
            };
            db.Warehouses.Add(warehouse);
            await db.SaveChangesAsync();

            return new TestFixture(connection, db, company, user, warehouse);
        }

        public async ValueTask DisposeAsync()
        {
            await Db.DisposeAsync();
            await Connection.DisposeAsync();
        }
    }
}
