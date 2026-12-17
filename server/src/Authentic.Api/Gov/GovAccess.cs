namespace Authentic.Api.Gov;

/// <summary>
/// Government status of one user. Only users with an active row may use Gov Connect.
/// There is no endpoint that grants or revokes it: an operator adds the row after checking the
/// person's government role, and sets <see cref="RevokedAt"/> to take it away.
/// </summary>
public sealed class GovAccess
{
    public Guid UserId { get; set; }
    /// <summary>The person's IRP-ID, shown on the Gov Connect screen. Opaque to this server.</summary>
    public string IrpId { get; set; } = "";
    public DateTimeOffset GrantedAt { get; set; }
    /// <summary>Who granted it (operator name or ticket), for the record.</summary>
    public string? GrantedBy { get; set; }
    public DateTimeOffset? RevokedAt { get; set; }
}
