using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Microsoft.Win32;

namespace TariffToolsUpdater
{
    public static class AppDefaults
    {
        public const string DefaultRepo = "GodAzrail/Tariff-Tools-Suite";
        public const string DefaultBranch = "main";
        public const int DefaultIntervalMinutes = 10;
        public const string AppFolderName = "TariffToolsSuite";
        public const string AutoStartKeyName = "TariffToolsSuiteUpdater";
        public const string MutexName = @"Local\TariffToolsSuiteUpdaterMutex";
        public const string ShowEventName = @"Local\TariffToolsSuiteUpdaterShowEvent";
    }

    public class UpdaterConfig
    {
        public string repo { get; set; }
        public string branch { get; set; }
        public string installDir { get; set; }
        public int checkIntervalMinutes { get; set; }
        public bool autoUpdate { get; set; }
        public bool autoStart { get; set; }
        public string githubToken { get; set; }

        public UpdaterConfig()
        {
            repo = AppDefaults.DefaultRepo;
            branch = AppDefaults.DefaultBranch;
            installDir = "";
            checkIntervalMinutes = AppDefaults.DefaultIntervalMinutes;
            autoUpdate = true;
            autoStart = true;
            githubToken = "";
        }
    }

    public class UpdaterState
    {
        public string lastSha { get; set; }
        public string version { get; set; }
        public string lastCheckUtc { get; set; }
        public string lastUpdateUtc { get; set; }

        public UpdaterState()
        {
            lastSha = "";
            version = "";
            lastCheckUtc = "";
            lastUpdateUtc = "";
        }
    }

    public static class StorageHelper
    {
        private static readonly JavaScriptSerializer Json = new JavaScriptSerializer();

        public static string GetAppDataDir()
        {
            string localAppData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            string dir = Path.Combine(localAppData, AppDefaults.AppFolderName);
            Directory.CreateDirectory(dir);
            return dir;
        }

        public static string GetDefaultInstallDir()
        {
            return Path.Combine(GetAppDataDir(), "extension");
        }

        public static string GetUserConfigPath()
        {
            return Path.Combine(GetAppDataDir(), "config.json");
        }

        public static string GetLocalBundledConfigPath()
        {
            string exeDir = AppDomain.CurrentDomain.BaseDirectory;
            return Path.Combine(exeDir, "updater-config.json");
        }

        public static string GetStatePath()
        {
            return Path.Combine(GetAppDataDir(), "state.json");
        }

        public static UpdaterConfig LoadConfig()
        {
            UpdaterConfig cfg = new UpdaterConfig();

            string bundledPath = GetLocalBundledConfigPath();
            if (File.Exists(bundledPath))
            {
                MergeJsonIntoConfig(bundledPath, cfg);
            }

            string userPath = GetUserConfigPath();
            if (File.Exists(userPath))
            {
                MergeJsonIntoConfig(userPath, cfg);
            }

            if (string.IsNullOrWhiteSpace(cfg.branch))
            {
                cfg.branch = AppDefaults.DefaultBranch;
            }
            if (cfg.checkIntervalMinutes < 1)
            {
                cfg.checkIntervalMinutes = AppDefaults.DefaultIntervalMinutes;
            }

            cfg.repo = NormalizeRepo(cfg.repo);
            if (string.IsNullOrEmpty(cfg.repo))
            {
                cfg.repo = AppDefaults.DefaultRepo;
            }

            return cfg;
        }

        private static void MergeJsonIntoConfig(string path, UpdaterConfig target)
        {
            try
            {
                string raw = File.ReadAllText(path, Encoding.UTF8);
                UpdaterConfig loaded = Json.Deserialize<UpdaterConfig>(raw);
                if (loaded == null) return;

                if (!string.IsNullOrWhiteSpace(loaded.repo)) target.repo = loaded.repo.Trim();
                if (!string.IsNullOrWhiteSpace(loaded.branch)) target.branch = loaded.branch.Trim();
                if (loaded.installDir != null) target.installDir = loaded.installDir.Trim();
                if (loaded.checkIntervalMinutes > 0) target.checkIntervalMinutes = loaded.checkIntervalMinutes;
                target.autoUpdate = loaded.autoUpdate;
                target.autoStart = loaded.autoStart;
                if (loaded.githubToken != null) target.githubToken = loaded.githubToken.Trim();
            }
            catch
            {
                // Ignore malformed config file and keep defaults
            }
        }

        public static void SaveConfig(UpdaterConfig cfg)
        {
            string path = GetUserConfigPath();
            string raw = Json.Serialize(cfg);
            File.WriteAllText(path, raw, Encoding.UTF8);
        }

        public static UpdaterState LoadState()
        {
            string path = GetStatePath();
            if (File.Exists(path))
            {
                try
                {
                    string raw = File.ReadAllText(path, Encoding.UTF8);
                    UpdaterState st = Json.Deserialize<UpdaterState>(raw);
                    if (st != null) return st;
                }
                catch
                {
                }
            }
            return new UpdaterState();
        }

        public static void SaveState(UpdaterState st)
        {
            string path = GetStatePath();
            string raw = Json.Serialize(st);
            File.WriteAllText(path, raw, Encoding.UTF8);
        }

        public static string ResolveInstallDir(UpdaterConfig cfg)
        {
            if (cfg != null && !string.IsNullOrWhiteSpace(cfg.installDir))
            {
                return Environment.ExpandEnvironmentVariables(cfg.installDir.Trim());
            }
            return GetDefaultInstallDir();
        }

        public static bool IsRepoConfigured(string repo)
        {
            if (string.IsNullOrWhiteSpace(repo)) return false;
            string norm = NormalizeRepo(repo);
            if (string.IsNullOrEmpty(norm)) return false;
            if (norm.StartsWith("OWNER/", StringComparison.OrdinalIgnoreCase)) return false;
            return true;
        }

