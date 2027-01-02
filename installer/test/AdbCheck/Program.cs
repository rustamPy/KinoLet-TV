using System.Security.Cryptography;
using KinoletInstaller;

// AdbCheck key PRIVATE.pem PUBLIC.txt   the key as Google's own "adb pubkey" writes it
// AdbCheck install APP.apk              twice over, as a new app and as an update
const string app = "com.rustampy.kinolet.tv";
using var stop = new CancellationTokenSource(TimeSpan.FromMinutes(4));
if (args[0] == "key")
{
    using var rsa = RSA.Create();
    rsa.ImportFromPem(File.ReadAllText(args[1]));
    var theirs = File.ReadAllText(args[2]).Split(' ')[0].Trim();
    Console.WriteLine(Adb.PublicKey(rsa) == theirs ? "KEY: same as adb's" : "KEY: DIFFERENT");
    return Adb.PublicKey(rsa) == theirs ? 0 : 1;
}
using var adb = await Adb.ConnectAsync("127.0.0.1", "android.key", () => Console.WriteLine("asking on the screen"), stop.Token);
Console.WriteLine($"CONNECTED: {adb.Banner}");
Console.WriteLine($"sdk {await adb.ShellAsync("getprop ro.build.version.sdk", stop.Token)}, before: {await adb.VersionAsync(app, stop.Token) ?? "none"}");
for (var i = 0; i < 2; i++)
{
    var last = 0.0;
    var said = await adb.InstallAsync(args[1], p => last = p, stop.Token);
    Console.WriteLine($"INSTALL {i + 1}: {said}, sent {last:P0}, version {await adb.VersionAsync(app, stop.Token)}");
    if (!said.Contains("Success")) return 1;
}
return 0;
