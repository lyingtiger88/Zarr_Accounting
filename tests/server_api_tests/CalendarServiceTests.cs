using ERPAccounting.Api.Calendar;
using ERPAccounting.Api.Contracts;
using ERPAccounting.Api.Domain;
using ERPAccounting.Api.Infrastructure;
using Microsoft.Data.Sqlite;
using Microsoft.EntityFrameworkCore;
using Xunit;

namespace ERPAccounting.Api.Tests;

public sealed class CalendarServiceTests
{
    [Fact]
    public async Task EventCanBeCreatedUpdatedAndRejectsStaleRevision()
    {
        await using var fixture = await TestFixture.CreateAsync();
        var service = new CalendarService(fixture.Db);
        var eventId = Guid.NewGuid();
        var eventDate = new DateOnly(2026, 12, 20);

        var created = await service.UpsertEventAsync(
            fixture.Company.Id,
            fixture.User.Id,
            eventId,
            new UpsertCalendarEventRequest(
                eventId,
                "پیگیری مشتری",
                "تماس برای تسویه",
                CalendarEventType.Task,
                CalendarEventStatus.Open,
                eventDate,
                "09:00",
                "09:30",
                false,
                15,
                null,
                null,
                CalendarFinancialDirection.None,
                null,
                null,
                null,
                0));

        Assert.Equal(1, created.Revision);
        Assert.Equal("پیگیری مشتری", created.Title);
        Assert.Equal("09:00", created.StartTime);

        var updated = await service.UpsertEventAsync(
            fixture.Company.Id,
            fixture.User.Id,
            eventId,
            new UpsertCalendarEventRequest(
                eventId,
                "پیگیری مشتری - انجام شد",
                null,
                CalendarEventType.Task,
                CalendarEventStatus.Completed,
                eventDate,
                null,
                null,
                true,
                null,
                null,
                null,
                CalendarFinancialDirection.None,
                null,
                null,
                null,
                1));

        Assert.Equal(2, updated.Revision);
        Assert.Equal(nameof(CalendarEventStatus.Completed), updated.Status);

        await Assert.ThrowsAsync<InvalidOperationException>(() =>
            service.UpsertEventAsync(
                fixture.Company.Id,
                fixture.User.Id,
                eventId,
                new UpsertCalendarEventRequest(
                    eventId,
                    "ویرایش قدیمی",
                    null,
                    CalendarEventType.Task,
                    CalendarEventStatus.Open,
                    eventDate,
                    null,
                    null,
                    true,
                    null,
                    null,
                    null,
                    CalendarFinancialDirection.None,
                    null,
                    null,
                    null,
                    1)));
    }

    [Fact]
    public async Task RetryingAnAlreadyAppliedCreateIsIdempotent()
    {
        await using var fixture = await TestFixture.CreateAsync();
        var service = new CalendarService(fixture.Db);
        var eventId = Guid.NewGuid();
        var request = new UpsertCalendarEventRequest(
            eventId,
            "تماس پیگیری",
            null,
            CalendarEventType.Reminder,
            CalendarEventStatus.Open,
            new DateOnly(2026, 12, 21),
            "10:00",
            null,
            false,
            10,
            null,
            null,
            CalendarFinancialDirection.None,
            null,
            null,
            null,
            0);

        var first = await service.UpsertEventAsync(
            fixture.Company.Id, fixture.User.Id, eventId, request);
        var retry = await service.UpsertEventAsync(
            fixture.Company.Id, fixture.User.Id, eventId, request);

        Assert.Equal(1, first.Revision);
        Assert.Equal(1, retry.Revision);
        Assert.Equal(first.UpdatedAt, retry.UpdatedAt);
        Assert.Equal(1, await fixture.Db.CalendarEvents.CountAsync());
    }

    [Fact]
    public async Task FinancialCommitmentsAreSummarizedWithoutMixingCurrencies()
    {
        await using var fixture = await TestFixture.CreateAsync();
        var service = new CalendarService(fixture.Db);
        var date = new DateOnly(2026, 12, 22);

        await CreateCommitmentAsync(
            service, fixture, date, "Incoming", 1200m, "USD");
        await CreateCommitmentAsync(
            service, fixture, date, "Incoming", 800m, "USD");
        await CreateCommitmentAsync(
            service, fixture, date, "Incoming", 2500000m, "IRR");
        await CreateCommitmentAsync(
            service, fixture, date, "Outgoing", 400m, "EUR");

        var overview = await service.GetOverviewAsync(
            fixture.Company.Id,
            new DateOnly(2026, 12, 1),
            new DateOnly(2026, 12, 31));

        Assert.Equal(4, overview.Summary.EventCount);
        Assert.Equal(2, overview.Summary.PlannedIncoming.Count);
        Assert.Contains(
            overview.Summary.PlannedIncoming,
            x => x.CurrencyCode == "USD" && x.Amount == 2000m);
        Assert.Contains(
            overview.Summary.PlannedIncoming,
            x => x.CurrencyCode == "IRR" && x.Amount == 2500000m);
        Assert.Contains(
            overview.Summary.PlannedOutgoing,
            x => x.CurrencyCode == "EUR" && x.Amount == 400m);
    }

