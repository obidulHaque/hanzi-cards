using System;
using System.Globalization;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Automation;
using System.Windows.Interop;
using System.Windows.Input;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Shell;
using Microsoft.Win32;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.Wpf;
using Screen = System.Windows.Forms.Screen;
using Rectangle = System.Drawing.Rectangle;

[assembly: AssemblyTitle("Hanzi Cards")]
[assembly: AssemblyProduct("Hanzi Cards")]
[assembly: AssemblyDescription("Chinese flashcards with pinyin and Bengali examples")]
[assembly: AssemblyVersion("1.4.0.0")]
[assembly: AssemblyFileVersion("1.4.0.0")]

internal sealed class HanziCards
{
    private const string SettingsKey = @"Software\HanziCards\Bangla";
    private const string AppHost = "hanzi-cards.example";
    private const string AppUrl = "https://" + AppHost + "/index.html";
    private readonly Window window;
    private readonly WebView2 webView;
    private bool fullScreen;
    private NativeRect normalFrame;

    [StructLayout(LayoutKind.Sequential)]
    private struct NativeRect { public int Left, Top, Right, Bottom; }

    [DllImport("user32.dll")]
    private static extern bool GetWindowRect(IntPtr hwnd, out NativeRect rect);
    [DllImport("user32.dll")]
    private static extern bool SetWindowPos(IntPtr hwnd, IntPtr insertAfter, int x, int y, int width, int height, uint flags);

    [STAThread]
    private static void Main()
    {
        var application = new Application { ShutdownMode = ShutdownMode.OnMainWindowClose };
        using (var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("Window.xaml"))
        {
            var shell = new HanziCards((Window)XamlReader.Load(stream));
            application.Run(shell.window);
        }
    }

    private HanziCards(Window window)
    {
        this.window = window;
        webView = new WebView2 { DefaultBackgroundColor = System.Drawing.Color.FromArgb(251, 250, 247) };
        ((Grid)window.FindName("CardArea")).Children.Add(webView);
        ((Button)window.FindName("Minimize")).Click += (sender, e) => window.WindowState = WindowState.Minimized;
        ((Button)window.FindName("CloseCard")).Click += (sender, e) => window.Close();
        ((Button)window.FindName("FullScreen")).Click += (sender, e) => ToggleFullScreen();
        window.PreviewKeyDown += HandleCaptionKey;
        window.SourceInitialized += (sender, e) => {
            RestoreWindow();
            var source = (HwndSource)PresentationSource.FromVisual(window);
            source.AddHook((IntPtr handle, int msg, IntPtr wp, IntPtr lp, ref bool handled) => {
                if (msg == 0x0232) StoreNormalFrame();
                return IntPtr.Zero;
            });
        };
        window.Loaded += LoadDeck;
        window.Closing += (sender, e) => StoreNormalFrame();
        window.Closed += (sender, e) => webView.Dispose();
    }

    private static string ReadSetting(string name)
    {
        try
        {
            using (var key = Registry.CurrentUser.OpenSubKey(SettingsKey))
                return key == null ? null : key.GetValue(name) as string;
        }
        catch (SecurityException) { return null; }
        catch (UnauthorizedAccessException) { return null; }
        catch (IOException) { return null; }
    }

    private static void WriteSetting(string name, string value)
    {
        try
        {
            using (var key = Registry.CurrentUser.CreateSubKey(SettingsKey))
                if (key != null) key.SetValue(name, value, RegistryValueKind.String);
        }
        catch (SecurityException) { }
        catch (UnauthorizedAccessException) { }
        catch (IOException) { }
    }

