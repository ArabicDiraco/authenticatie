using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Authentic.Api.Data.Migrations
{
    /// <inheritdoc />
    public partial class IdentityVerification : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "verification_cases",
                schema: "identity",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    user_id = table.Column<Guid>(type: "uuid", nullable: false),
                    document_type = table.Column<string>(type: "character varying(32)", maxLength: 32, nullable: false),
                    status = table.Column<string>(type: "character varying(16)", maxLength: 16, nullable: false),
                    created_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    updated_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    decided_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    decision_reason = table.Column<string>(type: "character varying(500)", maxLength: 500, nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_verification_cases", x => x.id);
                });

            migrationBuilder.CreateTable(
                name: "verification_checks",
                schema: "identity",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    case_id = table.Column<Guid>(type: "uuid", nullable: false),
                    name = table.Column<string>(type: "character varying(32)", maxLength: 32, nullable: false),
                    result = table.Column<string>(type: "character varying(16)", maxLength: 16, nullable: false),
                    updated_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_verification_checks", x => x.id);
                    table.ForeignKey(
                        name: "FK_verification_checks_verification_cases_case_id",
                        column: x => x.case_id,
                        principalSchema: "identity",
                        principalTable: "verification_cases",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "IX_verification_cases_user_id_created_at",
                schema: "identity",
                table: "verification_cases",
                columns: new[] { "user_id", "created_at" });

            migrationBuilder.CreateIndex(
                name: "ux_verification_cases_one_open_per_user",
                schema: "identity",
                table: "verification_cases",
                column: "user_id",
                unique: true,
                filter: "status IN ('pending', 'manual_review')");

            migrationBuilder.CreateIndex(
                name: "IX_verification_checks_case_id_name",
                schema: "identity",
                table: "verification_checks",
                columns: new[] { "case_id", "name" },
                unique: true);

            // Defence in depth: the database itself refuses a "verified" case unless every
            // required check passed, and refuses new cases that don't start as pending.
            migrationBuilder.Sql("""
                CREATE FUNCTION identity.enforce_verification_rules() RETURNS trigger
                LANGUAGE plpgsql AS $$
                BEGIN
                    IF TG_OP = 'INSERT' AND NEW.status <> 'pending' THEN
                        RAISE EXCEPTION 'verification cases must start as pending';
                    END IF;
                    IF NEW.status = 'verified' AND (
                        SELECT count(*) FROM identity.verification_checks
                        WHERE case_id = NEW.id AND result = 'passed'
                          AND name IN ('document_authenticity', 'data_consistency', 'liveness', 'face_match')
                    ) < 4 THEN
                        RAISE EXCEPTION 'case % cannot be verified: not all required checks passed', NEW.id;
                    END IF;
                    RETURN NEW;
                END $$;

                CREATE TRIGGER verification_rules
                    BEFORE INSERT OR UPDATE ON identity.verification_cases
                    FOR EACH ROW EXECUTE FUNCTION identity.enforce_verification_rules();
                """);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.Sql("""
                DROP TRIGGER IF EXISTS verification_rules ON identity.verification_cases;
                DROP FUNCTION IF EXISTS identity.enforce_verification_rules();
                """);
            migrationBuilder.DropTable(
                name: "verification_checks",
                schema: "identity");

            migrationBuilder.DropTable(
                name: "verification_cases",
                schema: "identity");
        }
    }
}
