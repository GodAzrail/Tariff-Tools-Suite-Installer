param(
    [ValidateSet("Install", "Update", "Check", "RegisterTask", "UnregisterTask", "Guide")]
    [string]$Action = "Install",
    [string]$Repo = "",
    [string]$Branch = "",
    [string]$InstallDir = "",
    [string]$Token = "",
    [int]$IntervalMinutes = 15,
    [switch]$Force,
    [switch]$Silent,
    [switch]$NotifyOnUpdate
)

$ErrorActionPreference = "Stop"

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 -bor 3072
}
catch {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
}

Add-Type -AssemblyName System.IO.Compression.FileSystem

$AppDataDir = Join-Path $env:LOCALAPPDATA "TariffToolsSuite"
$DefaultInstallDir = Join-Path $AppDataDir "extension"
$UserConfigPath = Join-Path $AppDataDir "config.json"
$StatePath = Join-Path $AppDataDir "state.json"
$TaskName = "TariffToolsSuiteAutoUpdate"

function Ensure-Directory {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -ItemType Directory -Path $Path -Force | Out-Null
    }
}

function Normalize-Repo {
    param([string]$InputRepo)
    if ([string]::IsNullOrWhiteSpace($InputRepo)) { return "" }
    $s = $InputRepo.Trim().TrimEnd('/')
    if ($s.EndsWith(".git", [StringComparison]::OrdinalIgnoreCase)) {
        $s = $s.Substring(0, $s.Length - 4)
    }
    if ($s -match '^https?://github\.com/([^/]+/[^/]+?)(?:/(?:tree|blob|releases|archive)/.*)?$') {
        return $Matches[1]
    }
    if ($s -match '^([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)$') {
        return $Matches[1]
    }
    return ""
}

function Test-RepoConfigured {
    param([string]$RepoName)
    if ([string]::IsNullOrWhiteSpace($RepoName)) { return $false }
    if ($RepoName.StartsWith("OWNER/", [StringComparison]::OrdinalIgnoreCase)) { return $false }
    return $true
}

function Load-JsonFile {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    try {
        $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
        return $raw | ConvertFrom-Json
    }
    catch {
        return $null
    }
}

function Save-JsonFile {
    param([string]$Path, $Object)
    $parent = Split-Path -Parent $Path
    if ($parent) { Ensure-Directory $parent }
    $json = $Object | ConvertTo-Json -Depth 5
    [System.IO.File]::WriteAllText($Path, $json, [System.Text.Encoding]::UTF8)
}

