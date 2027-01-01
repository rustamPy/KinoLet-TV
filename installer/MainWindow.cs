using Apps2Samsung.Certificate;
using Apps2Samsung.Design;
using Apps2Samsung.Install;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.Primitives;
using Avalonia.Input.Platform;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Avalonia.Platform;
using Avalonia.Platform.Storage;
using Avalonia.Threading;
using static VzorInstaller.Text;

namespace VzorInstaller;

public enum Page { Searching, Tvs, Guide, Working, SignIn, RemoveOld, Done, Failed }

/// <summary>The only window: one page at a time, each with one main button.</summary>
public sealed class MainWindow : Window, IAsk
{
    private static readonly IBrush Back = Brush.Parse("#07080C"), Card = Brush.Parse("#141722"), Ink = Brush.Parse("#F5EFE4"),
        Dim = Brush.Parse("#A7ABB8"), Accent = Brush.Parse("#F5B342"), OnAccent = Brush.Parse("#15100A"), Good = Brush.Parse("#4CC38A");
    private static readonly FontFamily Sans = new("avares://VzorInstaller/fonts#Sofia Sans"), Heading = new("avares://VzorInstaller/fonts#Sofia Sans Condensed");

    private readonly Engine? _engine;
    private readonly StackPanel _body = new() { Spacing = 16 };
    private readonly TextBlock _note = new() { Foreground = Dim, FontSize = 15, TextWrapping = TextWrapping.Wrap };
    private readonly ProgressBar _bar = new() { Minimum = 0, Maximum = 1, Height = 6, MinWidth = 0, Foreground = Accent, Background = Card };
    private CancellationTokenSource? _work;
    private TaskCompletionSource? _signIn;
    private TaskCompletionSource<bool>? _remove;
    private Step _step;

    public List<Tv> Tvs = [];
    public Tv? Chosen;
    public string? File, Problem, Details;
    public string Address = "";
    public Page Page { get; private set; }

    /// <param name="live">False for tests: no network, pages are shown by hand.</param>
    public MainWindow(bool live = true)
    {
        Title = "Vzor Tizen Installer";
        Width = 560; Height = 700; MinWidth = 460; MinHeight = 560;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        Background = Back; Foreground = Ink; FontFamily = Sans; FontSize = 17;
        using (var png = AssetLoader.Open(new Uri("avares://VzorInstaller/vzor-icon.png"))) Icon = new WindowIcon(png);
        using var logo = AssetLoader.Open(new Uri("avares://VzorInstaller/vzor-icon.png"));
        var head = new StackPanel
        {
            Orientation = Orientation.Horizontal, Spacing = 14, Margin = new Thickness(0, 0, 0, 26),
            Children =
            {
                new Image { Source = new Bitmap(logo), Width = 52, Height = 52 },
                new StackPanel
                {
                    VerticalAlignment = VerticalAlignment.Center,
                    Children = { Words("Vzor Tizen", 28, Ink, Heading, FontWeight.Black), Words(T("Установка на Samsung TV", "Install on a Samsung TV"), 14, Dim) },
                },
            },
        };
        Content = new ScrollViewer
        {
            HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled,
            Content = new StackPanel { Margin = new Thickness(32, 30, 32, 28), Children = { head, _body } },
        };
        if (!live) return;
        _engine = new Engine();
        Opened += (_, _) => Search();
        Closing += (_, e) =>
        {
            if (_work is not null && _step == Step.Install && Page == Page.Working) e.Cancel = true; // the TV is being written to
            else _work?.Cancel();
        };
    }

    // ---- pages ----