        public static string NormalizeRepo(string input)
        {
            if (string.IsNullOrWhiteSpace(input)) return "";
            string s = input.Trim();
            s = s.TrimEnd('/');

            if (s.EndsWith(".git", StringComparison.OrdinalIgnoreCase))
            {
                s = s.Substring(0, s.Length - 4);
            }

            Match urlMatch = Regex.Match(
                s,
                @"^https?://github\.com/([^/]+/[^/]+?)(?:/(?:tree|blob|releases|archive)/.*)?$",
                RegexOptions.IgnoreCase
            );
            if (urlMatch.Success)
            {
                return urlMatch.Groups[1].Value;
            }

            Match shortMatch = Regex.Match(s, @"^([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)$");
            if (shortMatch.Success)
            {
                return shortMatch.Groups[1].Value;
            }

            return "";
        }

        public static string ReadManifestVersion(string installDir)
        {
            try
            {
                string manifestPath = Path.Combine(installDir, "manifest.json");
                if (!File.Exists(manifestPath)) return "";
                string raw = File.ReadAllText(manifestPath, Encoding.UTF8);
                Dictionary<string, object> dict = Json.Deserialize<Dictionary<string, object>>(raw);
                if (dict != null && dict.ContainsKey("version") && dict["version"] != null)
                {
                    return dict["version"].ToString();
                }
            }
            catch
            {
            }
            return "";
        }
    }

    public static class AutoStartHelper
    {
        private const string RunSubKey = @"Software\Microsoft\Windows\CurrentVersion\Run";

        public static void SetAutoStart(bool enabled)
        {
            try
            {
                using (RegistryKey key = Registry.CurrentUser.OpenSubKey(RunSubKey, true))
                {
                    if (key == null) return;
                    if (enabled)
                    {
                        string exePath = Application.ExecutablePath;
                        key.SetValue(AppDefaults.AutoStartKeyName, "\"" + exePath + "\" --minimized");
                    }
                    else
                    {
                        key.DeleteValue(AppDefaults.AutoStartKeyName, false);
                    }
                }
            }
            catch
            {
            }
        }
    }

    public static class BrowserHelper
    {
        public static string FindBrowserExecutable(string browserId)
        {
            List<string> candidates = new List<string>();
            string local = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            string pf = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles);
            string pf86 = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86);

            if (browserId == "chrome")
            {
                candidates.Add(Path.Combine(pf, @"Google\Chrome\Application\chrome.exe"));
                candidates.Add(Path.Combine(pf86, @"Google\Chrome\Application\chrome.exe"));
                candidates.Add(Path.Combine(local, @"Google\Chrome\Application\chrome.exe"));
                AddAppPath(candidates, "chrome.exe");
            }
            else if (browserId == "yandex")
            {
                candidates.Add(Path.Combine(local, @"Yandex\YandexBrowser\Application\browser.exe"));
                candidates.Add(Path.Combine(pf86, @"Yandex\YandexBrowser\Application\browser.exe"));
                candidates.Add(Path.Combine(pf, @"Yandex\YandexBrowser\Application\browser.exe"));
                AddAppPath(candidates, "browser.exe");
            }
            else if (browserId == "edge")
            {
                candidates.Add(Path.Combine(pf86, @"Microsoft\Edge\Application\msedge.exe"));
                candidates.Add(Path.Combine(pf, @"Microsoft\Edge\Application\msedge.exe"));
                AddAppPath(candidates, "msedge.exe");
            }