function Resolve-EffectiveConfig {
    $cfg = [ordered]@{
        repo = "GodAzrail/Tariff-Tools-Suite"
        branch = "main"
        installDir = ""
        checkIntervalMinutes = 15
        autoUpdate = $true
        autoStart = $true
        githubToken = ""
    }

    $scriptPath = $null
    if ($PSCommandPath) {
        $scriptPath = $PSCommandPath
    }
    elseif ($MyInvocation.MyCommand.Path) {
        $scriptPath = $MyInvocation.MyCommand.Path
    }

    if ($scriptPath) {
        $bundledCfg = Join-Path (Split-Path -Parent $scriptPath) "updater-config.json"
        $loadedBundled = Load-JsonFile $bundledCfg
        if ($loadedBundled) {
            if ($loadedBundled.repo) { $cfg.repo = [string]$loadedBundled.repo }
            if ($loadedBundled.branch) { $cfg.branch = [string]$loadedBundled.branch }
            if ($loadedBundled.installDir) { $cfg.installDir = [string]$loadedBundled.installDir }
            if ($loadedBundled.checkIntervalMinutes) { $cfg.checkIntervalMinutes = [int]$loadedBundled.checkIntervalMinutes }
            if ($loadedBundled.githubToken) { $cfg.githubToken = [string]$loadedBundled.githubToken }
        }
    }

    $loadedUser = Load-JsonFile $UserConfigPath
    if ($loadedUser) {
        if ($loadedUser.repo) { $cfg.repo = [string]$loadedUser.repo }
        if ($loadedUser.branch) { $cfg.branch = [string]$loadedUser.branch }
        if ($null -ne $loadedUser.installDir) { $cfg.installDir = [string]$loadedUser.installDir }
        if ($loadedUser.checkIntervalMinutes) { $cfg.checkIntervalMinutes = [int]$loadedUser.checkIntervalMinutes }
        if ($null -ne $loadedUser.autoUpdate) { $cfg.autoUpdate = [bool]$loadedUser.autoUpdate }
        if ($null -ne $loadedUser.autoStart) { $cfg.autoStart = [bool]$loadedUser.autoStart }
        if ($null -ne $loadedUser.githubToken) { $cfg.githubToken = [string]$loadedUser.githubToken }
    }

    if (-not [string]::IsNullOrWhiteSpace($env:TTS_REPO)) { $cfg.repo = $env:TTS_REPO }
    if (-not [string]::IsNullOrWhiteSpace($env:TTS_BRANCH)) { $cfg.branch = $env:TTS_BRANCH }
    if (-not [string]::IsNullOrWhiteSpace($env:TTS_INSTALL_DIR)) { $cfg.installDir = $env:TTS_INSTALL_DIR }
    if (-not [string]::IsNullOrWhiteSpace($env:TTS_TOKEN)) { $cfg.githubToken = $env:TTS_TOKEN }

    if (-not [string]::IsNullOrWhiteSpace($Repo)) { $cfg.repo = $Repo }
    if (-not [string]::IsNullOrWhiteSpace($Branch)) { $cfg.branch = $Branch }
    if (-not [string]::IsNullOrWhiteSpace($InstallDir)) { $cfg.installDir = $InstallDir }
    if (-not [string]::IsNullOrWhiteSpace($Token)) { $cfg.githubToken = $Token }

    $norm = Normalize-Repo $cfg.repo
    if ($norm) { $cfg.repo = $norm }

    if (-not (Test-RepoConfigured $cfg.repo) -and -not $Silent) {
        $inputRepo = Read-Host "Введите GitHub-репозиторий (например, username/Tariff-Tools-Suite или URL)"
        $normInput = Normalize-Repo $inputRepo
        if (-not (Test-RepoConfigured $normInput)) {
            throw "Указан некорректный GitHub-репозиторий."
        }
        $cfg.repo = $normInput
    }

    if (-not (Test-RepoConfigured $cfg.repo)) {
        throw "GitHub-репозиторий не задан. Передайте -Repo 'owner/repo' или `$env:TTS_REPO."
    }

    $targetDir = if ([string]::IsNullOrWhiteSpace($cfg.installDir)) {
        $DefaultInstallDir
    }
    else {
        [Environment]::ExpandEnvironmentVariables($cfg.installDir)
    }

    return [pscustomobject]@{
        Config = [pscustomobject]$cfg
        TargetDir = $targetDir
    }
}

function Convert-ResponseContentToString {
    param($Content)
    if ($Content -is [byte[]]) {
        return [System.Text.Encoding]::UTF8.GetString($Content)
    }
    return [string]$Content
}

function Get-RemoteCommitSha {
    param(
        [string]$RepoName,
        [string]$BranchName,
        [string]$AuthToken
    )

    if ([string]::IsNullOrWhiteSpace($AuthToken)) {
        try {
            $refsUrl = "https://github.com/$RepoName/info/refs?service=git-upload-pack"
            $resp = Invoke-WebRequest -Uri $refsUrl -UseBasicParsing -Headers @{ "User-Agent" = "TariffToolsSuite-CLI/1.0" } -TimeoutSec 20
            $body = Convert-ResponseContentToString $resp.Content
            $pattern = "([0-9a-fA-F]{40})\s+refs/heads/$([Regex]::Escape($BranchName))(?:\0|\r|\n|$)"
            if ($body -match $pattern) {
                return $Matches[1].ToLowerInvariant()
            }
        }
        catch {
            # Fallback to API below
        }
    }

    $headers = @{
        "User-Agent" = "TariffToolsSuite-CLI/1.0"
        "Accept"     = "application/vnd.github.sha"
    }
    if (-not [string]::IsNullOrWhiteSpace($AuthToken)) {
        $headers["Authorization"] = "Bearer $($AuthToken.Trim())"
    }

    $apiUrl = "https://api.github.com/repos/$RepoName/commits/$([Uri]::EscapeDataString($BranchName))"
    $shaResp = Invoke-WebRequest -Uri $apiUrl -UseBasicParsing -Headers $headers -TimeoutSec 20
    $sha = (Convert-ResponseContentToString $shaResp.Content).Trim()
    if ($sha -match '^[0-9a-fA-F]{40}$') {
        return $sha.ToLowerInvariant()
    }
    throw "Не удалось получить SHA последнего коммита ветки '$BranchName'."
}