    public void Show(Page page)
    {
        Page = page;
        _body.Children.Clear();
        switch (page)
        {
            case Page.Searching:
                Add(Head(T("Ищу телевизор", "Looking for your TV")), Say(T("Телевизор должен быть включён и в той же сети, что и компьютер.",
                    "The TV must be on and in the same network as this computer.")), Busy());
                break;
            case Page.Tvs:
                Add(Head(Tvs.Count == 0 ? T("Телевизор не найден", "No TV found") : T("Выбери телевизор", "Choose your TV")));
                if (Tvs.Count == 0)
                    Add(Say(_engine?.Blocked == true
                        ? T("macOS не пускает программу в домашнюю сеть. Открой Системные настройки → Конфиденциальность и безопасность → Локальная сеть, включи Vzor Tizen Installer и поищи ещё раз.",
                            "macOS keeps this app out of your network. Open System Settings → Privacy & Security → Local Network, turn on Vzor Tizen Installer and search again.")
                        : T("Включи телевизор и проверь, что он в той же сети Wi-Fi. Нужен Samsung 2021 года или новее.",
                            "Turn the TV on and check that it uses the same Wi-Fi. It must be a Samsung from 2021 or later.")));
                foreach (var tv in Tvs) Add(TvCard(tv));
                Add(Primary(T("Искать ещё раз", "Search again"), Search, Tvs.Count == 0), ByHand());
                break;
            case Page.Guide: Guide(); break;
            case Page.Working: Working(); break;
            case Page.SignIn:
                Add(Head(T("Войди в Samsung", "Sign in to Samsung")),
                    Say(T("Телевизор Samsung принимает только приложения с сертификатом, который сделан для него. Сертификат бесплатный и делается через твою учётную запись Samsung.",
                        "A Samsung TV only takes apps with a certificate made for it. The certificate is free and is made through your Samsung account.")),
                    Say(T("Сейчас в браузере откроется страница Samsung. Войди там и вернись сюда. Vzor Tizen не видит твой пароль. Это нужно один раз, пока сертификат не закончится.",
                        "Samsung's page will open in your browser. Sign in there and come back. Vzor Tizen never sees your password. You do this once, until the certificate expires.")),
                    Primary(T("Открыть страницу Samsung", "Open Samsung's page"), () => { Show(Page.Working); _signIn?.TrySetResult(); }),
                    Quiet(T("Отмена", "Cancel"), Cancel));
                break;
            case Page.RemoveOld:
                Add(Head(T("На телевизоре уже есть старый Vzor", "An older Vzor is already on this TV")),
                    Say(T("Он подписан другим сертификатом, поэтому обновить его нельзя: сначала его нужно удалить.",
                        "It is signed with another certificate, so it can't be updated: it has to be removed first.")),
                    Say(T("Вместе с ним сотрутся история и списки на телевизоре. Если ты вошёл в него по почте, они вернутся после входа. Если нет, сначала войди в старом Vzor.",
                        "Its history and lists on the TV go with it. If you signed in to it by email, they come back after you sign in. If not, sign in on the old Vzor first."), Ink),
                    Primary(T("Не удалять", "Keep it"), () => _remove?.TrySetResult(false)),
                    Quiet(T("Удалить старый и поставить новый", "Remove the old one and install"), () => { Show(Page.Working); _remove?.TrySetResult(true); }));
                break;
            case Page.Done:
                Add(Head(T("Vzor Tizen установлен", "Vzor Tizen is installed")),
                    Say(T($"Он открывается на телевизоре «{Chosen?.Name}». Потом ищи его в Apps.", $"It is opening on “{Chosen?.Name}”. Later, find it in Apps.")),
                    Say(T("Когда выйдет новая версия, открой эту программу и нажми «Установить» ещё раз. Списки и история останутся.",
                        "When a new version comes out, open this app and press Install again. Your lists and history stay.")),
                    Primary(T("Закрыть", "Close"), Close));
                break;
            case Page.Failed:
                Add(Head(T("Не получилось", "That didn't work")), Say(Problem ?? "", Ink));
                if (!string.IsNullOrEmpty(Details)) Add(new Border { Background = Card, CornerRadius = new CornerRadius(10), Padding = new Thickness(14, 10), Child = Small(Details) });
                Add(Primary(T("Попробовать ещё раз", "Try again"), () => { if (Chosen is null) Search(); else Choose(Chosen); }));
                if (!string.IsNullOrEmpty(Details)) Add(Quiet(T("Скопировать текст ошибки", "Copy the error text"), () => _ = Clipboard?.SetTextAsync(Problem + "\n" + Details)));
                break;
        }
    }