            foreach (string path in candidates)
            {
                if (!string.IsNullOrWhiteSpace(path) && File.Exists(path))
                {
                    return path;
                }
            }
            return null;
        }

        private static void AddAppPath(List<string> list, string exeName)
        {
            string subKey = @"Software\Microsoft\Windows\CurrentVersion\App Paths\" + exeName;
            try
            {
                using (RegistryKey k1 = Registry.CurrentUser.OpenSubKey(subKey))
                {
                    if (k1 != null)
                    {
                        object val = k1.GetValue("");
                        if (val != null) list.Add(val.ToString().Trim('"'));
                    }
                }
            }
            catch { }

            try
            {
                using (RegistryKey k2 = Registry.LocalMachine.OpenSubKey(subKey))
                {
                    if (k2 != null)
                    {
                        object val = k2.GetValue("");
                        if (val != null) list.Add(val.ToString().Trim('"'));
                    }
                }
            }
            catch { }
        }

        public static bool OpenExtensionsPage(string browserId, out string extensionsUrl, out string error)
        {
            error = "";
            if (browserId == "yandex") extensionsUrl = "browser://extensions/";
            else if (browserId == "edge") extensionsUrl = "edge://extensions/";
            else extensionsUrl = "chrome://extensions/";

            string exe = FindBrowserExecutable(browserId);
            if (string.IsNullOrEmpty(exe))
            {
                error = "Браузер не найден на компьютере. Ссылка скопирована в буфер обмена: " + extensionsUrl;
                return false;
            }

            try
            {
                ProcessStartInfo psi = new ProcessStartInfo();
                psi.FileName = exe;
                psi.Arguments = extensionsUrl;
                psi.UseShellExecute = true;
                Process.Start(psi);
                return true;
            }
            catch (Exception ex)
            {
                error = "Не удалось запустить браузер: " + ex.Message;
                return false;
            }
        }
    }

    public static class GitHubClient
    {
        private static readonly HashSet<string> ExcludedTopDirs = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
        {
            "installer",
            ".git",
            ".github",
            ".vscode",
            "node_modules"
        };

        private static readonly HashSet<string> ExcludedExtensions = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
        {
            ".rar",
            ".zip",
            ".7z",
            ".exe",
            ".msi"
        };

        public static string GetRemoteCommitSha(UpdaterConfig cfg)
        {
            string repo = StorageHelper.NormalizeRepo(cfg.repo);
            if (!StorageHelper.IsRepoConfigured(repo))
            {
                throw new InvalidOperationException("Не указан GitHub-репозиторий.");
            }

            string branch = string.IsNullOrWhiteSpace(cfg.branch) ? "main" : cfg.branch.Trim();
            string token = cfg.githubToken ?? "";

            // For public repositories, Git smart HTTP info/refs has no REST API rate limits.
            if (string.IsNullOrWhiteSpace(token))
            {
                try
                {
                    string refsUrl = string.Format("https://github.com/{0}/info/refs?service=git-upload-pack", repo);
                    string body = DownloadString(refsUrl, null, null);
                    string pattern = @"([0-9a-fA-F]{40})\s+refs/heads/" + Regex.Escape(branch) + @"(?:\0|\r|\n|$)";
                    Match m = Regex.Match(body, pattern);
                    if (m.Success)
                    {
                        return m.Groups[1].Value.ToLowerInvariant();
                    }
                }
                catch
                {
                    // Fall back to REST API below
                }
            }

            string apiUrl = string.Format("https://api.github.com/repos/{0}/commits/{1}", repo, Uri.EscapeDataString(branch));
            string sha = DownloadString(apiUrl, token, "application/vnd.github.sha").Trim();
            if (Regex.IsMatch(sha, @"^[0-9a-fA-F]{40}$"))
            {
                return sha.ToLowerInvariant();
            }

            throw new InvalidOperationException("Не удалось получить SHA коммита ветки " + branch);
        }

        public static string DownloadAndInstall(UpdaterConfig cfg, string targetDir)
        {
            string repo = StorageHelper.NormalizeRepo(cfg.repo);
            string branch = string.IsNullOrWhiteSpace(cfg.branch) ? "main" : cfg.branch.Trim();
            string token = cfg.githubToken ?? "";

            string appData = StorageHelper.GetAppDataDir();
            string tempZip = Path.Combine(appData, "download_" + Guid.NewGuid().ToString("N") + ".zip");
            string stagingDir = Path.Combine(appData, "staging_" + Guid.NewGuid().ToString("N"));

            try
            {
                string zipUrl = string.IsNullOrWhiteSpace(token)
                    ? string.Format("https://github.com/{0}/archive/refs/heads/{1}.zip", repo, Uri.EscapeDataString(branch))
                    : string.Format("https://api.github.com/repos/{0}/zipball/{1}", repo, Uri.EscapeDataString(branch));

                DownloadFile(zipUrl, tempZip, token);

                Directory.CreateDirectory(stagingDir);
                ExtractExtensionFromZip(tempZip, stagingDir);

                string manifestPath = Path.Combine(stagingDir, "manifest.json");
                if (!File.Exists(manifestPath))
                {
                    throw new InvalidOperationException("В скачанном архиве не найден manifest.json.");
                }

                SyncDirectories(stagingDir, targetDir);
                return StorageHelper.ReadManifestVersion(targetDir);
            }
            finally
            {
                TryDeleteFile(tempZip);
                TryDeleteDirectory(stagingDir);
            }
        }

        private static string DownloadString(string url, string token, string accept)
        {
            using (WebClient wc = CreateWebClient(token, accept))
            {
                wc.Encoding = Encoding.UTF8;
                return wc.DownloadString(url);
            }
        }

        private static void DownloadFile(string url, string destinationPath, string token)
        {
            using (WebClient wc = CreateWebClient(token, "application/vnd.github+json"))
            {
                wc.DownloadFile(url, destinationPath);
            }
        }

        private static WebClient CreateWebClient(string token, string accept)
        {
            WebClient wc = new WebClient();
            wc.Headers.Add("User-Agent", "TariffToolsSuite-Updater/1.0");
            if (!string.IsNullOrWhiteSpace(accept))
            {
                wc.Headers.Add("Accept", accept);
            }
            if (!string.IsNullOrWhiteSpace(token))
            {
                wc.Headers.Add("Authorization", "Bearer " + token.Trim());
            }
            return wc;
        }

        private static void ExtractExtensionFromZip(string zipPath, string stagingDir)
        {
            using (ZipArchive archive = ZipFile.OpenRead(zipPath))
            {
                string rootPrefix = FindManifestPrefix(archive);
                if (rootPrefix == null)
                {
                    throw new InvalidOperationException("В архиве репозитория отсутствует файл manifest.json.");
                }

                string fullStagingRoot = Path.GetFullPath(stagingDir);
                if (!fullStagingRoot.EndsWith(Path.DirectorySeparatorChar.ToString()))
                {
                    fullStagingRoot += Path.DirectorySeparatorChar;
                }

                foreach (ZipArchiveEntry entry in archive.Entries)
                {
                    string normalized = entry.FullName.Replace('\\', '/');
                    if (!normalized.StartsWith(rootPrefix, StringComparison.Ordinal))
                    {
                        continue;
                    }

                    string relative = normalized.Substring(rootPrefix.Length);
                    if (string.IsNullOrEmpty(relative) || relative.EndsWith("/"))
                    {
                        continue;
                    }

                    if (ShouldSkipEntry(relative))
                    {
                        continue;
                    }

                    string destPath = Path.GetFullPath(Path.Combine(stagingDir, relative.Replace('/', Path.DirectorySeparatorChar)));
                    if (!destPath.StartsWith(fullStagingRoot, StringComparison.OrdinalIgnoreCase))
                    {
                        continue;
                    }

                    string parentDir = Path.GetDirectoryName(destPath);
                    if (!string.IsNullOrEmpty(parentDir))
                    {
                        Directory.CreateDirectory(parentDir);
                    }

                    entry.ExtractToFile(destPath, true);
                }
            }
        }

        private static string FindManifestPrefix(ZipArchive archive)
        {
            string bestPrefix = null;
            int bestDepth = int.MaxValue;

            foreach (ZipArchiveEntry entry in archive.Entries)
            {
                string normalized = entry.FullName.Replace('\\', '/');
                if (normalized.Equals("manifest.json", StringComparison.OrdinalIgnoreCase))
                {
                    return "";
                }

                if (normalized.EndsWith("/manifest.json", StringComparison.OrdinalIgnoreCase))
                {
                    int depth = normalized.Split('/').Length;
                    if (depth < bestDepth)
                    {
                        bestDepth = depth;
                        bestPrefix = normalized.Substring(0, normalized.Length - "manifest.json".Length);
                    }
                }
            }

            return bestPrefix;
        }

        private static bool ShouldSkipEntry(string relativeUnixPath)
        {
            string[] parts = relativeUnixPath.Split(new[] { '/' }, StringSplitOptions.RemoveEmptyEntries);
            if (parts.Length == 0) return true;

            if (ExcludedTopDirs.Contains(parts[0]))
            {
                return true;
            }

            string ext = Path.GetExtension(parts[parts.Length - 1]);
            if (!string.IsNullOrEmpty(ext) && ExcludedExtensions.Contains(ext))
            {
                return true;
            }

            return false;
        }

        private static void SyncDirectories(string sourceDir, string targetDir)
        {
            Directory.CreateDirectory(targetDir);

            HashSet<string> expectedFiles = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

            foreach (string srcFile in Directory.GetFiles(sourceDir, "*", SearchOption.AllDirectories))
            {
                string rel = GetRelativePath(sourceDir, srcFile);
                expectedFiles.Add(rel);

                string dstFile = Path.Combine(targetDir, rel);
                string dstParent = Path.GetDirectoryName(dstFile);
                if (!string.IsNullOrEmpty(dstParent))
                {
                    Directory.CreateDirectory(dstParent);
                }

                File.Copy(srcFile, dstFile, true);
            }

            foreach (string existingFile in Directory.GetFiles(targetDir, "*", SearchOption.AllDirectories))
            {
                string rel = GetRelativePath(targetDir, existingFile);
                if (!expectedFiles.Contains(rel))
                {
                    TryDeleteFile(existingFile);
                }
            }

            string[] dirs = Directory.GetDirectories(targetDir, "*", SearchOption.AllDirectories);
            Array.Sort(dirs, delegate(string a, string b) { return b.Length.CompareTo(a.Length); });
            foreach (string dir in dirs)
            {
                try
                {
                    if (Directory.GetFiles(dir).Length == 0 && Directory.GetDirectories(dir).Length == 0)
                    {
                        Directory.Delete(dir, false);
                    }
                }
                catch
                {
                }
            }
        }

        private static string GetRelativePath(string rootDir, string fullPath)
        {
            string root = Path.GetFullPath(rootDir);
            if (!root.EndsWith(Path.DirectorySeparatorChar.ToString()))
            {
                root += Path.DirectorySeparatorChar;
            }
            string path = Path.GetFullPath(fullPath);
            if (path.StartsWith(root, StringComparison.OrdinalIgnoreCase))
            {
                return path.Substring(root.Length);
            }
            return Path.GetFileName(fullPath);
        }

        private static void TryDeleteFile(string path)
        {
            try
            {
                if (File.Exists(path)) File.Delete(path);
            }
            catch
            {
            }
        }

        private static void TryDeleteDirectory(string path)
        {
            try
            {
                if (Directory.Exists(path)) Directory.Delete(path, true);
            }
            catch
            {
            }
        }
    }

    public class MainForm : Form
    {
        private readonly NotifyIcon trayIcon;
        private readonly ContextMenuStrip trayMenu;
        private readonly ToolStripMenuItem menuStatusItem;
        private readonly System.Windows.Forms.Timer checkTimer;
        private readonly EventWaitHandle showEvent;

        private UpdaterConfig config;
        private UpdaterState state;
        private bool isBusy;
        private bool allowClose;
        private bool firstHideNotified;

        private TabControl tabs;
        private Label lblVersionValue;
        private Label lblShaValue;
        private Label lblLastCheckValue;
        private Label lblStatusValue;
        private TextBox txtInstallPath;
        private Button btnCheckUpdate;

        private TextBox txtRepo;
        private TextBox txtBranch;
        private TextBox txtSettingsInstallDir;
        private NumericUpDown numInterval;
        private CheckBox chkAutoUpdate;
        private CheckBox chkAutoStart;
        private TextBox txtToken;

        public MainForm(bool startMinimized, EventWaitHandle showEventHandle)
        {
            showEvent = showEventHandle;
            config = StorageHelper.LoadConfig();
            state = StorageHelper.LoadState();
            AutoStartHelper.SetAutoStart(config.autoStart);

            InitializeWindow();

            menuStatusItem = new ToolStripMenuItem("Статус: проверка...");
            menuStatusItem.Enabled = false;

            trayMenu = new ContextMenuStrip();
            trayMenu.Items.Add(menuStatusItem);
            trayMenu.Items.Add(new ToolStripSeparator());
            trayMenu.Items.Add("Открыть инструкцию и статус", null, delegate { ShowMainWindow(0); });
            trayMenu.Items.Add("Проверить обновления сейчас", null, delegate { TriggerUpdateCheck(true); });
            trayMenu.Items.Add("Открыть папку расширения", null, delegate { OpenInstallFolder(); });
            trayMenu.Items.Add("Настройки", null, delegate { ShowMainWindow(1); });
            trayMenu.Items.Add(new ToolStripSeparator());
            trayMenu.Items.Add("Выход", null, delegate { ExitApplication(); });

            trayIcon = new NotifyIcon();
            trayIcon.Text = "Tariff Tools Suite — Автообновление";
            trayIcon.Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath) ?? SystemIcons.Application;
            trayIcon.ContextMenuStrip = trayMenu;
            trayIcon.Visible = true;
            trayIcon.DoubleClick += delegate { ShowMainWindow(0); };

            checkTimer = new System.Windows.Forms.Timer();
            checkTimer.Interval = Math.Max(1, config.checkIntervalMinutes) * 60 * 1000;
            checkTimer.Tick += delegate { TriggerUpdateCheck(false); };
            checkTimer.Start();

            StartShowSignalListener();
            RefreshUiValues();

            string installDir = StorageHelper.ResolveInstallDir(config);
            bool hasManifest = File.Exists(Path.Combine(installDir, "manifest.json"));
            bool repoReady = StorageHelper.IsRepoConfigured(config.repo);

            if (!repoReady)
            {
                tabs.SelectedIndex = 1;
                SetStatusText("Укажите GitHub-репозиторий на вкладке «Настройки» и нажмите «Сохранить».");
                if (startMinimized)
                {
                    Show();
                }
            }
            else if (!hasManifest)
            {
                SetStatusText("Расширение ещё не скачано. Запускаю первую загрузку...");
                if (startMinimized)
                {
                    Show();
                }
                Shown += delegate
                {
                    TriggerUpdateCheck(true);
                };
            }
            else if (startMinimized)
            {
                System.Windows.Forms.Timer startupDelay = new System.Windows.Forms.Timer();
                startupDelay.Interval = 5000;
                startupDelay.Tick += delegate
                {
                    startupDelay.Stop();
                    startupDelay.Dispose();
                    TriggerUpdateCheck(false);
                };
                startupDelay.Start();
            }
            else
            {
                Shown += delegate
                {
                    TriggerUpdateCheck(false);
                };
            }
        }

        private void InitializeWindow()
        {
            Text = "Tariff Tools Suite — Установщик и автообновление";
            StartPosition = FormStartPosition.CenterScreen;
            ClientSize = new Size(640, 560);
            MinimumSize = new Size(600, 520);
            Font = new Font("Segoe UI", 9.5f);
            Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath) ?? SystemIcons.Application;

            tabs = new TabControl();
            tabs.Dock = DockStyle.Fill;
            tabs.Padding = new Point(12, 6);

            TabPage tabInstall = new TabPage("Установка и статус");
            TabPage tabSettings = new TabPage("Настройки");

            BuildInstallTab(tabInstall);
            BuildSettingsTab(tabSettings);

            tabs.TabPages.Add(tabInstall);
            tabs.TabPages.Add(tabSettings);
            Controls.Add(tabs);

            FormClosing += MainForm_FormClosing;
        }

        private void BuildInstallTab(TabPage page)
        {
            page.Padding = new Padding(14);
            page.BackColor = Color.White;

            GroupBox grpStatus = new GroupBox();
            grpStatus.Text = "Состояние расширения";
            grpStatus.Location = new Point(14, 12);
            grpStatus.Size = new Size(590, 178);
            grpStatus.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;

            AddLabel(grpStatus, "Версия расширения:", 14, 26, 150);
            lblVersionValue = AddValueLabel(grpStatus, "—", 170, 26, 400);

            AddLabel(grpStatus, "Коммит GitHub:", 14, 50, 150);
            lblShaValue = AddValueLabel(grpStatus, "—", 170, 50, 400);

            AddLabel(grpStatus, "Последняя проверка:", 14, 74, 150);
            lblLastCheckValue = AddValueLabel(grpStatus, "—", 170, 74, 400);

            AddLabel(grpStatus, "Статус:", 14, 98, 150);
            lblStatusValue = AddValueLabel(grpStatus, "Готов к работе", 170, 98, 405);
            lblStatusValue.AutoSize = false;
            lblStatusValue.Height = 36;

            btnCheckUpdate = new Button();
            btnCheckUpdate.Text = "Проверить и обновить сейчас";
            btnCheckUpdate.Location = new Point(14, 138);
            btnCheckUpdate.Size = new Size(220, 30);
            btnCheckUpdate.Click += delegate { TriggerUpdateCheck(true); };
            grpStatus.Controls.Add(btnCheckUpdate);

            Button btnOpenFolder = new Button();
            btnOpenFolder.Text = "Открыть папку расширения";
            btnOpenFolder.Location = new Point(244, 138);
            btnOpenFolder.Size = new Size(190, 30);
            btnOpenFolder.Click += delegate { OpenInstallFolder(); };
            grpStatus.Controls.Add(btnOpenFolder);

            GroupBox grpGuide = new GroupBox();
            grpGuide.Text = "Как добавить расширение в браузер (делается один раз)";
            grpGuide.Location = new Point(14, 200);
            grpGuide.Size = new Size(590, 300);
            grpGuide.Anchor = AnchorStyles.Top | AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right;

            Label lblPathHint = new Label();
            lblPathHint.Text = "Папка с файлами расширения:";
            lblPathHint.Location = new Point(14, 24);
            lblPathHint.AutoSize = true;
            grpGuide.Controls.Add(lblPathHint);

            txtInstallPath = new TextBox();
            txtInstallPath.Location = new Point(14, 46);
            txtInstallPath.Size = new Size(440, 25);
            txtInstallPath.ReadOnly = true;
            txtInstallPath.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            grpGuide.Controls.Add(txtInstallPath);

            Button btnCopyPath = new Button();
            btnCopyPath.Text = "Копировать путь";
            btnCopyPath.Location = new Point(462, 44);
            btnCopyPath.Size = new Size(114, 28);
            btnCopyPath.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            btnCopyPath.Click += delegate
            {
                CopyInstallPathToClipboard(true);
            };
            grpGuide.Controls.Add(btnCopyPath);

            TextBox txtSteps = new TextBox();
            txtSteps.Multiline = true;
            txtSteps.ReadOnly = true;
            txtSteps.BorderStyle = BorderStyle.None;
            txtSteps.BackColor = Color.FromArgb(248, 250, 252);
            txtSteps.Location = new Point(14, 84);
            txtSteps.Size = new Size(562, 152);
            txtSteps.Anchor = AnchorStyles.Top | AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right;
            txtSteps.Text =
                "1. Нажмите кнопку «Копировать путь» выше (либо выберите один из браузеров ниже — путь скопируется автоматически).\r\n" +
                "2. Нажмите кнопку браузера ниже (или откройте вручную: chrome://extensions, browser://extensions, edge://extensions).\r\n" +
                "3. Включите переключатель «Режим разработчика» (в правом верхнем углу).\r\n" +
                "4. Нажмите «Загрузить распакованное расширение», вставьте путь (Ctrl+V) и подтвердите выбор папки.\r\n" +
                "5. Дальше программа в трее сама будет качать обновления с GitHub после каждого push. Когда появится уведомление, нажмите значок обновления (↻) на карточке расширения или перезапустите браузер.";
            grpGuide.Controls.Add(txtSteps);

            Button btnChrome = new Button();
            btnChrome.Text = "Открыть Chrome";
            btnChrome.Location = new Point(14, 252);
            btnChrome.Size = new Size(165, 32);
            btnChrome.Anchor = AnchorStyles.Bottom | AnchorStyles.Left;
            btnChrome.Click += delegate { LaunchBrowserExtensions("chrome"); };
            grpGuide.Controls.Add(btnChrome);

            Button btnYandex = new Button();
            btnYandex.Text = "Открыть Яндекс.Браузер";
            btnYandex.Location = new Point(189, 252);
            btnYandex.Size = new Size(195, 32);
            btnYandex.Anchor = AnchorStyles.Bottom | AnchorStyles.Left;
            btnYandex.Click += delegate { LaunchBrowserExtensions("yandex"); };
            grpGuide.Controls.Add(btnYandex);

            Button btnEdge = new Button();
            btnEdge.Text = "Открыть Edge";
            btnEdge.Location = new Point(394, 252);
            btnEdge.Size = new Size(165, 32);
            btnEdge.Anchor = AnchorStyles.Bottom | AnchorStyles.Left;
            btnEdge.Click += delegate { LaunchBrowserExtensions("edge"); };
            grpGuide.Controls.Add(btnEdge);

            page.Controls.Add(grpStatus);
            page.Controls.Add(grpGuide);
        }

        private void BuildSettingsTab(TabPage page)
        {
            page.Padding = new Padding(16);
            page.BackColor = Color.White;

            int y = 20;
            AddLabel(page, "GitHub-репозиторий (owner/repo или URL):", 16, y, 280);
            y += 24;
            txtRepo = new TextBox();
            txtRepo.Location = new Point(16, y);
            txtRepo.Size = new Size(570, 26);
            txtRepo.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            page.Controls.Add(txtRepo);

            y += 38;
            AddLabel(page, "Ветка (branch):", 16, y, 160);
            AddLabel(page, "Интервал проверки (минут):", 220, y, 220);
            y += 24;

            txtBranch = new TextBox();
            txtBranch.Location = new Point(16, y);
            txtBranch.Size = new Size(180, 26);
            page.Controls.Add(txtBranch);

            numInterval = new NumericUpDown();
            numInterval.Location = new Point(220, y);
            numInterval.Size = new Size(110, 26);
            numInterval.Minimum = 1;
            numInterval.Maximum = 1440;
            page.Controls.Add(numInterval);

            y += 38;
            AddLabel(page, "Папка установки расширения (пусто = по умолчанию в AppData):", 16, y, 480);
            y += 24;

            txtSettingsInstallDir = new TextBox();
            txtSettingsInstallDir.Location = new Point(16, y);
            txtSettingsInstallDir.Size = new Size(468, 26);
            txtSettingsInstallDir.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            page.Controls.Add(txtSettingsInstallDir);

            Button btnBrowse = new Button();
            btnBrowse.Text = "Обзор...";
            btnBrowse.Location = new Point(494, y - 1);
            btnBrowse.Size = new Size(92, 28);
            btnBrowse.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            btnBrowse.Click += delegate
            {
                using (FolderBrowserDialog dlg = new FolderBrowserDialog())
                {
                    dlg.SelectedPath = StorageHelper.ResolveInstallDir(config);
                    if (dlg.ShowDialog() == DialogResult.OK)
                    {
                        txtSettingsInstallDir.Text = dlg.SelectedPath;
                    }
                }
            };
            page.Controls.Add(btnBrowse);

            y += 40;
            chkAutoUpdate = new CheckBox();
            chkAutoUpdate.Text = "Автоматически скачивать обновления при новом push в GitHub";
            chkAutoUpdate.Location = new Point(16, y);
            chkAutoUpdate.AutoSize = true;
            page.Controls.Add(chkAutoUpdate);

            y += 28;
            chkAutoStart = new CheckBox();
            chkAutoStart.Text = "Запускать программу в трее при входе в Windows";
            chkAutoStart.Location = new Point(16, y);
            chkAutoStart.AutoSize = true;
            page.Controls.Add(chkAutoStart);

            y += 36;
            AddLabel(page, "GitHub Token (необязательно, только если репозиторий приватный):", 16, y, 480);
            y += 24;
            txtToken = new TextBox();
            txtToken.Location = new Point(16, y);
            txtToken.Size = new Size(570, 26);
            txtToken.UseSystemPasswordChar = true;
            txtToken.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            page.Controls.Add(txtToken);

            y += 46;
            Button btnSave = new Button();
            btnSave.Text = "Сохранить и проверить сейчас";
            btnSave.Location = new Point(16, y);
            btnSave.Size = new Size(240, 34);
            btnSave.Click += delegate { SaveSettingsFromUi(); };
            page.Controls.Add(btnSave);
        }

        private static Label AddLabel(Control parent, string text, int x, int y, int width)
        {
            Label lbl = new Label();
            lbl.Text = text;
            lbl.Location = new Point(x, y);
            lbl.Size = new Size(width, 20);
            parent.Controls.Add(lbl);
            return lbl;
        }

        private static Label AddValueLabel(Control parent, string text, int x, int y, int width)
        {
            Label lbl = new Label();
            lbl.Text = text;
            lbl.Font = new Font("Segoe UI", 9.5f, FontStyle.Bold);
            lbl.Location = new Point(x, y);
            lbl.Size = new Size(width, 20);
            parent.Controls.Add(lbl);
            return lbl;
        }

        private void RefreshUiValues()
        {
            string installDir = StorageHelper.ResolveInstallDir(config);
            string localVersion = StorageHelper.ReadManifestVersion(installDir);
            if (!string.IsNullOrEmpty(localVersion))
            {
                state.version = localVersion;
            }

            lblVersionValue.Text = string.IsNullOrEmpty(state.version) ? "Не установлено" : "v" + state.version;
            lblShaValue.Text = string.IsNullOrEmpty(state.lastSha)
                ? "—"
                : state.lastSha.Substring(0, Math.Min(7, state.lastSha.Length));
            lblLastCheckValue.Text = FormatLocalTime(state.lastCheckUtc);
            txtInstallPath.Text = installDir;

            menuStatusItem.Text = string.IsNullOrEmpty(state.version)
                ? "Не установлено"
                : string.Format("Версия v{0} ({1})", state.version,
                    string.IsNullOrEmpty(state.lastSha) ? "—" : state.lastSha.Substring(0, Math.Min(7, state.lastSha.Length)));

            txtRepo.Text = config.repo;
            txtBranch.Text = config.branch;
            txtSettingsInstallDir.Text = config.installDir;
            numInterval.Value = Math.Max(1, Math.Min(1440, config.checkIntervalMinutes));
            chkAutoUpdate.Checked = config.autoUpdate;
            chkAutoStart.Checked = config.autoStart;
            txtToken.Text = config.githubToken ?? "";
        }

        private static string FormatLocalTime(string utcIso)
        {
            if (string.IsNullOrWhiteSpace(utcIso)) return "Ещё не проверялось";
            DateTime dt;
            if (DateTime.TryParse(utcIso, null, System.Globalization.DateTimeStyles.RoundtripKind, out dt))
            {
                return dt.ToLocalTime().ToString("dd.MM.yyyy HH:mm:ss");
            }
            return utcIso;
        }

        private void SaveSettingsFromUi()
        {
            string normalizedRepo = StorageHelper.NormalizeRepo(txtRepo.Text);
            if (!StorageHelper.IsRepoConfigured(normalizedRepo))
            {
                MessageBox.Show(
                    "Укажите корректный GitHub-репозиторий, например: username/Tariff-Tools-Suite",
                    "Проверка настроек",
                    MessageBoxButtons.OK,
                    MessageBoxIcon.Warning
                );
                return;
            }

            config.repo = normalizedRepo;
            config.branch = string.IsNullOrWhiteSpace(txtBranch.Text) ? "main" : txtBranch.Text.Trim();
            config.installDir = txtSettingsInstallDir.Text.Trim();
            config.checkIntervalMinutes = (int)numInterval.Value;
            config.autoUpdate = chkAutoUpdate.Checked;
            config.autoStart = chkAutoStart.Checked;
            config.githubToken = txtToken.Text.Trim();

            StorageHelper.SaveConfig(config);
            AutoStartHelper.SetAutoStart(config.autoStart);

            checkTimer.Stop();
            checkTimer.Interval = Math.Max(1, config.checkIntervalMinutes) * 60 * 1000;
            checkTimer.Start();

            RefreshUiValues();
            tabs.SelectedIndex = 0;
            TriggerUpdateCheck(true);
        }

        private void TriggerUpdateCheck(bool userInitiated)
        {
            if (isBusy) return;

            if (!StorageHelper.IsRepoConfigured(config.repo))
            {
                SetStatusText("Репозиторий не настроен. Откройте вкладку «Настройки».");
                if (userInitiated) ShowMainWindow(1);
                return;
            }

            isBusy = true;
            btnCheckUpdate.Enabled = false;
            SetStatusText("Проверка обновлений на GitHub...");

            UpdaterConfig snapshotCfg = new UpdaterConfig
            {
                repo = config.repo,
                branch = config.branch,
                installDir = config.installDir,
                checkIntervalMinutes = config.checkIntervalMinutes,
                autoUpdate = config.autoUpdate,
                autoStart = config.autoStart,
                githubToken = config.githubToken
            };

            Thread worker = new Thread(delegate()
            {
                string resultStatus = "";
                bool updated = false;
                bool firstInstall = false;
                string newVersion = "";
                string newSha = "";
                string errorMsg = "";

                try
                {
                    string installDir = StorageHelper.ResolveInstallDir(snapshotCfg);
                    bool existedBefore = File.Exists(Path.Combine(installDir, "manifest.json"));

                    string remoteSha = GitHubClient.GetRemoteCommitSha(snapshotCfg);
                    state.lastCheckUtc = DateTime.UtcNow.ToString("o");

                    bool needDownload = !existedBefore || !string.Equals(state.lastSha, remoteSha, StringComparison.OrdinalIgnoreCase);

                    if (needDownload && (snapshotCfg.autoUpdate || userInitiated || !existedBefore))
                    {
                        BeginInvoke((MethodInvoker)delegate
                        {
                            SetStatusText("Скачивание обновления с GitHub...");
                        });

                        newVersion = GitHubClient.DownloadAndInstall(snapshotCfg, installDir);
                        newSha = remoteSha;
                        state.lastSha = newSha;
                        state.version = newVersion;
                        state.lastUpdateUtc = DateTime.UtcNow.ToString("o");
                        StorageHelper.SaveState(state);

                        updated = true;
                        firstInstall = !existedBefore;
                        resultStatus = firstInstall
                            ? string.Format("Скачано v{0} ({1}). Добавьте папку в браузер по инструкции ниже.", newVersion, ShortSha(newSha))
                            : string.Format("Обновлено до v{0} ({1}). Перезагрузите расширение в браузере.", newVersion, ShortSha(newSha));
                    }
                    else if (needDownload)
                    {
                        StorageHelper.SaveState(state);
                        resultStatus = string.Format("Доступен новый коммит {0} (автообновление отключено).", ShortSha(remoteSha));
                    }
                    else
                    {
                        StorageHelper.SaveState(state);
                        string curVer = StorageHelper.ReadManifestVersion(installDir);
                        resultStatus = string.Format("Установлена актуальная версия v{0} ({1}).", curVer, ShortSha(remoteSha));
                    }
                }
                catch (Exception ex)
                {
                    errorMsg = ex.Message;
                    resultStatus = "Ошибка проверки: " + errorMsg;
                }

                try
                {
                    BeginInvoke((MethodInvoker)delegate
                    {
                        isBusy = false;
                        btnCheckUpdate.Enabled = true;
                        RefreshUiValues();
                        SetStatusText(resultStatus);

                        if (updated)
                        {
                            if (firstInstall)
                            {
                                ShowMainWindow(0);
                                trayIcon.ShowBalloonTip(
                                    6000,
                                    "Tariff Tools Suite скачан",
                                    string.Format("Версия v{0} готова. Добавьте папку в браузер по инструкции в окне.", newVersion),
                                    ToolTipIcon.Info
                                );
                            }
                            else
                            {
                                trayIcon.ShowBalloonTip(
                                    7000,
                                    "Tariff Tools Suite обновлён",
                                    string.Format("Установлена версия v{0} ({1}). Нажмите ↻ на карточке расширения в браузере или перезапустите его.", newVersion, ShortSha(newSha)),
                                    ToolTipIcon.Info
                                );
                            }
                        }
                        else if (userInitiated && !string.IsNullOrEmpty(errorMsg))
                        {
                            MessageBox.Show(errorMsg, "Ошибка обновления", MessageBoxButtons.OK, MessageBoxIcon.Error);
                        }
                    });
                }
                catch
                {
                }
            });

            worker.IsBackground = true;
            worker.Start();
        }

        private static string ShortSha(string sha)
        {
            if (string.IsNullOrEmpty(sha)) return "—";
            return sha.Substring(0, Math.Min(7, sha.Length));
        }

        private void SetStatusText(string text)
        {
            if (lblStatusValue != null)
            {
                lblStatusValue.Text = text;
            }
        }

        private void CopyInstallPathToClipboard(bool showBalloon)
        {
            string dir = StorageHelper.ResolveInstallDir(config);
            try
            {
                Clipboard.SetText(dir);
                if (showBalloon)
                {
                    trayIcon.ShowBalloonTip(2500, "Путь скопирован", dir, ToolTipIcon.Info);
                }
            }
            catch
            {
            }
        }

        private void OpenInstallFolder()
        {
            string dir = StorageHelper.ResolveInstallDir(config);
            Directory.CreateDirectory(dir);
            try
            {
                Process.Start("explorer.exe", "\"" + dir + "\"");
            }
            catch (Exception ex)
            {
                MessageBox.Show("Не удалось открыть папку: " + ex.Message, "Ошибка", MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
        }

        private void LaunchBrowserExtensions(string browserId)
        {
            CopyInstallPathToClipboard(false);

            string extUrl;
            string err;
            if (!BrowserHelper.OpenExtensionsPage(browserId, out extUrl, out err))
            {
                try { Clipboard.SetText(extUrl); } catch { }
                MessageBox.Show(err, "Открытие браузера", MessageBoxButtons.OK, MessageBoxIcon.Information);
            }
            else
            {
                trayIcon.ShowBalloonTip(
                    4500,
                    "Путь к папке в буфере обмена",
                    "Включите «Режим разработчика», нажмите «Загрузить распакованное» и вставьте путь (Ctrl+V).",
                    ToolTipIcon.Info
                );
            }
        }

        private void ShowMainWindow(int tabIndex)
        {
            if (tabIndex >= 0 && tabIndex < tabs.TabCount)
            {
                tabs.SelectedIndex = tabIndex;
            }
            if (!Visible)
            {
                Show();
            }
            if (WindowState == FormWindowState.Minimized)
            {
                WindowState = FormWindowState.Normal;
            }
            Activate();
        }

        private void StartShowSignalListener()
        {
            if (showEvent == null) return;
            Thread t = new Thread(delegate()
            {
                while (!allowClose)
                {
                    try
                    {
                        if (showEvent.WaitOne(1000))
                        {
                            if (allowClose) break;
                            BeginInvoke((MethodInvoker)delegate
                            {
                                ShowMainWindow(0);
                            });
                        }
                    }
                    catch
                    {
                        break;
                    }
                }
            });
            t.IsBackground = true;
            t.Start();
        }

        private void MainForm_FormClosing(object sender, FormClosingEventArgs e)
        {
            if (!allowClose && e.CloseReason == CloseReason.UserClosing)
            {
                e.Cancel = true;
                Hide();
                if (!firstHideNotified)
                {
                    firstHideNotified = true;
                    trayIcon.ShowBalloonTip(
                        3000,
                        "Tariff Tools Suite работает в трее",
                        "Программа продолжит проверять обновления с GitHub в фоне.",
                        ToolTipIcon.Info
                    );
                }
            }
        }

        private void ExitApplication()
        {
            allowClose = true;
            checkTimer.Stop();
            trayIcon.Visible = false;
            trayIcon.Dispose();
            if (showEvent != null)
            {
                try { showEvent.Set(); } catch { }
            }
            Application.Exit();
        }
    }

    internal static class Program
    {
        [STAThread]
        private static void Main(string[] args)
        {
            ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12 | (SecurityProtocolType)3072;

            bool startMinimized = false;
            foreach (string arg in args)
            {
                if (string.Equals(arg, "--minimized", StringComparison.OrdinalIgnoreCase) ||
                    string.Equals(arg, "/minimized", StringComparison.OrdinalIgnoreCase))
                {
                    startMinimized = true;
                }
            }

            bool createdNew;
            using (Mutex mutex = new Mutex(true, AppDefaults.MutexName, out createdNew))
            {
                EventWaitHandle showEvent = new EventWaitHandle(false, EventResetMode.AutoReset, AppDefaults.ShowEventName);

                if (!createdNew)
                {
                    showEvent.Set();
                    return;
                }

                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);

                MainForm form = new MainForm(startMinimized, showEvent);
                if (startMinimized)
                {
                    // Ensure handle creation for BeginInvoke without showing the window
                    IntPtr unused = form.Handle;
                    Application.Run();
                }
                else
                {
                    Application.Run(form);
                }
            }
        }
    }
}
