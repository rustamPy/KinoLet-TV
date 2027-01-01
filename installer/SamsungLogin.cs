using System.Diagnostics;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Text.Json;
using Apps2Samsung.Helpers.Core;
using Apps2Samsung.Interfaces;
using Apps2Samsung.Models;
using Apps2Samsung.Samsung;

namespace VzorInstaller;

/// <summary>
/// The Samsung sign-in: Samsung's own page opens in the user's browser, and only its answer comes
/// back here, to this computer's loopback address. The password is never seen by this app.
/// After BrowserSamsungLogin of Apps2Samsung's command line (GPL-3.0).
/// </summary>
public sealed class SamsungLogin : ISamsungLoginService
{
    public static readonly TimeSpan Wait = TimeSpan.FromMinutes(10);

    public async Task<SamsungAuth> LoginAsync(CancellationToken cancellationToken = default)
    {
        using var stop = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        stop.CancelAfter(Wait);
        // "localhost" is ::1 for some browsers and 127.0.0.1 for others. Not open to the network.
        var doors = new List<TcpListener>();
        foreach (var at in new[] { IPAddress.Loopback, IPAddress.IPv6Loopback })
        {
            var l = new TcpListener(at, SamsungOAuth.CallbackPort);
            try { l.Start(); doors.Add(l); }
            catch (SocketException) { }
        }
        if (doors.Count == 0)
            throw new InvalidOperationException(Text.T(
                "Вход занят другой программой. Закрой Apps2Samsung, если он открыт, и попробуй снова.",
                "Another program is using the sign-in. Close Apps2Samsung if it is open, then try again."));
        try
        {
            Open(SamsungOAuth.BuildAuthorizeUrl($"http://{Constants.Samsung.LoopbackHost}:{SamsungOAuth.CallbackPort}{SamsungOAuth.CallbackPath}"));
            var got = new TaskCompletionSource<SamsungAuth>(TaskCreationOptions.RunContinuationsAsynchronously);
            foreach (var l in doors) _ = ListenAsync(l, got, stop.Token);
            return await got.Task.WaitAsync(stop.Token);
        }
        catch (OperationCanceledException) when (!cancellationToken.IsCancellationRequested)
        {
            throw new TimeoutException(Text.T("Вход в Samsung не завершён за 10 минут.", "The Samsung sign-in was not finished within 10 minutes."));
        }
        finally
        {
            stop.Cancel();
            foreach (var l in doors) l.Stop();
        }
    }

    public static void Open(string url)
    {
        if (OperatingSystem.IsMacOS()) Process.Start("open", url);
        else if (OperatingSystem.IsWindows()) Process.Start(new ProcessStartInfo(url) { UseShellExecute = true });
        else Process.Start("xdg-open", url);
    }

    private static async Task ListenAsync(TcpListener door, TaskCompletionSource<SamsungAuth> got, CancellationToken ct)
    {
        while (!ct.IsCancellationRequested && !got.Task.IsCompleted)
        {
            try
            {
                using var client = await door.AcceptTcpClientAsync(ct);
                // A browser also opens spare connections and sends nothing: those must not hold the line.
                using var quick = CancellationTokenSource.CreateLinkedTokenSource(ct);
                quick.CancelAfter(TimeSpan.FromSeconds(5));
                using var stream = client.GetStream();
                if (await AnswerAsync(stream, quick.Token) is { } auth) got.TrySetResult(auth);
            }
            catch (Exception) when (!ct.IsCancellationRequested) { }
            catch { return; }
        }
    }

    private static async Task<SamsungAuth?> AnswerAsync(NetworkStream stream, CancellationToken ct)
    {
        var (method, path, body) = await ReadAsync(stream, ct);
        string? state = null, code = null;
        foreach (var part in body.Split('&', StringSplitOptions.RemoveEmptyEntries))
        {
            var kv = part.Split('=', 2);
            if (kv.Length != 2) continue;
            if (kv[0] == "state") state = WebUtility.UrlDecode(kv[1]);
            if (kv[0] == "code") code = Uri.UnescapeDataString(kv[1]);
        }
        var ours = method == "POST" && path.StartsWith(SamsungOAuth.CallbackPath, StringComparison.Ordinal)
            && SamsungOAuth.IsValidState(state) && !string.IsNullOrWhiteSpace(code);
        SamsungAuth? auth = null;
        if (ours)
        {
            auth = JsonSerializer.Deserialize<SamsungAuth>(code!, JsonSerializerOptionsProvider.Default);
            if (auth is not null) auth.state = state!;
        }
        var html = "<!doctype html><meta charset=utf-8><body style='background:#07080c;color:#f5efe4;font:22px sans-serif;text-align:center;padding-top:20vh'>"
            + (auth is not null ? Text.T("Готово. Вернись в Vzor Tizen Installer, эту страницу можно закрыть.", "Done. Go back to Vzor Tizen Installer, you can close this page.")
                : Text.T("Вход не удался. Вернись в Vzor Tizen Installer и попробуй снова.", "The sign-in failed. Go back to Vzor Tizen Installer and try again."));
        await stream.WriteAsync(Encoding.UTF8.GetBytes($"HTTP/1.1 {(auth is not null ? "200 OK" : "400 Bad Request")}\r\nContent-Type: text/html; charset=utf-8\r\n"
            + $"Content-Length: {Encoding.UTF8.GetByteCount(html)}\r\nConnection: close\r\n\r\n{html}"), ct);
        return auth;
    }

    private static async Task<(string Method, string Path, string Body)> ReadAsync(NetworkStream stream, CancellationToken ct)
    {
        var all = new MemoryStream();
        var buf = new byte[8192];
        int end = -1, length = 0;
        string[] head = [];
        while (all.Length < 1 << 20 && (end < 0 || all.Length < end + 4 + length))
        {
            var n = await stream.ReadAsync(buf, ct);
            if (n <= 0) break;
            all.Write(buf, 0, n);
            if (end >= 0) continue;
            end = all.GetBuffer().AsSpan(0, (int)all.Length).IndexOf("\r\n\r\n"u8);
            if (end < 0) continue;
            head = Encoding.ASCII.GetString(all.GetBuffer(), 0, end).Split("\r\n");
            foreach (var line in head)
                if (line.StartsWith("Content-Length:", StringComparison.OrdinalIgnoreCase)) int.TryParse(line[15..].Trim(), out length);
        }
        if (end < 0) return ("", "", "");
        var first = head[0].Split(' ');
        return (first[0], first.Length > 1 ? first[1] : "", Encoding.UTF8.GetString(all.GetBuffer(), end + 4, (int)all.Length - end - 4));
    }
}