    private void RestoreWindow()
    {
        IntPtr handle = new WindowInteropHelper(window).Handle;
        var transform = PresentationSource.FromVisual(window).CompositionTarget.TransformToDevice;
        var work = Screen.PrimaryScreen.WorkingArea;
        int width = (int)Math.Round(window.Width * transform.M11);
        int height = (int)Math.Round(window.Height * transform.M22);
        int inset = (int)Math.Round(16 * transform.M11);
        int x = work.Right - width - inset, y = work.Top + inset;
        string stored = ReadSetting("Bounds");
        if (stored != null)
        {
            var parts = stored.Split(',');
            int sx, sy, sw, sh;
            if (parts.Length == 4 && Int32.TryParse(parts[0], out sx) && Int32.TryParse(parts[1], out sy) &&
                Int32.TryParse(parts[2], out sw) && Int32.TryParse(parts[3], out sh) &&
                Math.Abs((long)sx) < 200000 && Math.Abs((long)sy) < 200000 && sw > 0 && sw < 32768 && sh > 0 && sh < 32768)
            {
                var frame = new Rectangle(sx, sy, sw, sh);
                var area = Screen.FromRectangle(frame).WorkingArea;
                if (area.IntersectsWith(frame)) { work = area; x = sx; y = sy; width = sw; height = sh; }
            }
        }
        width = Math.Min(work.Width, Math.Max((int)Math.Round(window.MinWidth * transform.M11), width));
        height = Math.Min(work.Height, Math.Max((int)Math.Round(window.MinHeight * transform.M22), height));
        x = Math.Max(work.Left, Math.Min(work.Right - width, x));
        y = Math.Max(work.Top, Math.Min(work.Bottom - height, y));
        const uint keepZOrderAndFocus = 0x0004 | 0x0010;
        SetWindowPos(handle, IntPtr.Zero, x, y, width, height, keepZOrderAndFocus);
    }

    private void StoreNormalFrame()
    {
        if (fullScreen || window.WindowState != WindowState.Normal) return;
        NativeRect frame;
        if (GetWindowRect(new WindowInteropHelper(window).Handle, out frame))
            WriteSetting("Bounds", String.Join(",", frame.Left, frame.Top, frame.Right - frame.Left, frame.Bottom - frame.Top));
    }

    private void ToggleFullScreen()
    {
        var handle = new WindowInteropHelper(window).Handle;
        if (!fullScreen && window.WindowState != WindowState.Normal) window.WindowState = WindowState.Normal;
        if (!fullScreen)
        {
            StoreNormalFrame();
            if (!GetWindowRect(handle, out normalFrame)) return;
        }
        fullScreen = !fullScreen;
        var chrome = (WindowChrome)WindowChrome.GetWindowChrome(window).Clone();
        chrome.CaptionHeight = fullScreen ? 0 : 38;
        chrome.ResizeBorderThickness = new Thickness(fullScreen ? 0 : 4);
        WindowChrome.SetWindowChrome(window, chrome);
        window.ResizeMode = fullScreen ? ResizeMode.CanMinimize : ResizeMode.CanResize;
        var bounds = fullScreen ? Screen.FromHandle(handle).Bounds
            : Rectangle.FromLTRB(normalFrame.Left, normalFrame.Top, normalFrame.Right, normalFrame.Bottom);
        SetWindowPos(handle, IntPtr.Zero, bounds.Left, bounds.Top, bounds.Width, bounds.Height, 0x0004 | 0x0010);
        var button = (Button)window.FindName("FullScreen");
        string name = fullScreen ? "আগের আকারে ফিরুন" : "পূর্ণ পর্দা";
        button.ToolTip = name;
        AutomationProperties.SetName(button, name);
        ((System.Windows.Shapes.Path)window.FindName("ScreenMark")).Data = Geometry.Parse(fullScreen
            ? "M1,4 L4,4 4,1 M7,4 L4,4 4,7" : "M1,4 L1,1 4,1 M7,4 L7,7 4,7");
        if (webView.CoreWebView2 != null)
        {
            webView.CoreWebView2.PostWebMessageAsString(fullScreen ? "fullscreen:on" : "fullscreen:off");
            webView.Focus();
        }
    }

