using System.Buffers.Binary;
using System.Net.Sockets;
using System.Numerics;
using System.Security.Cryptography;
using System.Text;

namespace KinoletInstaller;

/// <summary>An Android TV over the network, in its own debugging protocol ("adb"): enough to ask about an app and
/// to install one. Its own few lines, so that nobody has to download Google's tools.</summary>
public sealed class Adb : IDisposable
{
    public const int Port = 5555;
    private const uint Cnxn = 0x4e584e43, Auth = 0x48545541, Open = 0x4e45504f, Okay = 0x59414b4f, Wrte = 0x45545257, Clse = 0x45534c43, Stls = 0x534c5453;

    private readonly TcpClient _tcp = new() { NoDelay = true };
    private NetworkStream _net = null!;
    private int _max = 4096;
    private uint _id;

    /// <summary>What the TV says of itself: "device::ro.product.name=…;ro.product.model=…;".</summary>
    public string Banner { get; private set; } = "";

    private Adb() { }

    /// <param name="key">The file this computer's key is kept in. The TV asks once whether to trust it.</param>
    /// <param name="asking">The question is on the TV's screen now.</param>
    public static async Task<Adb> ConnectAsync(string ip, string key, Action? asking, CancellationToken ct, int port = Port)
    {
        var adb = new Adb();
        try
        {
            using (var soon = CancellationTokenSource.CreateLinkedTokenSource(ct))
            {
                soon.CancelAfter(TimeSpan.FromSeconds(6));
                await adb._tcp.ConnectAsync(ip, port, soon.Token);
            }
            adb._net = adb._tcp.GetStream();
            await adb.SendAsync(Cnxn, 0x01000000, 256 * 1024, "host::KinoletInstaller\0"u8.ToArray(), ct);
            RSA? rsa = null;
            try
            {
                for (var tries = 0; ;)
                {
                    var (cmd, a, b, data) = await adb.ReadAsync(ct);
                    if (cmd == Cnxn)
                    {
                        adb._max = (int)Math.Min(b, 256 * 1024);
                        adb.Banner = Encoding.UTF8.GetString(data).TrimEnd('\0');
                        return adb;
                    }
                    if (cmd == Stls) throw new NotSupportedException("The TV wants an encrypted connection (STLS)");
                    if (cmd != Auth || a != 1) continue;
                    rsa ??= Key(key);
                    if (tries++ == 0)
                        // The TV knows this key from before, or sends another token.
                        await adb.SendAsync(Auth, 2, 0, rsa.SignHash(data, HashAlgorithmName.SHA1, RSASignaturePadding.Pkcs1), ct);
                    else if (tries == 2)
                    {
                        asking?.Invoke();
                        await adb.SendAsync(Auth, 3, 0, Encoding.ASCII.GetBytes(PublicKey(rsa) + " Kinolet\0"), ct);
                    }
                    else throw new UnauthorizedAccessException("The TV did not accept this computer");
                }
            }
            finally { rsa?.Dispose(); }
        }
        catch { adb.Dispose(); throw; }
    }

    private static RSA Key(string file)
    {
        var rsa = RSA.Create(2048);
        if (File.Exists(file)) rsa.ImportFromPem(File.ReadAllText(file));
        else
        {
            File.WriteAllText(file, rsa.ExportPkcs8PrivateKeyPem());
            if (!OperatingSystem.IsWindows()) File.SetUnixFileMode(file, UnixFileMode.UserRead | UnixFileMode.UserWrite);
        }
        return rsa;
    }

    /// <summary>The public key as Android keeps it: the words' count, -1/n mod 2^32, n, 2^4096 mod n and the exponent.</summary>
    internal static string PublicKey(RSA rsa)
    {
        var p = rsa.ExportParameters(false);
        var n = new BigInteger(p.Modulus!, true, true);
        var word = BigInteger.One << 32;
        // n is odd, so its inverse is there; Newton's steps double the right bits.
        BigInteger low = n % word, inv = 1;
        for (var i = 0; i < 5; i++) inv = inv * (2 + word * word - low * inv % word) % word;
        var b = new byte[4 + 4 + 256 + 256 + 4];
        BinaryPrimitives.WriteUInt32LittleEndian(b, 64);
        BinaryPrimitives.WriteUInt32LittleEndian(b.AsSpan(4), (uint)(word - inv));
        n.ToByteArray(true).CopyTo(b, 8);
        BigInteger.ModPow(2, 4096, n).ToByteArray(true).CopyTo(b, 264);
        BinaryPrimitives.WriteUInt32LittleEndian(b.AsSpan(520), (uint)new BigInteger(p.Exponent!, true, true));
        return Convert.ToBase64String(b);
    }