    private void Guide()
    {
        var tv = Chosen!;
        if (tv.Problem == DevModeProblem.None)
        {
            Add(Head(T("Телевизор готов", "The TV is ready")), TvCard(tv),
                Say(T("Программа скачает Vzor Tizen, сделает сертификат и поставит приложение. Не выключай телевизор.",
                    "The app will download Vzor Tizen, make the certificate and install it. Keep the TV on.")),
                Primary(T("Установить Vzor Tizen", "Install Vzor Tizen"), Install));
            Add(File is null
                ? Quiet(T("Установить из файла .tpk", "Install from a .tpk file"), PickFile)
                : Small(T("Из файла: ", "From the file: ") + Path.GetFileName(File)), Quiet(T("Другой телевизор", "Another TV"), () => Show(Page.Tvs)));
            return;
        }
        if (tv.Problem == DevModeProblem.RestartRequired)
            Add(Head(T("Перезапусти телевизор", "Restart the TV")),
                Say(T("Режим разработчика включён правильно. Держи кнопку питания на пульте, пока телевизор не выключится и не включится снова.",
                    "Developer mode is set correctly. Hold the power button on the remote until the TV turns off and on again.")));
        else
        {
            Add(Head(T("Включи режим разработчика", "Turn on Developer mode")),
                StepLine(1, T("На телевизоре открой Apps.", "On the TV, open Apps.")),
                StepLine(2, T("Набери на пульте 1 2 3 4 5. Если на пульте нет цифр, нажми кнопку 123.", "Type 1 2 3 4 5 on the remote. If it has no digits, press the 123 button.")),
                StepLine(3, T("Включи Developer mode и впиши адрес этого компьютера:", "Turn Developer mode on and enter this computer's address:")),
                new Border
                {
                    Background = Card, CornerRadius = new CornerRadius(12), Padding = new Thickness(0, 14),
                    Child = new SelectableTextBlock { Text = Address, FontSize = 34, FontWeight = FontWeight.ExtraBold, Foreground = Accent, HorizontalAlignment = HorizontalAlignment.Center },
                },
                StepLine(4, T("Держи кнопку питания, пока телевизор не выключится и не включится снова.", "Hold the power button until the TV turns off and on again.")));
            if (tv.Problem is DevModeProblem.IpMismatch or DevModeProblem.IpReversed)
                Add(Say(T("Сейчас на телевизоре вписан другой адрес.", "The TV has a different address right now."), Accent));
        }
        Add(Busy(), Small(T("Жду телевизор. Дальше программа перейдёт сама.", "Waiting for the TV. The app will go on by itself.")), Quiet(T("Назад", "Back"), () => Show(Page.Tvs)));
    }

    private void Working()
    {
        Add(Head(T("Ставлю Vzor Tizen", "Installing Vzor Tizen")));
        foreach (var (step, name) in new[] { (Step.Download, T("Скачать Vzor Tizen", "Download Vzor Tizen")), (Step.Certificate, T("Сделать сертификат", "Make the certificate")), (Step.Install, T("Поставить на телевизор", "Install on the TV")) })
        {
            var (mark, color) = step < _step ? ("✓", Good) : step == _step ? ("●", Accent) : ("○", Dim);
            Add(new StackPanel { Orientation = Orientation.Horizontal, Spacing = 12, Children = { new TextBlock { Text = mark, Foreground = color, Width = 20, FontSize = 18 }, Words(name, 18, step <= _step ? Ink : Dim, weight: step == _step ? FontWeight.SemiBold : FontWeight.Normal) } });
        }
        Add(_bar, _note);
        if (_step != Step.Install) Add(Quiet(T("Отмена", "Cancel"), Cancel));
    }

    // ---- what happens ----

    private async void Search()
    {
        Chosen = null;
        Show(Page.Searching);
        try { Tvs = await _engine!.FindAsync(CancellationToken.None); }
        catch (Exception e) { Fail(T("Не удалось осмотреть сеть.", "Could not search the network."), e.Message); return; }
        Show(Page.Tvs);
        if (Tvs.Count == 1) Choose(Tvs[0]);
    }

