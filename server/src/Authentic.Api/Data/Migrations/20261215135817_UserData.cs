using System;
using Microsoft.EntityFrameworkCore.Migrations;
using Npgsql.EntityFrameworkCore.PostgreSQL.Metadata;

#nullable disable

namespace Authentic.Api.Data.Migrations
{
    /// <inheritdoc />
    public partial class UserData : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.EnsureSchema(
                name: "profile");

            migrationBuilder.CreateTable(
                name: "deletion_requests",
                schema: "profile",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    user_id = table.Column<Guid>(type: "uuid", nullable: false),
                    status = table.Column<string>(type: "character varying(16)", maxLength: 16, nullable: false),
                    requested_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    scheduled_for = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    cancelled_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    completed_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_deletion_requests", x => x.id);
                });

            migrationBuilder.CreateTable(
                name: "user_consents",
                schema: "profile",
                columns: table => new
                {
                    id = table.Column<long>(type: "bigint", nullable: false)
                        .Annotation("Npgsql:ValueGenerationStrategy", NpgsqlValueGenerationStrategy.IdentityAlwaysColumn),
                    user_id = table.Column<Guid>(type: "uuid", nullable: false),
                    purpose = table.Column<string>(type: "character varying(32)", maxLength: 32, nullable: false),
                    granted = table.Column<bool>(type: "boolean", nullable: false),
                    policy_version = table.Column<string>(type: "character varying(32)", maxLength: 32, nullable: false),
                    recorded_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    ip = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_user_consents", x => x.id);
                });

            migrationBuilder.CreateTable(
                name: "user_profiles",
                schema: "profile",
                columns: table => new
                {
                    user_id = table.Column<Guid>(type: "uuid", nullable: false),
                    first_name_enc = table.Column<string>(type: "character varying(400)", maxLength: 400, nullable: true),
                    middle_name_enc = table.Column<string>(type: "character varying(400)", maxLength: 400, nullable: true),
                    last_name_enc = table.Column<string>(type: "character varying(400)", maxLength: 400, nullable: true),
                    date_of_birth_enc = table.Column<string>(type: "character varying(200)", maxLength: 200, nullable: true),
                    preferred_language = table.Column<string>(type: "character varying(35)", maxLength: 35, nullable: true),
                    time_zone = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: true),
                    created_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    updated_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_user_profiles", x => x.user_id);
                    table.ForeignKey(
                        name: "FK_user_profiles_users_user_id",
                        column: x => x.user_id,
                        principalSchema: "identity",
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "IX_deletion_requests_status_scheduled_for",
                schema: "profile",
                table: "deletion_requests",
                columns: new[] { "status", "scheduled_for" });

            migrationBuilder.CreateIndex(
                name: "ux_deletion_requests_one_pending_per_user",
                schema: "profile",
                table: "deletion_requests",
                column: "user_id",
                unique: true,
                filter: "status = 'pending'");

            migrationBuilder.CreateIndex(
                name: "IX_user_consents_user_id_purpose_id",
                schema: "profile",
                table: "user_consents",
                columns: new[] { "user_id", "purpose", "id" });

            // Consent records are evidence (GDPR art. 7(1)): append-only, like the audit log.
            migrationBuilder.Sql("""
                CREATE FUNCTION profile.reject_consent_change() RETURNS trigger LANGUAGE plpgsql AS $$
                BEGIN
                    RAISE EXCEPTION 'profile.user_consents is append-only';
                END;
                $$;
                CREATE TRIGGER user_consents_append_only
                    BEFORE UPDATE OR DELETE ON profile.user_consents
                    FOR EACH ROW EXECUTE FUNCTION profile.reject_consent_change();
                CREATE TRIGGER user_consents_no_truncate
                    BEFORE TRUNCATE ON profile.user_consents
                    FOR EACH STATEMENT EXECUTE FUNCTION profile.reject_consent_change();
                """);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.Sql("""
                DROP TRIGGER IF EXISTS user_consents_no_truncate ON profile.user_consents;
                DROP TRIGGER IF EXISTS user_consents_append_only ON profile.user_consents;
                DROP FUNCTION IF EXISTS profile.reject_consent_change();
                """);

            migrationBuilder.DropTable(
                name: "deletion_requests",
                schema: "profile");

            migrationBuilder.DropTable(
                name: "user_consents",
                schema: "profile");

            migrationBuilder.DropTable(
                name: "user_profiles",
                schema: "profile");
        }
    }
}
