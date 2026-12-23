param(
    [string]$DefaultRepo = "",
    [string]$DefaultBranch = "",
    [string]$OutputExe = ""
)

$ErrorActionPreference = "Stop"
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$csFile = Join-Path $scriptDir "TariffToolsUpdater.cs"
$icoFile = Join-Path $scriptDir "app.ico"

if ([string]::IsNullOrWhiteSpace($OutputExe)) {
    $OutputExe = Join-Path $scriptDir "TariffToolsUpdater.exe"
}

$cscCandidates = @(
    "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe",
    "$env:WINDIR\Microsoft.NET\Framework\v4.0.30319\csc.exe"
)
$csc = $cscCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $csc) {
    throw "Не найден компилятор csc.exe (.NET Framework 4.x)."
}

$fxDir = Split-Path -Parent $csc
$sourceToCompile = $csFile
$tempSource = $null

try {
    if (-not [string]::IsNullOrWhiteSpace($DefaultRepo) -or -not [string]::IsNullOrWhiteSpace($DefaultBranch)) {
        $content = Get-Content -Path $csFile -Raw -Encoding UTF8
        if (-not [string]::IsNullOrWhiteSpace($DefaultRepo)) {
            $safeRepo = $DefaultRepo.Replace('"', '\"')
            $content = $content -replace 'public const string DefaultRepo = "[^"]*";', "public const string DefaultRepo = `"$safeRepo`";"
        }
        if (-not [string]::IsNullOrWhiteSpace($DefaultBranch)) {
            $safeBranch = $DefaultBranch.Replace('"', '\"')
            $content = $content -replace 'public const string DefaultBranch = "[^"]*";', "public const string DefaultBranch = `"$safeBranch`";"
        }
        $tempSource = Join-Path $env:TEMP ("TariffToolsUpdater_" + [Guid]::NewGuid().ToString("N") + ".cs")
        [System.IO.File]::WriteAllText($tempSource, $content, [System.Text.Encoding]::UTF8)
        $sourceToCompile = $tempSource
    }

    $argsList = @(
        "/nologo",
        "/target:winexe",
        "/optimize+",
        "/utf8output",
        "/out:$OutputExe"
    )
    if (Test-Path $icoFile) {
        $argsList += "/win32icon:$icoFile"
    }
    $argsList += @(
        "/r:$fxDir\System.dll",
        "/r:$fxDir\System.Drawing.dll",
        "/r:$fxDir\System.Windows.Forms.dll",
        "/r:$fxDir\System.IO.Compression.dll",
        "/r:$fxDir\System.IO.Compression.FileSystem.dll",
        "/r:$fxDir\System.Web.Extensions.dll",
        $sourceToCompile
    )

    & $csc @argsList
    if ($LASTEXITCODE -ne 0) {
        throw "Ошибка компиляции csc.exe (код $LASTEXITCODE)."
    }

    $item = Get-Item $OutputExe
    Write-Host "Сборка успешна: $($item.FullName) ($($item.Length) байт)"
}
finally {
    if ($tempSource -and (Test-Path $tempSource)) {
        Remove-Item $tempSource -Force -ErrorAction SilentlyContinue
    }
}
