using System.Reflection;
using Apps2Samsung.Configuration;

namespace KinoletInstaller;

/// <summary>What the engine asks about an install. Most of it is for other apps and stays empty.</summary>
public sealed class Settings : IAppConfig
{
    /// <summary>The certificate lives here: with it, the next Kinolet installs over this one without a sign-in.</summary>
    public static readonly string Folder = Environment.GetEnvironmentVariable("KINOLET_INSTALLER_DIR") is { Length: > 0 } d
        ? d
        : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData, Environment.SpecialFolderOption.Create), "KinoletInstaller");

    public static string Certificates => Path.Combine(Folder, "Certificate");

    public static void Prepare()
    {
        // The folder had another name up to 1.0.7. Its certificate is taken over, or everyone signs in to Samsung again.
        if (!Directory.Exists(Folder) && Path.GetDirectoryName(Folder) is { } parent && Directory.Exists(parent))
            foreach (var old in Directory.EnumerateDirectories(parent, "*Installer"))
                if (File.Exists(Path.Combine(old, "ca", "vd_tizen_dev_author_ca.cer")) && Directory.Exists(Path.Combine(old, "Certificate")))
                {
                    try { Directory.Move(old, Folder); } catch (IOException) { }
                    break;
                }
        Directory.CreateDirectory(Folder);
        // The engine keeps the certificate's password next to it, so only this user may look in.
        if (!OperatingSystem.IsWindows())
            File.SetUnixFileMode(Folder, UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
    }

    /// <summary>Samsung's certificate authorities, written out because the engine reads them from a folder.</summary>
    public static string Authorities()
    {
        var dir = Path.Combine(Folder, "ca");
        Directory.CreateDirectory(dir);
        foreach (var name in new[] { "vd_tizen_dev_author_ca.cer", "vd_tizen_dev_public2.crt", "vd_tizen_dev_partner2.crt" })
        {
            using var from = Assembly.GetExecutingAssembly().GetManifestResourceStream("ca." + name)
                ?? throw new InvalidOperationException($"{name} is missing from this build");
            using var to = File.Create(Path.Combine(dir, name));
            from.CopyTo(to);
        }
        return dir;
    }

    public bool DeletePreviousInstall { get; set; }
    public bool OpenAfterInstall { get; set; } = true;
    public bool KeepWgtFile { get; set; }
    public bool TryOverwrite { get; set; } = true; // it asks first, see Engine.Install
    public string CertificateStorePath => Certificates;

    public bool ShowAllJellyfinVersions { get; set; }
    public string GitHubToken => "";
    public bool PartnerSigning { get; set; }
    public bool RequiresPartnerSigning { get; set; }
    public bool ForceSamsungLogin { get; set; }
    public string ManualDuids { get; set; } = "";
    public string CustomAppIconsJson { get; set; } = "";
    public string CustomAppTitlesJson { get; set; } = "";
    public string TvAppChannelsJson { get; set; } = "";
    public string AppUserSettingsJson { get; set; } = "";
    public string PackageIdRenamesJson { get; set; } = "";
    public string ImmiTvServerUrl => "";
    public string ImmiTvEmail => "";
    public string ImmiTvPassword => "";
    public string ImmiTvApiKey => "";
    public bool TizenTubeProxyOverride => false;
    public string TizenTubeProxyHost => "";
    public string CameraPipConfigJson => "";
    public string JellyfinFullUrl => "";
    public string JellyfinServerLocalAddress => "";
    public string JellyfinAccessToken => "";
    public string JellyfinUserId => "";
    public string JellyfinServerId => "";
    public string JellyfinServerName => "";
    public bool UseServerScripts => false;
    public bool PatchYoutubePlugin => false;
    public bool EnableDevLogs => false;
    public string CustomCss => "";
    public string DisabledPluginIds => "";
    public string LocalIp => "";
}
