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

$script:MsgB64 = @{
    "prompt_repo" = "0JLQstC10LTQuNGC0LUgR2l0SHViLdGA0LXQv9C+0LfQuNGC0L7RgNC40LkgKNC90LDQv9GA0LjQvNC10YAsIHVzZXJuYW1lL1RhcmlmZi1Ub29scy1TdWl0ZSDQuNC70LggVVJMKQ=="
    "err_bad_repo" = "0KPQutCw0LfQsNC9INC90LXQutC+0YDRgNC10LrRgtC90YvQuSBHaXRIdWIt0YDQtdC/0L7Qt9C40YLQvtGA0LjQuS4="
    "err_no_repo" = "R2l0SHViLdGA0LXQv9C+0LfQuNGC0L7RgNC40Lkg0L3QtSDQt9Cw0LTQsNC9LiDQn9C10YDQtdC00LDQudGC0LUgLVJlcG8gJ293bmVyL3JlcG8nINC40LvQuCAkZW52OlRUU19SRVBPLg=="
    "err_no_sha" = "0J3QtSDRg9C00LDQu9C+0YHRjCDQv9C+0LvRg9GH0LjRgtGMIFNIQSDQv9C+0YHQu9C10LTQvdC10LPQviDQutC+0LzQvNC40YLQsCDQstC10YLQutC4ICd7MH0nLg=="
    "err_zip_manifest" = "0JIg0LDRgNGF0LjQstC1INGA0LXQv9C+0LfQuNGC0L7RgNC40Y8g0L3QtSDQvdCw0LnQtNC10L0gbWFuaWZlc3QuanNvbi4="
    "err_unpack_manifest" = "0J/QvtGB0LvQtSDRgNCw0YHQv9Cw0LrQvtCy0LrQuCDQvdC1INC90LDQudC00LXQvSBtYW5pZmVzdC5qc29uLg=="
    "guide_title" = "PT09INCa0LDQuiDQtNC+0LHQsNCy0LjRgtGMINGA0LDRgdGI0LjRgNC10L3QuNC1INCyINCx0YDQsNGD0LfQtdGAICjQtNC10LvQsNC10YLRgdGPIDEg0YDQsNC3KSA9PT0="
    "guide_path" = "0J/QsNC/0LrQsCDRgNCw0YHRiNC40YDQtdC90LjRjyAo0YPQttC1INGB0LrQvtC/0LjRgNC+0LLQsNC90LAg0LIg0LHRg9GE0LXRgCDQvtCx0LzQtdC90LApOg=="
    "guide_s1" = "MS4g0J7RgtC60YDQvtC50YLQtSDRgdGC0YDQsNC90LjRhtGDINGA0LDRgdGI0LjRgNC10L3QuNC5INCyINC90YPQttC90L7QvCDQsdGA0LDRg9C30LXRgNC1Og=="
    "guide_yandex" = "ICAgLSDQr9C90LTQtdC60YEu0JHRgNCw0YPQt9C10YA6ICBicm93c2VyOi8vZXh0ZW5zaW9ucy8="
    "guide_s2" = "Mi4g0JLQutC70Y7Rh9C40YLQtSDRgtGD0LzQsdC70LXRgCAn0KDQtdC20LjQvCDRgNCw0LfRgNCw0LHQvtGC0YfQuNC60LAnICjQsiDQv9GA0LDQstC+0Lwg0LLQtdGA0YXQvdC10Lwg0YPQs9C70YMpLg=="
    "guide_s3" = "My4g0J3QsNC20LzQuNGC0LUgJ9CX0LDQs9GA0YPQt9C40YLRjCDRgNCw0YHQv9Cw0LrQvtCy0LDQvdC90L7QtSDRgNCw0YHRiNC40YDQtdC90LjQtScu"
    "guide_s4" = "NC4g0JLRgdGC0LDQstGM0YLQtSDQv9GD0YLRjCDQuNC3INCx0YPRhNC10YDQsCAoQ3RybCtWKSDQuCDQstGL0LHQtdGA0LjRgtC1INC/0LDQv9C60YMu"
    "guide_s5" = "NS4g0J/RgNC4INC+0LHQvdC+0LLQu9C10L3QuNGP0YUg0L/RgNC+0YHRgtC+INC90LDQttC80LjRgtC1INC60L3QvtC/0LrRgyDQntCx0L3QvtCy0LjRgtGMINC90LAg0LrQsNGA0YLQvtGH0LrQtSDRgNCw0YHRiNC40YDQtdC90LjRjyDQuNC70Lgg0L/QtdGA0LXQt9Cw0L/Rg9GB0YLQuNGC0LUg0LHRgNCw0YPQt9C10YAu"
    "guide_open" = "0J7RgtC60YDRi9GC0Ywg0YHRgtGA0LDQvdC40YbRgyDRgNCw0YHRiNC40YDQtdC90LjQuSDRgdC10LnRh9Cw0YE/IFsxXSBDaHJvbWUgIFsyXSDQr9C90LTQtdC60YEu0JHRgNCw0YPQt9C10YAgIFszXSBFZGdlICBbRW50ZXJdINCf0YDQvtC/0YPRgdGC0LjRgtGM"
    "prompt_choice" = "0JLRi9Cx0L7RgA=="
    "opening_url" = "0J7RgtC60YDRi9Cy0LDRjiB7MH0uLi4="
    "browser_not_found" = "0JHRgNCw0YPQt9C10YAg0L3QtSDQvdCw0LnQtNC10L0g0LDQstGC0L7QvNCw0YLQuNGH0LXRgdC60LguINCh0YHRi9C70LrQsCDRgdC60L7Qv9C40YDQvtCy0LDQvdCwINCyINCx0YPRhNC10YA6IHswfQ=="
    "err_task_create" = "0J3QtSDRg9C00LDQu9C+0YHRjCDRgdC+0LfQtNCw0YLRjCDQt9Cw0LTQsNGH0YMg0LIg0J/Qu9Cw0L3QuNGA0L7QstGJ0LjQutC1INC30LDQtNCw0L3QuNC5ICjQutC+0LQgezB9KS4="
    "task_created" = "0JfQsNC00LDRh9CwINCw0LLRgtC+0L7QsdC90L7QstC70LXQvdC40Y8gJ3swfScg0YHQvtC30LTQsNC90LAgKNC/0YDQvtCy0LXRgNC60LAg0LrQsNC20LTRi9C1IHsxfSDQvNC40L0sINCx0LXQtyDQv9GA0LDQsiDQsNC00LzQuNC90LApLg=="
    "task_deleted" = "0JfQsNC00LDRh9CwINCw0LLRgtC+0L7QsdC90L7QstC70LXQvdC40Y8gJ3swfScg0YPQtNCw0LvQtdC90LAu"
    "task_not_found" = "0JfQsNC00LDRh9CwICd7MH0nINC90LUg0L3QsNC50LTQtdC90LAu"
    "status_ok" = "0JDQutGC0YPQsNC70YzQvdC+OiB2ezB9ICh7MX0p"
    "status_update" = "0JTQvtGB0YLRg9C/0L3QviDQvtCx0L3QvtCy0LvQtdC90LjQtTog0LrQvtC80LzQuNGCIHswfSAo0LvQvtC60LDQu9GM0L3Ri9C5OiB7MX0p"
    "already_latest" = "0KPQttC1INGD0YHRgtCw0L3QvtCy0LvQtdC90LAg0LDQutGC0YPQsNC70YzQvdCw0Y8g0LLQtdGA0YHQuNGPIHZ7MH0gKHsxfSkg0LIgezJ9"
    "downloading" = "0KHQutCw0YfQuNCy0LDQvdC40LUgezB9QHsxfSAoezJ9KS4uLg=="
    "done_installed" = "0JPQvtGC0L7QstC+OiDQstC10YDRgdC40Y8gdnswfSAoezF9KSDRg9GB0YLQsNC90L7QstC70LXQvdCwINCyIHsyfQ=="
    "hint_reload" = "0KfRgtC+0LHRiyDQuNC30LzQtdC90LXQvdC40Y8g0LLRgdGC0YPQv9C40LvQuCDQsiDRgdC40LvRgywg0L3QsNC20LzQuNGC0LUg0LrQvdC+0L/QutGDINCe0LHQvdC+0LLQuNGC0Ywg0L3QsCDQutCw0YDRgtC+0YfQutC1INGA0LDRgdGI0LjRgNC10L3QuNGPINC40LvQuCDQv9C10YDQtdC30LDQv9GD0YHRgtC40YLQtSDQsdGA0LDRg9C30LXRgC4="
    "balloon_title" = "VGFyaWZmIFRvb2xzIFN1aXRlINC+0LHQvdC+0LLQu9GR0L0="
    "balloon_msg" = "0KPRgdGC0LDQvdC+0LLQu9C10L3QsCDQstC10YDRgdC40Y8gdnswfSAoezF9KS4g0J3QsNC20LzQuNGC0LUg0J7QsdC90L7QstC40YLRjCDQvdCwINC60LDRgNGC0L7Rh9C60LUg0YDQsNGB0YjQuNGA0LXQvdC40Y8g0LjQu9C4INC/0LXRgNC10LfQsNC/0YPRgdGC0LjRgtC1INCx0YDQsNGD0LfQtdGALg=="
}

