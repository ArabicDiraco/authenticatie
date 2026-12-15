using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Authentic.Api.Data.Migrations
{
    /// <inheritdoc />
    public partial class LoginApprovals : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.EnsureSchema(
                name: "approvals");

            migrationBuilder.CreateTable(
                name: "device_keys",
                schema: "approvals",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    user_id = table.Column<Guid>(type: "uuid", nullable: false),
                    public_key = table.Column<byte[]>(type: "bytea", maxLength: 65, nullable: false),
                    name = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: false),
                    created_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    last_used_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    revoked_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_device_keys", x => x.id);
                });

            migrationBuilder.CreateTable(
                name: "login_requests",
                schema: "approvals",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    client_id = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: false),
                    channel = table.Column<string>(type: "character varying(8)", maxLength: 8, nullable: false),
                    scan_token_hash = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: false),
                    code = table.Column<string>(type: "character varying(6)", maxLength: 6, nullable: false),
                    challenge = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: false),
                    status = table.Column<string>(type: "character varying(16)", maxLength: 16, nullable: false),
                    created_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    expires_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    claimed_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    decided_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    user_id = table.Column<Guid>(type: "uuid", nullable: true),
                    device_key_id = table.Column<Guid>(type: "uuid", nullable: true),
                    signature = table.Column<string>(type: "character varying(200)", maxLength: 200, nullable: true),
                    requester_ip = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: true),
                    requester_user_agent = table.Column<string>(type: "character varying(200)", maxLength: 200, nullable: true),
                    requester_location = table.Column<string>(type: "character varying(100)", maxLength: 100, nullable: true),
                    amount = table.Column<decimal>(type: "numeric(14,2)", precision: 14, scale: 2, nullable: true),
                    currency = table.Column<string>(type: "character varying(3)", maxLength: 3, nullable: true),
                    recipient = table.Column<string>(type: "character varying(140)", maxLength: 140, nullable: true),
                    return_url = table.Column<string>(type: "character varying(500)", maxLength: 500, nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_login_requests", x => x.id);
                });

            migrationBuilder.CreateIndex(
                name: "IX_device_keys_public_key",
                schema: "approvals",
                table: "device_keys",
                column: "public_key",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_device_keys_user_id",
                schema: "approvals",
                table: "device_keys",
                column: "user_id");

            migrationBuilder.CreateIndex(
                name: "IX_login_requests_client_id_created_at",
                schema: "approvals",
                table: "login_requests",
                columns: new[] { "client_id", "created_at" });

            migrationBuilder.CreateIndex(
                name: "IX_login_requests_user_id",
                schema: "approvals",
                table: "login_requests",
                column: "user_id");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "device_keys",
                schema: "approvals");

            migrationBuilder.DropTable(
                name: "login_requests",
                schema: "approvals");
        }
    }
}
