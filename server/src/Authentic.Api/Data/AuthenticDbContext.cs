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