    private async void Choose(Tv tv)
    {
        Chosen = tv;
        Address = _engine?.AddressFor(tv.Ip) ?? "";
        Show(Page.Guide);
        // The TV goes away for its restart and comes back with its mode changed: keep asking.
        while (Page == Page.Guide && Chosen?.Ip == tv.Ip && Chosen.Problem != DevModeProblem.None)
        {
            await Task.Delay(4000);
            Tv? now = null;
            try { now = await _engine!.LookAsync(tv.Ip, CancellationToken.None); } catch (Exception) { }
            if (now is null || Page != Page.Guide || Chosen?.Ip != tv.Ip || now.Problem == Chosen.Problem) continue;
            Chosen = now;
            Show(Page.Guide);
        }
    }

    private async void Install()
    {
        var tv = Chosen!;
        _work = new CancellationTokenSource();
        _step = Step.Download;
        _note.Text = "";
        Show(Page.Working);
        try
        {
            // Off the window's thread: signing 12 MB would freeze it.
            await Task.Run(() => _engine!.InstallAsync(tv, File, this, _work.Token));
            Show(Page.Done);
        }
        catch (OperationCanceledException) { Choose(tv); }
        catch (RemovalDeclinedException) { Choose(tv); }
        catch (SamsungAccountEmailMissingException)
        {
            Fail(T("У учётной записи Samsung нет почты. Добавь и подтверди её на account.samsung.com, затем попробуй снова.",
                "Your Samsung account has no email address. Add and confirm one at account.samsung.com, then try again."), null);
        }
        catch (HttpRequestException e) { Fail(T("Нет связи с интернетом или сайт не отвечает.", "No internet connection, or the site does not answer."), e.Message); }
        catch (Exception e)
        {
            Fail(_step == Step.Download ? e.Message : T("Проверь, что телевизор включён, в той же сети и с правильной датой, и попробуй снова.",
                "Check that the TV is on, in the same network and has the right date, then try again."), _step == Step.Download ? null : e.Message);
        }
        finally { _work = null; }
    }

    private void Cancel()
    {
        _work?.Cancel();
        _signIn?.TrySetCanceled();
    }

    public void Fail(string problem, string? details)
    {
        (Problem, Details) = (problem, details);
        Show(Page.Failed);
    }

    private async void PickFile()
    {
        var files = await StorageProvider.OpenFilePickerAsync(new FilePickerOpenOptions { FileTypeFilter = [new FilePickerFileType("Tizen") { Patterns = ["*.tpk"] }] });
        if (files.Count == 0 || files[0].TryGetLocalPath() is not { } path) return;
        File = path;
        Show(Page.Guide);
    }

    public void At(Step step, string note, double? part) => Dispatcher.UIThread.Post(() =>
    {
        var moved = step != _step;
        _step = step;
        _note.Text = note;
        _bar.IsIndeterminate = part is null;
        _bar.Value = part ?? 0;
        if (moved && Page == Page.Working) Show(Page.Working);
    });

    public async Task SignInAsync(CancellationToken ct)
    {
        _signIn = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        Dispatcher.UIThread.Post(() => Show(Page.SignIn));
        await _signIn.Task.WaitAsync(ct);
        At(Step.Certificate, T("Жду вход на странице Samsung в браузере", "Waiting for the sign-in on Samsung's page in your browser"), null);
    }

    public async Task<bool> RemoveOldAsync()
    {
        _remove = new TaskCompletionSource<bool>(TaskCreationOptions.RunContinuationsAsynchronously);
        Dispatcher.UIThread.Post(() => Show(Page.RemoveOld));
        return await _remove.Task;
    }

    // ---- pieces ----

    private void Add(params Control[] all)
    {
        foreach (var c in all)
        {
            (c.Parent as Panel)?.Children.Remove(c);
            _body.Children.Add(c);
        }
    }

    private static TextBlock Words(string s, double size, IBrush color, FontFamily? font = null, FontWeight weight = FontWeight.Normal)
    {
        var t = new TextBlock { Text = s, FontSize = size, Foreground = color, FontWeight = weight, TextWrapping = TextWrapping.Wrap };
        if (font is not null) t.FontFamily = font;
        return t;
    }

