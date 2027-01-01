using System.Globalization;

namespace KinoletInstaller;

/// <summary>Russian where the computer speaks it (or a language whose readers mostly do), English elsewhere.</summary>
public static class Text
{
    public static bool Russian = CultureInfo.CurrentUICulture.TwoLetterISOLanguageName is "ru" or "uk" or "be" or "kk" or "az" or "uz" or "ky" or "tg" or "hy";
    public static string T(string ru, string en) => Russian ? ru : en;
}
