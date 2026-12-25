using System.ComponentModel.DataAnnotations;

namespace Chess.Application.Common.Options;

public sealed class CorsOptions
{
    public const string SectionName = "Cors";

    [Required]
    [MinLength(1, ErrorMessage = "At least one allowed CORS origin must be configured.")]
    public string[] AllowedOrigins { get; set; } = [];
}
