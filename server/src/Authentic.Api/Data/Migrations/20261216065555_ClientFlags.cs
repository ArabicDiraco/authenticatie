using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Authentic.Api.Data.Migrations
{
    /// <inheritdoc />
    public partial class ClientFlags : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "client_flags",
                schema: "approvals",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    client_id = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: false),
                    user_id = table.Column<Guid>(type: "uuid", nullable: false),
                    subject = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: false),
                    reason = table.Column<string>(type: "character varying(40)", maxLength: 40, nullable: false),
                    reference = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: true),
                    login_request_id = table.Column<Guid>(type: "uuid", nullable: true),
                    created_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    expires_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    cleared_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_client_flags", x => x.id);
                    table.ForeignKey(
                        name: "FK_client_flags_users_user_id",
                        column: x => x.user_id,
                        principalSchema: "identity",
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "IX_client_flags_client_id_subject",
                schema: "approvals",
                table: "client_flags",
                columns: new[] { "client_id", "subject" });

            migrationBuilder.CreateIndex(
                name: "IX_client_flags_client_id_user_id",
                schema: "approvals",
                table: "client_flags",
                columns: new[] { "client_id", "user_id" });

            migrationBuilder.CreateIndex(
                name: "IX_client_flags_user_id",
                schema: "approvals",
                table: "client_flags",
                column: "user_id");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "client_flags",
                schema: "approvals");
        }
    }
}