function Get-Msg {
    param([string]$Key)
    $b64 = $script:MsgB64[$Key]
    if (-not $b64) { return $Key }
    return [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($b64))
}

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
        $inputRepo = Read-Host (Get-Msg "prompt_repo")
        $normInput = Normalize-Repo $inputRepo
        if (-not (Test-RepoConfigured $normInput)) {
            throw (Get-Msg "err_bad_repo")
        }
        $cfg.repo = $normInput
    }

    if (-not (Test-RepoConfigured $cfg.repo)) {
        throw (Get-Msg "err_no_repo")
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
    throw ((Get-Msg "err_no_sha") -f $BranchName)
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
                throw (Get-Msg "err_zip_manifest")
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
            throw (Get-Msg "err_unpack_manifest")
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
    Write-Host (Get-Msg "guide_title") -ForegroundColor Cyan
    Write-Host (Get-Msg "guide_path") -ForegroundColor Gray
    Write-Host "  $TargetDir" -ForegroundColor Yellow
    Write-Host ""
    Write-Host (Get-Msg "guide_s1")
    Write-Host "   - Google Chrome:   chrome://extensions/"
    Write-Host (Get-Msg "guide_yandex")
    Write-Host "   - Microsoft Edge:  edge://extensions/"
    Write-Host (Get-Msg "guide_s2")
    Write-Host (Get-Msg "guide_s3")
    Write-Host (Get-Msg "guide_s4")
    Write-Host (Get-Msg "guide_s5")
    Write-Host ""

    if (-not $Silent) {
        Write-Host (Get-Msg "guide_open")
        $choice = Read-Host (Get-Msg "prompt_choice")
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
                Write-Host ((Get-Msg "opening_url") -f $sel.Url) -ForegroundColor Green
            }
            else {
                try { Set-Clipboard -Value $sel.Url } catch { }
                Write-Host ((Get-Msg "browser_not_found") -f $sel.Url) -ForegroundColor Yellow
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
        throw ((Get-Msg "err_task_create") -f $LASTEXITCODE)
    }
    Write-Host ((Get-Msg "task_created") -f $TaskName, $mins) -ForegroundColor Green
}