    [Fact]
    public async Task CalendarEventsAreIsolatedByCompanyAndSoftDeleteIsSynced()
    {
        await using var fixture = await TestFixture.CreateAsync();
        var service = new CalendarService(fixture.Db);
        var eventId = Guid.NewGuid();
        var date = new DateOnly(2026, 12, 23);

        await service.UpsertEventAsync(
            fixture.Company.Id,
            fixture.User.Id,
            eventId,
            new UpsertCalendarEventRequest(
                eventId,
                "جلسه داخلی",
                null,
                CalendarEventType.Appointment,
                CalendarEventStatus.Open,
                date,
                null,
                null,
                true,
                null,
                null,
                null,
                CalendarFinancialDirection.None,
                null,
                null,
                null,
                0));

        var otherCompany = new Company { Name = "شرکت دوم" };
        fixture.Db.Companies.Add(otherCompany);
        await fixture.Db.SaveChangesAsync();

        var otherOverview = await service.GetOverviewAsync(
            otherCompany.Id,
            date,
            date);
        Assert.Empty(otherOverview.Items);

        var deleted = await service.DeleteEventAsync(
            fixture.Company.Id,
            eventId,
            revision: 1);
        Assert.True(deleted);
        Assert.True(await service.DeleteEventAsync(
            fixture.Company.Id,
            eventId,
            revision: 1));

        var ownerOverview = await service.GetOverviewAsync(
            fixture.Company.Id,
            date,
            date);
        var tombstone = Assert.Single(ownerOverview.Items);
        Assert.True(tombstone.IsDeleted);
        Assert.Equal(2, tombstone.Revision);
        Assert.Equal(0, ownerOverview.Summary.EventCount);
    }

    [Fact]
    public async Task FinancialCommitmentRequiresPositiveAmountAndDirection()
    {
        await using var fixture = await TestFixture.CreateAsync();
        var service = new CalendarService(fixture.Db);
        var eventId = Guid.NewGuid();

        await Assert.ThrowsAsync<ArgumentException>(() =>
            service.UpsertEventAsync(
                fixture.Company.Id,
                fixture.User.Id,
                eventId,
                new UpsertCalendarEventRequest(
                    eventId,
                    "تعهد نامعتبر",
                    null,
                    CalendarEventType.FinancialCommitment,
                    CalendarEventStatus.Open,
                    new DateOnly(2026, 12, 24),
                    null,
                    null,
                    true,
                    null,
                    0m,
                    "IRR",
                    CalendarFinancialDirection.Incoming,
                    null,
                    null,
                    null,
                    0)));
    }

    private static Task<CalendarEventView> CreateCommitmentAsync(
        CalendarService service,
        TestFixture fixture,
        DateOnly date,
        string direction,
        decimal amount,
        string currency)
    {
        var eventId = Guid.NewGuid();
        return service.UpsertEventAsync(
            fixture.Company.Id,
            fixture.User.Id,
            eventId,
            new UpsertCalendarEventRequest(
                eventId,
                "تعهد مالی",
                null,
                CalendarEventType.FinancialCommitment,
                CalendarEventStatus.Open,
                date,
                null,
                null,
                true,
                60,
                amount,
                currency,
                Enum.Parse<CalendarFinancialDirection>(direction),
                null,
                null,
                null,
                0));
    }

    private sealed class TestFixture : IAsyncDisposable
    {
        private TestFixture(
            SqliteConnection connection,
            AppDbContext db,
            Company company,
            AppUser user)
        {
            Connection = connection;
            Db = db;
            Company = company;
            User = user;
        }

        private SqliteConnection Connection { get; }
        public AppDbContext Db { get; }
        public Company Company { get; }
        public AppUser User { get; }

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
                Username = "calendar-owner",
                DisplayName = "مدیر",
                PasswordHash = "test-hash",
                Role = UserRole.Owner
            };
            db.Users.Add(user);
            await db.SaveChangesAsync();

            return new TestFixture(connection, db, company, user);
        }

        public async ValueTask DisposeAsync()
        {
            await Db.DisposeAsync();
            await Connection.DisposeAsync();
        }
    }
}
