namespace Chess.Application.Common.Options;

public sealed class OwnerSetupOptions
{
    public const string SectionName = "OwnerSetup";

    public string Email { get; set; } = string.Empty;
}