function Unregister-AutoUpdateTask {
    & schtasks.exe /Delete /F /TN $TaskName 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) {
        Write-Host ((Get-Msg "task_deleted") -f $TaskName) -ForegroundColor Green
    }
    else {
        Write-Host ((Get-Msg "task_not_found") -f $TaskName) -ForegroundColor Yellow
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
            Write-Host ((Get-Msg "status_ok") -f $state.version, $shortSha) -ForegroundColor Green
        }
        else {
            Write-Host ((Get-Msg "status_update") -f $shortSha, $state.lastSha) -ForegroundColor Yellow
        }
        return
    }

    $needSync = $Force -or (-not $hasManifest) -or ($state.lastSha -ne $remoteSha)
    if (-not $needSync) {
        $state.lastCheckUtc = [DateTime]::UtcNow.ToString("o")
        Save-JsonFile -Path $StatePath -Object $state
        if (-not $Silent) {
            Write-Host ((Get-Msg "already_latest") -f $state.version, $shortSha, $targetDir) -ForegroundColor Green
            if ($Action -eq "Install") {
                Show-InstallGuide -TargetDir $targetDir
            }
        }
        return
    }

    if (-not $Silent) {
        Write-Host ((Get-Msg "downloading") -f $cfg.repo, $cfg.branch, $shortSha) -ForegroundColor Cyan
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
        Write-Host ((Get-Msg "done_installed") -f $newVersion, $shortSha, $targetDir) -ForegroundColor Green
        if (-not $hasManifest -or $Action -eq "Install") {
            Show-InstallGuide -TargetDir $targetDir
        }
        else {
            Write-Host (Get-Msg "hint_reload") -ForegroundColor Gray
        }
    }
    elseif ($NotifyOnUpdate) {
        Show-BalloonNotification -Title (Get-Msg "balloon_title") -Message ((Get-Msg "balloon_msg") -f $newVersion, $shortSha)
    }
}

Invoke-Main
