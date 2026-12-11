using Microsoft.EntityFrameworkCore;

namespace ERPAccounting.Api.Infrastructure;

public static class EcosystemSchemaBootstrapper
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
                    $"Unsupported provider for ecosystem schema: {provider}");

        foreach (var command in commands)
        {
            await db.Database.ExecuteSqlRawAsync(command, cancellationToken);
        }
    }

    private static readonly string[] SqliteCommands =
    [
        """
        CREATE TABLE IF NOT EXISTS ecosystem_company_settings (
            "CompanyId" TEXT NOT NULL CONSTRAINT "PK_ecosystem_company_settings" PRIMARY KEY,
            "MobileCompanionEnabled" INTEGER NOT NULL DEFAULT 1,
            "UpdatedAt" TEXT NOT NULL,
            FOREIGN KEY ("CompanyId") REFERENCES companies ("Id") ON DELETE CASCADE
        );
        """,
        """
        CREATE TABLE IF NOT EXISTS ecosystem_connections (
            "Id" TEXT NOT NULL CONSTRAINT "PK_ecosystem_connections" PRIMARY KEY,
            "CompanyId" TEXT NOT NULL,
            "CreatedByUserId" TEXT NOT NULL,
            "ProductKey" TEXT NOT NULL,
            "DisplayName" TEXT NOT NULL,
            "ScopesJson" TEXT NOT NULL,
            "WarehouseId" TEXT NULL,
            "TokenHash" TEXT NOT NULL,
            "CreatedAt" TEXT NOT NULL,
            "ExpiresAt" TEXT NOT NULL,
            "LastUsedAt" TEXT NULL,
            "RevokedAt" TEXT NULL,
            FOREIGN KEY ("CompanyId") REFERENCES companies ("Id") ON DELETE CASCADE,
            FOREIGN KEY ("CreatedByUserId") REFERENCES users ("Id") ON DELETE RESTRICT,
            FOREIGN KEY ("WarehouseId") REFERENCES warehouses ("Id") ON DELETE SET NULL
        );
        """,
        """
        CREATE UNIQUE INDEX IF NOT EXISTS "IX_ecosystem_connections_TokenHash"
        ON ecosystem_connections ("TokenHash");
        """,
        """
        CREATE INDEX IF NOT EXISTS "IX_ecosystem_connections_CompanyId_ProductKey_RevokedAt"
        ON ecosystem_connections ("CompanyId", "ProductKey", "RevokedAt");
        """
    ];

    private static readonly string[] PostgresCommands =
    [
        """
        CREATE TABLE IF NOT EXISTS ecosystem_company_settings (
            "CompanyId" uuid NOT NULL CONSTRAINT "PK_ecosystem_company_settings" PRIMARY KEY,
            "MobileCompanionEnabled" boolean NOT NULL DEFAULT TRUE,
            "UpdatedAt" timestamp with time zone NOT NULL,
            FOREIGN KEY ("CompanyId") REFERENCES companies ("Id") ON DELETE CASCADE
        );
        """,
        """
        CREATE TABLE IF NOT EXISTS ecosystem_connections (
            "Id" uuid NOT NULL CONSTRAINT "PK_ecosystem_connections" PRIMARY KEY,
            "CompanyId" uuid NOT NULL,
            "CreatedByUserId" uuid NOT NULL,
            "ProductKey" character varying(40) NOT NULL,
            "DisplayName" character varying(120) NOT NULL,
            "ScopesJson" text NOT NULL,
            "WarehouseId" uuid NULL,
            "TokenHash" character varying(128) NOT NULL,
            "CreatedAt" timestamp with time zone NOT NULL,
            "ExpiresAt" timestamp with time zone NOT NULL,
            "LastUsedAt" timestamp with time zone NULL,
            "RevokedAt" timestamp with time zone NULL,
            FOREIGN KEY ("CompanyId") REFERENCES companies ("Id") ON DELETE CASCADE,
            FOREIGN KEY ("CreatedByUserId") REFERENCES users ("Id") ON DELETE RESTRICT,
            FOREIGN KEY ("WarehouseId") REFERENCES warehouses ("Id") ON DELETE SET NULL
        );
        """,
        """
        CREATE UNIQUE INDEX IF NOT EXISTS "IX_ecosystem_connections_TokenHash"
        ON ecosystem_connections ("TokenHash");
        """,
        """
        CREATE INDEX IF NOT EXISTS "IX_ecosystem_connections_CompanyId_ProductKey_RevokedAt"
        ON ecosystem_connections ("CompanyId", "ProductKey", "RevokedAt");
        """
    ];
}
