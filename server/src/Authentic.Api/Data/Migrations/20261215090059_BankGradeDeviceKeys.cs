using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Authentic.Api.Data.Migrations
{
    /// <inheritdoc />
    public partial class BankGradeDeviceKeys : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string>(
                name: "revoke_reason",
                schema: "approvals",
                table: "device_keys",
                type: "character varying(32)",
                maxLength: 32,
                nullable: true);

            migrationBuilder.AddColumn<Guid>(
                name: "session_id",
                schema: "approvals",
                table: "device_keys",
                type: "uuid",
                nullable: true);

            migrationBuilder.AddColumn<DateTimeOffset>(
                name: "trusted_since",
                schema: "approvals",
                table: "device_keys",
                type: "timestamp with time zone",
                nullable: false,
                defaultValue: new DateTimeOffset(new DateTime(1, 1, 1, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)));

            migrationBuilder.CreateIndex(
                name: "IX_device_keys_session_id",
                schema: "approvals",
                table: "device_keys",
                column: "session_id");

            // Existing keys: trust counts from when they were added (never from year 1), and keys
            // that aren't bound to a session are switched off; the app registers them again.
            migrationBuilder.Sql("""
                UPDATE approvals.device_keys SET trusted_since = created_at;
                UPDATE approvals.device_keys SET revoked_at = now(), revoke_reason = 'migration'
                 WHERE session_id IS NULL AND revoked_at IS NULL;
                """);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "IX_device_keys_session_id",
                schema: "approvals",
                table: "device_keys");

            migrationBuilder.DropColumn(
                name: "revoke_reason",
                schema: "approvals",
                table: "device_keys");

            migrationBuilder.DropColumn(
                name: "session_id",
                schema: "approvals",
                table: "device_keys");

            migrationBuilder.DropColumn(
                name: "trusted_since",
                schema: "approvals",
                table: "device_keys");
        }
    }
}