    private static TextBlock Head(string s) => Words(s, 32, Ink, Heading, FontWeight.Black);
    private static TextBlock Say(string s, IBrush? color = null) => Words(s, 17, color ?? Dim);
    private static TextBlock Small(string s) => Words(s, 14, Dim);
    private static ProgressBar Busy() => new() { IsIndeterminate = true, Height = 6, MinWidth = 0, Foreground = Accent, Background = Card };

    private static Control StepLine(int n, string s)
    {
        var number = new Border
        {
            Width = 28, Height = 28, CornerRadius = new CornerRadius(14), Background = Card, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 0, 12, 0),
            Child = new TextBlock { Text = $"{n}", Foreground = Accent, FontWeight = FontWeight.ExtraBold, FontSize = 15, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center },
        };
        DockPanel.SetDock(number, Dock.Left);
        var text = Words(s, 17, Ink);
        text.VerticalAlignment = VerticalAlignment.Center;
        return new DockPanel { Children = { number, text } };
    }

    private static Button Primary(string s, Action go, bool strong = true)
    {
        var b = new Button
        {
            Content = s, HorizontalAlignment = HorizontalAlignment.Stretch, HorizontalContentAlignment = HorizontalAlignment.Center,
            Padding = new Thickness(0, 14), CornerRadius = new CornerRadius(12), FontSize = 18, FontWeight = FontWeight.SemiBold,
            Background = strong ? Accent : Card, Foreground = strong ? OnAccent : Ink, Margin = new Thickness(0, 6, 0, 0),
        };
        // The theme repaints a pressed or hovered button in its own greys: keep ours.
        foreach (var state in new[] { "PointerOver", "Pressed" })
        {
            b.Resources["ButtonBackground" + state] = strong ? Brush.Parse("#FFC862") : Brush.Parse("#1E2230");
            b.Resources["ButtonForeground" + state] = b.Foreground;
        }
        b.Click += (_, _) => go();
        return b;
    }

    private static Button Quiet(string s, Action go)
    {
        var b = Primary(s, go, false);
        b.Background = Brushes.Transparent;
        b.Foreground = Dim;
        b.FontSize = 16;
        b.FontWeight = FontWeight.Normal;
        b.Padding = new Thickness(0, 8);
        b.Margin = default;
        return b;
    }

    private Control TvCard(Tv tv)
    {
        var ready = tv.Problem == DevModeProblem.None;
        var b = Primary("", () => Choose(tv), false);
        b.HorizontalContentAlignment = HorizontalAlignment.Left;
        b.Padding = new Thickness(18, 14);
        b.Content = new StackPanel
        {
            Spacing = 3,
            Children =
            {
                Words(tv.Name, 19, Ink, weight: FontWeight.SemiBold), Words(string.Join("  ·  ", new[] { tv.Model, tv.Ip }.Where(x => x != "")), 14, Dim),
                Words(ready ? T("Готов к установке", "Ready to install") : T("Нужно включить режим разработчика", "Developer mode has to be turned on"), 14, ready ? Good : Accent),
            },
        };
        return b;
    }

    private Control ByHand()
    {
        var box = new TextBox { Watermark = T("Адрес телевизора, например 192.168.0.10", "The TV's address, e.g. 192.168.0.10"), CornerRadius = new CornerRadius(10), Padding = new Thickness(14, 11), FontSize = 15 };
        var go = Quiet(T("Подключиться по адресу", "Connect by address"), async () =>
        {
            if (!System.Net.IPAddress.TryParse(box.Text?.Trim(), out var ip)) { box.Focus(); return; }
            Show(Page.Searching);
            Tv? tv = null;
            try { tv = await _engine!.LookAsync(ip.ToString(), CancellationToken.None); } catch (Exception) { }
            if (tv is null) { Chosen = null; Fail(T($"По адресу {ip} телевизор не отвечает.", $"No TV answers at {ip}."), null); return; }
            if (Tvs.All(t => t.Ip != tv.Ip)) Tvs.Add(tv);
            Choose(tv);
        });
        return new StackPanel { Spacing = 6, Margin = new Thickness(0, 8, 0, 0), Children = { box, go } };
    }
}