    private async void HandleCaptionKey(object sender, KeyEventArgs key)
    {
        if (!(Keyboard.FocusedElement is Button)) return;
        var core = webView.CoreWebView2;
        if (key.Key == Key.K && Keyboard.Modifiers == ModifierKeys.Control && core != null)
        {
            key.Handled = true;
            webView.Focus();
            await core.ExecuteScriptAsync("window.focusCardSearch?.()");
            return;
        }
        if (key.Key != Key.Escape) return;
        key.Handled = true;
        if (core != null)
        {
            string handled = await core.ExecuteScriptAsync(@"(() => {
                const drawer = document.getElementById('card-sidebar');
                if (!drawer || drawer.hidden) return false;
                document.getElementById('close-sidebar').click();
                return true;
            })()");
            if (handled == "true" || !window.IsLoaded) return;
        }
        if (fullScreen) ToggleFullScreen();
        else window.Close();
    }

    private async void LoadDeck(object sender, RoutedEventArgs e)
    {
        string appFolder = AppDomain.CurrentDomain.BaseDirectory;
        try
        {
            string webFolder = Path.Combine(appFolder, "web");
            if (!File.Exists(Path.Combine(webFolder, "index.html")))
                throw new FileNotFoundException("Extract the entire Hanzi Cards ZIP to a folder, then open Hanzi Cards.exe.");
            string dataFolder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Hanzi Cards", "WebView2");
            var environment = await CoreWebView2Environment.CreateAsync(null, dataFolder);
            if (!window.IsLoaded) return;
            await webView.EnsureCoreWebView2Async(environment);
            if (!window.IsLoaded) return;
            var core = webView.CoreWebView2;
            core.SetVirtualHostNameToFolderMapping(AppHost, webFolder, CoreWebView2HostResourceAccessKind.Deny);
            core.Settings.AreDefaultContextMenusEnabled = false;
            core.Settings.IsStatusBarEnabled = false;
            core.Settings.AreDevToolsEnabled = false;
            core.Settings.IsZoomControlEnabled = false;
            core.NavigationStarting += (s, nav) => nav.Cancel = !String.Equals(nav.Uri, AppUrl, StringComparison.OrdinalIgnoreCase);
            core.NewWindowRequested += (s, nav) => nav.Handled = true;
            core.WebMessageReceived += OnWebMessage;
            core.DOMContentLoaded += (s, nav) => core.PostWebMessageAsString(fullScreen ? "fullscreen:on" : "fullscreen:off");
            int lastCard;
            if (!Int32.TryParse(ReadSetting("LastCard"), out lastCard) || lastCard < 0 || lastCard > 999) lastCard = 0;
            string bridge = @"(() => {
                const key = 'hanzi-cards.bangla.position';
                let savedIndex = " + lastCard.ToString(CultureInfo.InvariantCulture) + @";
                try {
                    const value = window.localStorage.getItem(key);
                    if (value !== null && /^\d{1,3}$/.test(value)) savedIndex = Number(value);
                } catch (_) {}
                let fullscreen = " + (fullScreen ? "true" : "false") + @";
                window.chrome.webview.addEventListener('message', e => {
                    if (e.data === 'fullscreen:on') fullscreen = true;
                    if (e.data === 'fullscreen:off') fullscreen = false;
                });
                document.addEventListener('keydown', e => {
                    const drawer = document.getElementById('card-sidebar');
                    if (e.key === 'Escape' && fullscreen && (!drawer || drawer.hidden)) {
                        e.preventDefault();
                        e.stopImmediatePropagation();
                        window.chrome.webview.postMessage('exit-fullscreen');
                    }
                }, true);
                Object.defineProperty(window, 'flashcardHost', { value: Object.freeze({
                    initialIndex: savedIndex,
                    saveIndex(n) {
                        if (!Number.isInteger(n) || n < 0 || n > 999) return;
                        try { window.localStorage.setItem(key, String(n)); } catch (_) {}
                        window.chrome.webview.postMessage('card:' + n);
                    },
                    close() { window.chrome.webview.postMessage('close'); },
                    minimize() { window.chrome.webview.postMessage('minimize'); }
                }) });
            })();";
            await core.AddScriptToExecuteOnDocumentCreatedAsync(bridge);
            if (window.IsLoaded) core.Navigate(AppUrl);
        }
        catch (WebView2RuntimeNotFoundException)
        {
            if (!window.IsLoaded) return;
            MessageBox.Show(window, "Install Microsoft Edge WebView2 Runtime (Evergreen), then open Hanzi Cards again. The download link is in Read Me.txt.", "Hanzi Cards", MessageBoxButton.OK, MessageBoxImage.Information);
            window.Close();
        }
        catch (Exception error)
        {
            if (!window.IsLoaded) return;
            MessageBox.Show(window, error.Message, "Hanzi Cards", MessageBoxButton.OK, MessageBoxImage.Error);
            window.Close();
        }
    }

    private void OnWebMessage(object sender, CoreWebView2WebMessageReceivedEventArgs e)
    {
        if (!String.Equals(e.Source, AppUrl, StringComparison.OrdinalIgnoreCase)) return;
        string message = e.TryGetWebMessageAsString();
        if (message == "close") { window.Dispatcher.BeginInvoke(new Action(window.Close)); return; }
        if (message == "minimize") { window.WindowState = WindowState.Minimized; return; }
        if (message == "exit-fullscreen") { if (fullScreen) ToggleFullScreen(); return; }
        int selected;
        if (message.StartsWith("card:", StringComparison.Ordinal) && Int32.TryParse(message.Substring(5), out selected) && selected >= 0 && selected <= 999)
            WriteSetting("LastCard", selected.ToString(CultureInfo.InvariantCulture));
    }
}
