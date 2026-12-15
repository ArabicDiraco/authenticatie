using Authentic.Api.Approvals;
using Authentic.Api.Passkeys;
using Authentic.Api.Identity;
using Microsoft.EntityFrameworkCore;

namespace Authentic.Api.Data;

public sealed class AuthenticDbContext(DbContextOptions<AuthenticDbContext> options) : DbContext(options)
{
    public DbSet<User> Users => Set<User>();
    public DbSet<UserEmail> UserEmails => Set<UserEmail>();
    public DbSet<OtpChallenge> OtpChallenges => Set<OtpChallenge>();
    public DbSet<Session> Sessions => Set<Session>();
    public DbSet<RefreshToken> RefreshTokens => Set<RefreshToken>();
    public DbSet<AuditEvent> AuditEvents => Set<AuditEvent>();
    public DbSet<VerificationCase> VerificationCases => Set<VerificationCase>();
    public DbSet<VerificationCheck> VerificationChecks => Set<VerificationCheck>();
    public DbSet<DeviceKey> DeviceKeys => Set<DeviceKey>();
    public DbSet<LoginRequest> LoginRequests => Set<LoginRequest>();
    public DbSet<Passkey> Passkeys => Set<Passkey>();
    public DbSet<PasskeyCeremony> PasskeyCeremonies => Set<PasskeyCeremony>();

    protected override void OnModelCreating(ModelBuilder b)
    {
        b.Entity<User>(e =>
        {
            e.ToTable("users", "identity");
            e.Property(x => x.Status).HasMaxLength(16);
        });

        b.Entity<UserEmail>(e =>
        {
            e.ToTable("user_emails", "identity");
            e.Property(x => x.EmailNormalized).HasMaxLength(320);
            e.HasIndex(x => x.EmailNormalized).IsUnique();
            e.HasOne(x => x.User).WithMany(u => u.Emails).HasForeignKey(x => x.UserId);
        });

        b.Entity<OtpChallenge>(e =>
        {
            e.ToTable("otp_challenges", "auth");
            e.Property(x => x.Channel).HasMaxLength(16);
            e.Property(x => x.DestinationHash).HasMaxLength(64);
            e.Property(x => x.CodeHash).HasMaxLength(64);
            e.Property(x => x.RequestIp).HasMaxLength(64);
            e.HasIndex(x => new { x.DestinationHash, x.CreatedAt });
        });

        b.Entity<Session>(e =>
        {
            e.ToTable("sessions", "auth");
            e.Property(x => x.Ip).HasMaxLength(64);
            e.Property(x => x.UserAgent).HasMaxLength(512);
            e.Property(x => x.RevokeReason).HasMaxLength(64);
            e.HasIndex(x => x.UserId);
            e.HasOne(x => x.User).WithMany().HasForeignKey(x => x.UserId);
        });

        b.Entity<RefreshToken>(e =>
        {
            e.ToTable("refresh_tokens", "auth");
            e.Property(x => x.TokenHash).HasMaxLength(64);
            e.HasIndex(x => x.TokenHash).IsUnique();
            e.HasIndex(x => x.FamilyId);
            e.HasOne(x => x.Session).WithMany().HasForeignKey(x => x.SessionId);
        });

        b.Entity<AuditEvent>(e =>
        {
            e.ToTable("audit_events", "audit");
            e.Property(x => x.Id).UseIdentityAlwaysColumn();
            e.Property(x => x.Action).HasMaxLength(64);
            e.Property(x => x.Ip).HasMaxLength(64);
            e.Property(x => x.Details).HasColumnType("jsonb");
            e.Property(x => x.PrevHash).HasMaxLength(64);
            e.Property(x => x.Hash).HasMaxLength(64);
            e.HasIndex(x => x.UserId);
        });

        b.Entity<VerificationCase>(e =>
        {
            e.ToTable("verification_cases", "identity");
            e.Property(x => x.DocumentType).HasMaxLength(32);
            e.Property(x => x.Status).HasMaxLength(16);
            e.Property(x => x.DecisionReason).HasMaxLength(500);
            e.HasIndex(x => new { x.UserId, x.CreatedAt });
            // At most one open case per user, also under concurrent requests.
            e.HasIndex(x => x.UserId).IsUnique()
                .HasFilter("status IN ('pending', 'manual_review')")
                .HasDatabaseName("ux_verification_cases_one_open_per_user");
            e.HasMany(x => x.Checks).WithOne().HasForeignKey(x => x.CaseId);
        });

        b.Entity<VerificationCheck>(e =>
        {
            e.ToTable("verification_checks", "identity");
            e.Property(x => x.Name).HasMaxLength(32);
            e.Property(x => x.Result).HasMaxLength(16);
            e.HasIndex(x => new { x.CaseId, x.Name }).IsUnique();
        });

        b.Entity<DeviceKey>(e =>
        {
            e.ToTable("device_keys", "approvals");
            e.Property(x => x.PublicKey).HasMaxLength(65);
            e.Property(x => x.Name).HasMaxLength(64);
            e.Property(x => x.RevokeReason).HasMaxLength(32);
            e.HasIndex(x => x.PublicKey).IsUnique();
            e.HasIndex(x => x.SessionId);
            e.HasIndex(x => x.UserId);
        });

        b.Entity<Passkey>(e =>
        {
            e.ToTable("passkeys", "auth");
            e.Property(x => x.CredentialId).HasMaxLength(1023);
            e.Property(x => x.PublicKey).HasMaxLength(1024);
            e.Property(x => x.Transports).HasMaxLength(100);
            e.Property(x => x.Name).HasMaxLength(64);
            e.HasIndex(x => x.CredentialId).IsUnique();
            e.HasIndex(x => x.UserId);
        });

        b.Entity<PasskeyCeremony>(e =>
        {
            e.ToTable("passkey_ceremonies", "auth");
            e.Property(x => x.Kind).HasMaxLength(16);
            e.Property(x => x.Ip).HasMaxLength(64);
            e.HasIndex(x => new { x.UserId, x.CreatedAt });
        });

        b.Entity<LoginRequest>(e =>
        {
            e.ToTable("login_requests", "approvals");
            e.Property(x => x.ClientId).HasMaxLength(64);
            e.Property(x => x.Channel).HasMaxLength(8);
            e.Property(x => x.ScanTokenHash).HasMaxLength(64);
            e.Property(x => x.Code).HasMaxLength(6);
            e.Property(x => x.Challenge).HasMaxLength(64);
            e.Property(x => x.Status).HasMaxLength(16);
            e.Property(x => x.Signature).HasMaxLength(200);
            e.Property(x => x.RequesterIp).HasMaxLength(64);
            e.Property(x => x.RequesterUserAgent).HasMaxLength(200);
            e.Property(x => x.RequesterLocation).HasMaxLength(100);
            e.Property(x => x.Amount).HasPrecision(14, 2);
            e.Property(x => x.Currency).HasMaxLength(3);
            e.Property(x => x.Recipient).HasMaxLength(140);
            e.Property(x => x.ReturnUrl).HasMaxLength(500);
            e.HasIndex(x => new { x.ClientId, x.CreatedAt });
            e.HasIndex(x => x.UserId);
        });

        // snake_case columns
        foreach (var entity in b.Model.GetEntityTypes())
        {
            foreach (var property in entity.GetProperties())
            {
                property.SetColumnName(ToSnakeCase(property.Name));
            }
        }
    }

    private static string ToSnakeCase(string name) =>
        string.Concat(name.Select((c, i) => i > 0 && char.IsUpper(c) ? "_" + char.ToLowerInvariant(c) : char.ToLowerInvariant(c).ToString()));
}