function Download-And-Sync {
    param(
        [string]$RepoName,
        [string]$BranchName,
        [string]$AuthToken,
        [string]$TargetDir
    )

    Ensure-Directory $AppDataDir
    $guid = [Guid]::NewGuid().ToString("N")
    $tempZip = Join-Path $AppDataDir "download_$guid.zip"
    $stagingDir = Join-Path $AppDataDir "staging_$guid"

    $excludedTopDirs = @("installer", ".git", ".github", ".vscode", "node_modules")
    $excludedExts = @(".rar", ".zip", ".7z", ".exe", ".msi")

    try {
        $headers = @{ "User-Agent" = "TariffToolsSuite-CLI/1.0" }
        if ([string]::IsNullOrWhiteSpace($AuthToken)) {
            $zipUrl = "https://github.com/$RepoName/archive/refs/heads/$([Uri]::EscapeDataString($BranchName)).zip"
        }
        else {
            $zipUrl = "https://api.github.com/repos/$RepoName/zipball/$([Uri]::EscapeDataString($BranchName))"
            $headers["Authorization"] = "Bearer $($AuthToken.Trim())"
            $headers["Accept"] = "application/vnd.github+json"
        }

        Invoke-WebRequest -Uri $zipUrl -OutFile $tempZip -UseBasicParsing -Headers $headers -TimeoutSec 60

        Ensure-Directory $stagingDir
        $archive = [System.IO.Compression.ZipFile]::OpenRead($tempZip)
        try {
            $bestPrefix = $null
            $bestDepth = [int]::MaxValue

            foreach ($entry in $archive.Entries) {
                $normName = $entry.FullName.Replace('\', '/')
                if ($normName.Equals("manifest.json", [StringComparison]::OrdinalIgnoreCase)) {
                    $bestPrefix = ""
                    break
                }
                if ($normName.EndsWith("/manifest.json", [StringComparison]::OrdinalIgnoreCase)) {
                    $depth = $normName.Split('/').Length
                    if ($depth -lt $bestDepth) {
                        $bestDepth = $depth
                        $bestPrefix = $normName.Substring(0, $normName.Length - "manifest.json".Length)
                    }
                }
            }

            if ($null -eq $bestPrefix) {
                throw "В архиве репозитория не найден manifest.json."
            }

            $fullStagingRoot = [System.IO.Path]::GetFullPath($stagingDir)
            if (-not $fullStagingRoot.EndsWith([System.IO.Path]::DirectorySeparatorChar)) {
                $fullStagingRoot += [System.IO.Path]::DirectorySeparatorChar
            }

            foreach ($entry in $archive.Entries) {
                $normName = $entry.FullName.Replace('\', '/')
                if (-not $normName.StartsWith($bestPrefix, [StringComparison]::Ordinal)) { continue }
                $rel = $normName.Substring($bestPrefix.Length)
                if ([string]::IsNullOrEmpty($rel) -or $rel.EndsWith("/")) { continue }

                $parts = $rel.Split('/')
                if ($parts.Length -eq 0) { continue }
                if ($excludedTopDirs -contains $parts[0].ToLowerInvariant()) { continue }

                $ext = [System.IO.Path]::GetExtension($parts[$parts.Length - 1]).ToLowerInvariant()
                if ($excludedExts -contains $ext) { continue }

                $destPath = [System.IO.Path]::GetFullPath((Join-Path $stagingDir ($rel.Replace('/', [System.IO.Path]::DirectorySeparatorChar))))
                if (-not $destPath.StartsWith($fullStagingRoot, [StringComparison]::OrdinalIgnoreCase)) { continue }

                $parent = Split-Path -Parent $destPath
                if ($parent) { Ensure-Directory $parent }
                [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $destPath, $true)
            }
        }
        finally {
            $archive.Dispose()
        }

        $stagingManifest = Join-Path $stagingDir "manifest.json"
        if (-not (Test-Path -LiteralPath $stagingManifest)) {
            throw "После распаковки не найден manifest.json."
        }

        Ensure-Directory $TargetDir
        $expectedRelPaths = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)

        $stagingRootSlash = [System.IO.Path]::GetFullPath($stagingDir)
        if (-not $stagingRootSlash.EndsWith([System.IO.Path]::DirectorySeparatorChar)) {
            $stagingRootSlash += [System.IO.Path]::DirectorySeparatorChar
        }

        Get-ChildItem -LiteralPath $stagingDir -Recurse -File | ForEach-Object {
            $rel = $_.FullName.Substring($stagingRootSlash.Length)
            [void]$expectedRelPaths.Add($rel)
            $dst = Join-Path $TargetDir $rel
            $dstParent = Split-Path -Parent $dst
            if ($dstParent) { Ensure-Directory $dstParent }
            Copy-Item -LiteralPath $_.FullName -Destination $dst -Force
        }

        $targetRootSlash = [System.IO.Path]::GetFullPath($TargetDir)
        if (-not $targetRootSlash.EndsWith([System.IO.Path]::DirectorySeparatorChar)) {
            $targetRootSlash += [System.IO.Path]::DirectorySeparatorChar
        }

        Get-ChildItem -LiteralPath $TargetDir -Recurse -File | ForEach-Object {
            $rel = $_.FullName.Substring($targetRootSlash.Length)
            if (-not $expectedRelPaths.Contains($rel)) {
                Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue
            }
        }

        Get-ChildItem -LiteralPath $TargetDir -Recurse -Directory |
            Sort-Object { $_.FullName.Length } -Descending |
            ForEach-Object {
                if (-not (Get-ChildItem -LiteralPath $_.FullName -Force)) {
                    Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue
                }
            }

        $manifestObj = Load-JsonFile (Join-Path $TargetDir "manifest.json")
        if ($manifestObj -and $manifestObj.version) {
            return [string]$manifestObj.version
        }
        return ""
    }
    finally {
        if (Test-Path -LiteralPath $tempZip) { Remove-Item -LiteralPath $tempZip -Force -ErrorAction SilentlyContinue }
        if (Test-Path -LiteralPath $stagingDir) { Remove-Item -LiteralPath $stagingDir -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

function Find-BrowserExe {
    param([string]$BrowserId)
    $candidates = @()
    if ($BrowserId -eq "chrome") {
        $candidates += @(
            "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
            "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
            "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe"
        )
    }
    elseif ($BrowserId -eq "yandex") {
        $candidates += @(
            "$env:LOCALAPPDATA\Yandex\YandexBrowser\Application\browser.exe",
            "${env:ProgramFiles(x86)}\Yandex\YandexBrowser\Application\browser.exe",
            "$env:ProgramFiles\Yandex\YandexBrowser\Application\browser.exe"
        )
    }
    elseif ($BrowserId -eq "edge") {
        $candidates += @(
            "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
            "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe"
        )
    }
    foreach ($c in $candidates) {
        if ($c -and (Test-Path -LiteralPath $c)) { return $c }
    }
    return $null
}

function Show-InstallGuide {
    param([string]$TargetDir)
    try { Set-Clipboard -Value $TargetDir } catch { }

    Write-Host ""
    Write-Host "=== Как добавить расширение в браузер (делается 1 раз) ===" -ForegroundColor Cyan
    Write-Host "Папка расширения (уже скопирована в буфер обмена):" -ForegroundColor Gray
    Write-Host "  $TargetDir" -ForegroundColor Yellow
    Write-Host ""
    Write-Host "1. Откройте страницу расширений в нужном браузере:"
    Write-Host "   - Google Chrome:   chrome://extensions/"
    Write-Host "   - Яндекс.Браузер:  browser://extensions/"
    Write-Host "   - Microsoft Edge:  edge://extensions/"
    Write-Host "2. Включите тумблер 'Режим разработчика' (в правом верхнем углу)."
    Write-Host "3. Нажмите 'Загрузить распакованное расширение'."
    Write-Host "4. Вставьте путь из буфера (Ctrl+V) и выберите папку."
    Write-Host "5. При обновлениях просто нажмите значок обновления (↻) на карточке расширения или перезапустите браузер."
    Write-Host ""

    if (-not $Silent) {
        Write-Host "Открыть страницу расширений сейчас? [1] Chrome  [2] Яндекс.Браузер  [3] Edge  [Enter] Пропустить"
        $choice = Read-Host "Выбор"
        $map = @{
            "1" = @{ Id = "chrome"; Url = "chrome://extensions/" }
            "2" = @{ Id = "yandex"; Url = "browser://extensions/" }
            "3" = @{ Id = "edge"; Url = "edge://extensions/" }
        }
        if ($map.ContainsKey($choice)) {
            $sel = $map[$choice]
            $exe = Find-BrowserExe $sel.Id
            if ($exe) {
                Start-Process -FilePath $exe -ArgumentList $sel.Url
                Write-Host "Открываю $($sel.Url)..." -ForegroundColor Green
            }
            else {
                try { Set-Clipboard -Value $sel.Url } catch { }
                Write-Host "Браузер не найден автоматически. Ссылка скопирована в буфер: $($sel.Url)" -ForegroundColor Yellow
            }
        }
    }
}

function Show-BalloonNotification {
    param([string]$Title, [string]$Message)
    try {
        Add-Type -AssemblyName System.Windows.Forms
        Add-Type -AssemblyName System.Drawing
        $ni = New-Object System.Windows.Forms.NotifyIcon
        $ni.Icon = [System.Drawing.SystemIcons]::Information
        $ni.Visible = $true
        $ni.ShowBalloonTip(6000, $Title, $Message, [System.Windows.Forms.ToolTipIcon]::Info)
        Start-Sleep -Seconds 6
        $ni.Dispose()
    }
    catch {
    }
}

function Register-AutoUpdateTask {
    param($Effective)
    Ensure-Directory $AppDataDir
    $workerPath = Join-Path $AppDataDir "update-worker.ps1"
    $selfUrl = "https://raw.githubusercontent.com/GodAzrail/Tariff-Tools-Suite-Installer/main/install.ps1"

    $scriptSourcePath = $null
    if ($PSCommandPath) { $scriptSourcePath = $PSCommandPath }
    elseif ($MyInvocation.MyCommand.Path) { $scriptSourcePath = $MyInvocation.MyCommand.Path }

    if ($scriptSourcePath -and (Test-Path -LiteralPath $scriptSourcePath)) {
        Copy-Item -LiteralPath $scriptSourcePath -Destination $workerPath -Force
    }
    else {
        Invoke-WebRequest -Uri $selfUrl -OutFile $workerPath -UseBasicParsing -TimeoutSec 20
    }

    $mins = [Math]::Max(1, [int]$IntervalMinutes)
    $tr = "powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$workerPath`" -Action Update -Silent -NotifyOnUpdate"
    & schtasks.exe /Create /F /TN $TaskName /SC MINUTE /MO $mins /TR $tr | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw "Не удалось создать задачу в Планировщике заданий (код $LASTEXITCODE)."
    }
    Write-Host "Задача автообновления '$TaskName' создана (проверка каждые $mins мин, без прав админа)." -ForegroundColor Green
}

function Unregister-AutoUpdateTask {
    & schtasks.exe /Delete /F /TN $TaskName 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) {
        Write-Host "Задача автообновления '$TaskName' удалена." -ForegroundColor Green
    }
    else {
        Write-Host "Задача '$TaskName' не найдена." -ForegroundColor Yellow
    }
}

function Invoke-Main {
    if (-not [string]::IsNullOrWhiteSpace($env:TTS_ACTION)) { $script:Action = $env:TTS_ACTION }
    if (-not [string]::IsNullOrWhiteSpace($env:TTS_INTERVAL)) { $script:IntervalMinutes = [int]$env:TTS_INTERVAL }
    if ($env:TTS_FORCE -eq "1" -or $env:TTS_FORCE -eq "true") { $script:Force = $true }
    if ($env:TTS_SILENT -eq "1" -or $env:TTS_SILENT -eq "true") { $script:Silent = $true }

    if ($Action -eq "UnregisterTask") {
        Unregister-AutoUpdateTask
        return
    }

    $effective = Resolve-EffectiveConfig
    $cfg = $effective.Config
    $targetDir = $effective.TargetDir

    if ($Action -eq "Guide") {
        Show-InstallGuide -TargetDir $targetDir
        return
    }

    Save-JsonFile -Path $UserConfigPath -Object $cfg

    if ($Action -eq "RegisterTask") {
        Register-AutoUpdateTask -Effective $effective
        $Action = "Install"
    }

    $state = Load-JsonFile $StatePath
    if (-not $state) {
        $state = [pscustomobject]@{
            lastSha = ""
            version = ""
            lastCheckUtc = ""
            lastUpdateUtc = ""
        }
    }

    $hasManifest = Test-Path -LiteralPath (Join-Path $targetDir "manifest.json")
    $remoteSha = Get-RemoteCommitSha -RepoName $cfg.repo -BranchName $cfg.branch -AuthToken $cfg.githubToken
    $shortSha = $remoteSha.Substring(0, 7)

    if ($Action -eq "Check") {
        $state.lastCheckUtc = [DateTime]::UtcNow.ToString("o")
        Save-JsonFile -Path $StatePath -Object $state
        if ($hasManifest -and ($state.lastSha -eq $remoteSha)) {
            Write-Host "Актуально: v$($state.version) ($shortSha)" -ForegroundColor Green
        }
        else {
            Write-Host "Доступно обновление: коммит $shortSha (локальный: $($state.lastSha))" -ForegroundColor Yellow
        }
        return
    }

    $needSync = $Force -or (-not $hasManifest) -or ($state.lastSha -ne $remoteSha)
    if (-not $needSync) {
        $state.lastCheckUtc = [DateTime]::UtcNow.ToString("o")
        Save-JsonFile -Path $StatePath -Object $state
        if (-not $Silent) {
            Write-Host "Уже установлена актуальная версия v$($state.version) ($shortSha) в $targetDir" -ForegroundColor Green
            if ($Action -eq "Install") {
                Show-InstallGuide -TargetDir $targetDir
            }
        }
        return
    }

    if (-not $Silent) {
        Write-Host "Скачивание $($cfg.repo)@$($cfg.branch) ($shortSha)..." -ForegroundColor Cyan
    }

    $newVersion = Download-And-Sync -RepoName $cfg.repo -BranchName $cfg.branch -AuthToken $cfg.githubToken -TargetDir $targetDir

    $nowUtc = [DateTime]::UtcNow.ToString("o")
    $state = [ordered]@{
        lastSha = $remoteSha
        version = $newVersion
        lastCheckUtc = $nowUtc
        lastUpdateUtc = $nowUtc
    }
    Save-JsonFile -Path $StatePath -Object $state

    if (-not $Silent) {
        Write-Host "Готово: версия v$newVersion ($shortSha) установлена в $targetDir" -ForegroundColor Green
        if (-not $hasManifest -or $Action -eq "Install") {
            Show-InstallGuide -TargetDir $targetDir
        }
        else {
            Write-Host "Чтобы изменения вступили в силу, нажмите значок обновления (↻) на карточке расширения или перезапустите браузер." -ForegroundColor Gray
        }
    }
    elseif ($NotifyOnUpdate) {
        Show-BalloonNotification -Title "Tariff Tools Suite обновлён" -Message "Установлена версия v$newVersion ($shortSha). Нажмите ↻ на карточке расширения или перезапустите браузер."
    }
}

Invoke-Main