    private async Task SendAsync(uint cmd, uint a, uint b, ReadOnlyMemory<byte> data, CancellationToken ct)
    {
        var m = new byte[24 + data.Length];
        uint sum = 0;
        foreach (var x in data.Span) sum += x;
        uint[] head = [cmd, a, b, (uint)data.Length, sum, cmd ^ 0xFFFFFFFF];
        for (var i = 0; i < 6; i++) BinaryPrimitives.WriteUInt32LittleEndian(m.AsSpan(i * 4), head[i]);
        data.CopyTo(m.AsMemory(24));
        await _net.WriteAsync(m, ct);
    }

    private async Task<(uint Cmd, uint A, uint B, byte[] Data)> ReadAsync(CancellationToken ct)
    {
        var h = new byte[24];
        await _net.ReadExactlyAsync(h, ct);
        uint At(int i) => BinaryPrimitives.ReadUInt32LittleEndian(h.AsSpan(i * 4));
        if (At(5) != (At(0) ^ 0xFFFFFFFF) || At(3) > 1 << 20) throw new IOException("That is not an Android TV");
        var data = new byte[At(3)];
        await _net.ReadExactlyAsync(data, ct);
        return (At(0), At(1), At(2), data);
    }

    /// <summary>Runs a service ("shell:…", "exec:…"), gives it [input] and returns what it said.</summary>
    private async Task<string> RunAsync(string service, Stream? input, Action<long>? sent, CancellationToken ct)
    {
        var mine = ++_id;
        uint theirs = 0;
        var said = new MemoryStream();
        var part = new byte[_max];
        long done = 0;
        await SendAsync(Open, mine, 0, Encoding.UTF8.GetBytes(service + "\0"), ct);
        while (true)
        {
            var (cmd, a, b, data) = await ReadAsync(ct);
            if (b != mine) continue; // the end of an earlier one
            if (cmd == Clse)
            {
                if (theirs == 0) throw new IOException("The TV refused: " + service.Split(' ')[0]);
                await SendAsync(Clse, mine, theirs, default, ct);
                return Encoding.UTF8.GetString(said.ToArray());
            }
            if (cmd == Wrte)
            {
                said.Write(data);
                await SendAsync(Okay, mine, a, default, ct);
            }
            if (cmd != Okay) continue;
            theirs = a;
            // One piece at a time: the next only after the TV took the last.
            if (input is null || await input.ReadAsync(part, ct) is not (> 0 and var n)) continue;
            await SendAsync(Wrte, mine, theirs, part.AsMemory(0, n), ct);
            sent?.Invoke(done += n);
        }
    }

    public async Task<string> ShellAsync(string command, CancellationToken ct) => (await RunAsync("shell:" + command, null, null, ct)).Trim();

    /// <summary>The installed version of an app, null when it is not there.</summary>
    public async Task<string?> VersionAsync(string app, CancellationToken ct)
    {
        var m = System.Text.RegularExpressions.Regex.Match(await ShellAsync($"dumpsys package {app}", ct), @"versionName=(\S+)");
        return m.Success ? m.Groups[1].Value : null;
    }

    /// <summary>Installs over the app that is there, keeping its data. Returns what the TV answered: "Success", or why not.</summary>
    public async Task<string> InstallAsync(string apk, Action<double>? part, CancellationToken ct)
    {
        await using var file = File.OpenRead(apk);
        var size = file.Length;
        return (await RunAsync($"exec:cmd package install -r -S {size}", file, n => part?.Invoke((double)n / size), ct)).Trim();
    }

    public void Dispose() => _tcp.Dispose();
}
