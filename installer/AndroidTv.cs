using System.Net;
using System.Net.Sockets;
using System.Text.Json;
using Apps2Samsung.Design;
using static KinoletInstaller.Text;

namespace KinoletInstaller;

/// <summary>Kinolet on Android TVs: finding them, asking what they have, installing.</summary>
public static class AndroidTv
{
    public const string AppId = "com.rustampy.kinolet.tv";

    /// <summary>Android TV's own remote control service: open on every one of them, debugging or not.</summary>
    private const int Remote = 6466;

    private static string Key => Path.Combine(Settings.Folder, "android.key");

    private static async Task<bool> IsOpenAsync(string ip, int port, CancellationToken ct)
    {
        using var stop = CancellationTokenSource.CreateLinkedTokenSource(ct);
        stop.CancelAfter(700);
        using var tcp = new TcpClient();
        try { await tcp.ConnectAsync(ip, port, stop.Token); return true; }
        catch (Exception e) when (e is SocketException or OperationCanceledException && !ct.IsCancellationRequested) { return false; }
    }

    /// <summary>The TVs next to this computer's addresses <paramref name="mine"/>.</summary>
    public static async Task<List<Tv>> FindAsync(IEnumerable<IPAddress> mine, HttpClient http, CancellationToken ct)
    {
        var own = mine.Where(a => a.AddressFamily == AddressFamily.InterNetwork).Select(a => a.ToString()).ToHashSet();
        var all = own.Select(a => a[..(a.LastIndexOf('.') + 1)]).Distinct().SelectMany(net => Enumerable.Range(1, 254).Select(i => net + i)).Except(own);
        using var few = new SemaphoreSlim(64);
        var found = await Task.WhenAll(all.Select(async ip =>
        {
            await few.WaitAsync(ct);
            try { return await LookAsync(ip, http, ct); }
            finally { few.Release(); }
        }));
        return found.OfType<Tv>().ToList();
    }

    /// <summary>Null: no Android TV at this address.</summary>
    public static async Task<Tv?> LookAsync(string ip, HttpClient http, CancellationToken ct)
    {
        var (remote, debug) = (IsOpenAsync(ip, Remote, ct), IsOpenAsync(ip, Adb.Port, ct));
        await Task.WhenAll(remote, debug);
        if (!remote.Result && !debug.Result) return null;
        return new Tv(ip, await NameAsync(ip, http, ct) ?? "Android TV", "Android TV", DevModeProblem.None, true, debug.Result);
    }

    /// <summary>The name its owner gave it, from its built-in Chromecast.</summary>
    private static async Task<string?> NameAsync(string ip, HttpClient http, CancellationToken ct)
    {
        try
        {
            using var stop = CancellationTokenSource.CreateLinkedTokenSource(ct);
            stop.CancelAfter(2000);
            using var json = JsonDocument.Parse(await http.GetStringAsync($"http://{ip}:8008/setup/eureka_info?params=name", stop.Token));
            return json.RootElement.GetProperty("name").GetString() is { Length: > 0 } n ? n : null;
        }
        catch (Exception) when (!ct.IsCancellationRequested) { return null; }
    }

    /// <summary>The version on the TV. The TV may first ask its owner about this computer, so it gets time.</summary>
    public static async Task<(bool Known, string? Version)> VersionAsync(Tv tv, CancellationToken ct)
    {
        using var stop = CancellationTokenSource.CreateLinkedTokenSource(ct);
        stop.CancelAfter(TimeSpan.FromSeconds(90));
        try
        {
            using var adb = await Adb.ConnectAsync(tv.Ip, Key, null, stop.Token);
            return (true, await adb.VersionAsync(AppId, stop.Token));
        }
        catch (Exception) when (!ct.IsCancellationRequested) { return (false, null); }
    }

    public static async Task InstallAsync(Tv tv, string apk, IAsk ask, CancellationToken ct)
    {
        ask.At(Step.Install, T("Соединяюсь с телевизором", "Connecting to the TV"), null);
        using var adb = await Adb.ConnectAsync(tv.Ip, Key, () => ask.At(Step.Install, Trust, null), ct);
        if (int.TryParse(await adb.ShellAsync("getprop ro.build.version.sdk", ct), out var api) && api < 24)
            throw new InvalidOperationException(T("На телевизоре слишком старый Android: нужен 7.0 или новее.", "This TV's Android is too old: it needs 7.0 or later."));
        async Task<string> Put()
        {
            var answer = await adb.InstallAsync(apk, part => ask.At(Step.Install, part < 1
                ? T("Передаю на телевизор", "Sending to the TV")
                : T("Телевизор устанавливает, это может занять пару минут", "The TV is installing, it can take a couple of minutes"), part < 1 ? part : null), ct);
            return answer;
        }
        var said = await Put();
        if (said.Contains("UPDATE_INCOMPATIBLE"))
        {
            if (!await ask.RemoveOldAsync()) throw new OperationCanceledException();
            await adb.ShellAsync($"pm uninstall {AppId}", ct);
            said = await Put();
        }
        if (!said.Contains("Success"))
            throw new InvalidOperationException(said.Contains("INSUFFICIENT_STORAGE")
                ? T("На телевизоре не хватает места. Удали ненужные приложения и попробуй ещё раз.", "The TV is out of space. Delete apps you don't need and try again.")
                : said);
        ask.At(Step.Install, T("Открываю на телевизоре", "Opening it on the TV"), 1);
        await adb.ShellAsync($"monkey -p {AppId} -c android.intent.category.LEANBACK_LAUNCHER 1", ct);
    }

    public static string Trust => T("На телевизоре появился вопрос про отладку. Поставь галочку «Всегда разрешать» и нажми ОК.",
        "The TV is asking about debugging. Tick “Always allow” and press OK.");
}
