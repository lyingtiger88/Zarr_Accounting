using Microsoft.EntityFrameworkCore;

namespace ERPAccounting.Api.Infrastructure;

public static class CalendarSchemaBootstrapper
{
    public static async Task EnsureAsync(
        AppDbContext db,
        CancellationToken cancellationToken = default)
    {
        var provider = db.Database.ProviderName ?? string.Empty;
        var commands = provider.Contains("Sqlite", StringComparison.OrdinalIgnoreCase)
            ? SqliteCommands
            : provider.Contains("Npgsql", StringComparison.OrdinalIgnoreCase)
                ? PostgresCommands
                : throw new InvalidOperationException(
                    $"Unsupported provider for calendar schema: {provider}");

        foreach (var command in commands)
        {
            await db.Database.ExecuteSqlRawAsync(command, cancellationToken);
        }
    }

    private static readonly string[] SqliteCommands =
    [
        """
        CREATE TABLE IF NOT EXISTS calendar_events (
            "Id" TEXT NOT NULL CONSTRAINT "PK_calendar_events" PRIMARY KEY,
            "CompanyId" TEXT NOT NULL,
            "CreatedByUserId" TEXT NOT NULL,
            "AssignedToUserId" TEXT NULL,
            "Title" TEXT NOT NULL,
            "Description" TEXT NULL,
            "Type" TEXT NOT NULL,
            "Status" TEXT NOT NULL,
            "EventDate" TEXT NOT NULL,
            "StartTime" TEXT NULL,
            "EndTime" TEXT NULL,
            "IsAllDay" INTEGER NOT NULL DEFAULT 1,
            "ReminderMinutesBefore" INTEGER NULL,
            "Amount" TEXT NULL,
            "CurrencyCode" TEXT NULL,
            "FinancialDirection" TEXT NOT NULL DEFAULT 'None',
            "LinkedEntityType" TEXT NULL,
            "LinkedEntityId" TEXT NULL,
            "Revision" INTEGER NOT NULL DEFAULT 1,
            "CreatedAt" TEXT NOT NULL,
            "UpdatedAt" TEXT NOT NULL,
            "IsDeleted" INTEGER NOT NULL DEFAULT 0,
            FOREIGN KEY ("CompanyId") REFERENCES companies ("Id") ON DELETE CASCADE,
            FOREIGN KEY ("CreatedByUserId") REFERENCES users ("Id") ON DELETE RESTRICT,
            FOREIGN KEY ("AssignedToUserId") REFERENCES users ("Id") ON DELETE SET NULL
        );
        """,
        """
        CREATE INDEX IF NOT EXISTS "IX_calendar_events_CompanyId_EventDate"
        ON calendar_events ("CompanyId", "EventDate");
        """,
        """
        CREATE INDEX IF NOT EXISTS "IX_calendar_events_CompanyId_AssignedToUserId_EventDate"
        ON calendar_events ("CompanyId", "AssignedToUserId", "EventDate");
        """
    ];

    private static readonly string[] PostgresCommands =
    [
        """
        CREATE TABLE IF NOT EXISTS calendar_events (
            "Id" uuid NOT NULL CONSTRAINT "PK_calendar_events" PRIMARY KEY,
            "CompanyId" uuid NOT NULL,
            "CreatedByUserId" uuid NOT NULL,
            "AssignedToUserId" uuid NULL,
            "Title" character varying(200) NOT NULL,
            "Description" character varying(2000) NULL,
            "Type" character varying(40) NOT NULL,
            "Status" character varying(30) NOT NULL,
            "EventDate" date NOT NULL,
            "StartTime" time without time zone NULL,
            "EndTime" time without time zone NULL,
            "IsAllDay" boolean NOT NULL DEFAULT TRUE,
            "ReminderMinutesBefore" integer NULL,
            "Amount" numeric(20,4) NULL,
            "CurrencyCode" character varying(12) NULL,
            "FinancialDirection" character varying(20) NOT NULL DEFAULT 'None',
            "LinkedEntityType" character varying(60) NULL,
            "LinkedEntityId" uuid NULL,
            "Revision" integer NOT NULL DEFAULT 1,
            "CreatedAt" timestamp with time zone NOT NULL,
            "UpdatedAt" timestamp with time zone NOT NULL,
            "IsDeleted" boolean NOT NULL DEFAULT FALSE,
            FOREIGN KEY ("CompanyId") REFERENCES companies ("Id") ON DELETE CASCADE,
            FOREIGN KEY ("CreatedByUserId") REFERENCES users ("Id") ON DELETE RESTRICT,
            FOREIGN KEY ("AssignedToUserId") REFERENCES users ("Id") ON DELETE SET NULL
        );
        """,
        """
        CREATE INDEX IF NOT EXISTS "IX_calendar_events_CompanyId_EventDate"
        ON calendar_events ("CompanyId", "EventDate");
        """,
        """
        CREATE INDEX IF NOT EXISTS "IX_calendar_events_CompanyId_AssignedToUserId_EventDate"
        ON calendar_events ("CompanyId", "AssignedToUserId", "EventDate");
        """
    ];
}
