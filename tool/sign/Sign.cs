using Apps2Samsung.Certificate;
using Apps2Samsung.Sdb;

// Sign <from.tpk> <to.tpk> <folder of the certificate, made there when there is none>
public static class Sign
{
    public static async Task<int> Main(string[] a)
    {
        var p = await TizenProfileStore.EnsureAsync(a[2], TizenDistributorLevel.Public, null);
        File.Copy(a[0], a[1], true);
        await using var sdb = new InProcessSdbEngine();
        var r = await sdb.ResignAsync(a[1], p.AuthorP12, p.DistributorP12, p.Password);
        Console.WriteLine($"{r.Error} {r.Output}".Trim());
        return r.ExitCode;
    }
}
