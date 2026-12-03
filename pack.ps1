param(
    [string]$Mod = "all",
    [switch]$All,
    [string]$OutDir = "",
    [Parameter(ValueFromRemainingArguments = $true)]$Rest
)

$ErrorActionPreference = "Stop"

# -All is the documented shorthand for every mod. Unmatched arguments are
# rejected explicitly: PowerShell in -File mode drops unknown -Name tokens
# silently, so a typo like -Al would otherwise fall back to the default
# ($Mod = "all") and look like it worked.
if ($All) { $Mod = "all" }
$extra = @($Rest | Where-Object { $null -ne $_ })
if ($extra.Count -gt 0) {
    throw "Unexpected argument(s): $($extra -join ' '). Usage: pack.ps1 [-Mod <slug> | -All] [-OutDir <dir>]"
}

# The mod list, folder names, artifact names and extension sets live in
# mods.psd1 so pack.ps1 and .check/check.ps1 cannot drift apart.
function Assert-ModManifest {
    param([hashtable]$Cfg, [string]$RepoRoot)

    foreach ($key in @("Mods", "PackExtensions", "PackIgnoreExtensions", "CheckExtensions", "PackExcludedDirs", "VersionLinePattern")) {
        if (-not $Cfg.ContainsKey($key)) { throw "mods.psd1: missing $key" }
    }

    $mods = @($Cfg.Mods)
    if ($mods.Count -eq 0) { throw "mods.psd1: Mods is empty" }

    foreach ($setName in @("PackExtensions", "PackIgnoreExtensions", "CheckExtensions")) {
        $vals = @($Cfg[$setName])
        if ($vals.Count -eq 0) { throw "mods.psd1: $setName is empty" }
        foreach ($v in $vals) {
            if ([string]$v -notmatch '^\.[A-Za-z0-9]+$') {
                throw "mods.psd1: $setName entry must look like '.gd': '$v'"
            }
        }
        $dupes = @($vals | Group-Object | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name })
        if ($dupes.Count -gt 0) { throw "mods.psd1: duplicate $setName entry: $($dupes -join ', ')" }
    }

    $pack = @($Cfg.PackExtensions | ForEach-Object { ([string]$_).ToLowerInvariant() })
    $ignore = @($Cfg.PackIgnoreExtensions | ForEach-Object { ([string]$_).ToLowerInvariant() })
    $overlap = @($pack | Where-Object { $_ -in $ignore })
    if ($overlap.Count -gt 0) {
        throw "mods.psd1: extension in both PackExtensions and PackIgnoreExtensions: $($overlap -join ', ')"
    }

    foreach ($d in @($Cfg.PackExcludedDirs)) {
        $s = [string]$d
        if ([string]::IsNullOrWhiteSpace($s) -or $s.Trim() -ne $s -or
            $s -match '^([A-Za-z]:|[\\/])' -or $s -match '[\\/]$' -or
            $s -match '(^|[\\/])\.\.([\\/]|$)') {
            throw "mods.psd1: PackExcludedDirs entry must be a relative path without '..' or edge slashes: '$s'"
        }
    }

    foreach ($m in $mods) {
        foreach ($key in @("Slug", "Folder", "Artifact")) {
            if (-not $m.ContainsKey($key) -or [string]::IsNullOrWhiteSpace([string]$m[$key])) {
                throw "mods.psd1: every mod needs a non-empty $key"
            }
        }
        if ([string]$m.Slug -notmatch '^[a-z0-9][a-z0-9-]*$') {
            throw "mods.psd1: Slug must be lowercase letters, digits and dashes: '$($m.Slug)'"
        }
        if ([string]$m.Artifact -notmatch '(?i)^[^\\/]+\.vmz$') {
            throw "mods.psd1: Artifact must be a file name ending in .vmz: $($m.Artifact)"
        }
        if ($m.ContainsKey("VersionFile") -and $m.VersionFile -isnot [bool]) {
            throw "mods.psd1: VersionFile must be `$true or `$false: $($m.Slug)"
        }
        foreach ($key in @("Folder", "Dir")) {
            if (-not $m.ContainsKey($key)) { continue }
            $s = [string]$m[$key]
            if ([string]::IsNullOrWhiteSpace($s) -or $s -match '[\\/]' -or $s -eq '.' -or $s -eq '..') {
                throw "mods.psd1: $key must be a single folder name: '$s'"
            }
        }

        $dir = if ($m.Dir) { [string]$m.Dir } else { [string]$m.Slug }
        $root = Join-Path $RepoRoot "mods\$dir"
        $modTxt = Join-Path $root "mod.txt"
        if (-not (Test-Path -LiteralPath $modTxt -PathType Leaf)) {
            throw "Mod folder not found or missing mod.txt: $root"
        }
        $inner = Join-Path $root "mods\$($m.Folder)"
        if (-not (Test-Path -LiteralPath $inner -PathType Container)) {
            throw "Mod sources not found: $inner"
        }

        $modText = [System.IO.File]::ReadAllText($modTxt, [System.Text.Encoding]::UTF8)
        $idMatch = [regex]::Match($modText, '(?m)^id="(?<id>[a-z0-9][a-z0-9-]*)"\r?$')
        if (-not $idMatch.Success -or $idMatch.Groups["id"].Value -ne [string]$m.Slug) {
            throw "mod.txt id must be '$($m.Slug)': $modTxt"
        }
    }

    foreach ($key in @("Slug", "Folder", "Artifact")) {
        $vals = @($mods | ForEach-Object { ([string]$_[$key]).ToLowerInvariant() })
        $dupes = @($vals | Group-Object | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name })
        if ($dupes.Count -gt 0) { throw "mods.psd1: duplicate ${key}: $($dupes -join ', ')" }
    }

    $dirs = @($mods | ForEach-Object { if ($_.Dir) { [string]$_.Dir } else { [string]$_.Slug } })
    $dirDupes = @($dirs | Group-Object | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name })
    if ($dirDupes.Count -gt 0) { throw "mods.psd1: duplicate mod folder: $($dirDupes -join ', ')" }

    $registered = @($dirs)
    $actual = @(Get-ChildItem -LiteralPath (Join-Path $RepoRoot "mods") -Directory | Where-Object {
        Test-Path -LiteralPath (Join-Path $_.FullName "mod.txt") -PathType Leaf
    } | ForEach-Object { $_.Name })
    $unknown = @($actual | Where-Object { $_ -notin $registered })
    if ($unknown.Count -gt 0) {
        throw "Mod folder(s) not registered in mods.psd1: $($unknown -join ', ')"
    }
}

function Get-ModVersion {
    param([string]$Text, [string]$Path, [string]$Pattern)
    $found = [regex]::Matches($Text, "(?m)" + $Pattern)
    if ($found.Count -ne 1) {
        throw "mod.txt must contain exactly one canonical line 'version=`"x.y.z`"': $Path"
    }
    return $found[0].Groups["version"].Value
}

function Assert-VersionSurface {
    param([hashtable]$Mod, [string]$Src, [string]$Ver, [string]$RootReadme)

    $readme = Join-Path $Src "README.md"
    if (-not (Test-Path -LiteralPath $readme -PathType Leaf)) { throw "README.md not found: $readme" }
    $rd = [System.IO.File]::ReadAllText($readme, [System.Text.Encoding]::UTF8)
    if ([regex]::Matches($rd, '(?m)^\*\*Version:\*\*\s*\S+').Count -ne 1) {
        throw "README.md must contain exactly one '**Version:**' line: $readme"
    }

    $changelog = Join-Path $Src "CHANGELOG.md"
    if (-not (Test-Path -LiteralPath $changelog -PathType Leaf)) { throw "CHANGELOG.md not found: $changelog" }
    $cl = [System.IO.File]::ReadAllText($changelog, [System.Text.Encoding]::UTF8)
    $top = [regex]::Match($cl, '(?m)^## \[(?<v>[^\]]+)\] - (?<d>\d{4}-\d{2}-\d{2})\r?$')
    if (-not $top.Success) {
        throw "CHANGELOG.md has no '## [x.y.z] - YYYY-MM-DD' heading: $changelog"
    }
    if ($top.Groups["v"].Value -ne $Ver) {
        throw "CHANGELOG.md top version $($top.Groups['v'].Value) does not match mod.txt ${Ver}: $changelog"
    }

    if (-not (Test-Path -LiteralPath $RootReadme -PathType Leaf)) { throw "Root README.md not found: $RootReadme" }
    $root = [System.IO.File]::ReadAllText($RootReadme, [System.Text.Encoding]::UTF8)
    $rowPattern = '(?m)^\|\s*[^|\r\n]*\(`' + [regex]::Escape([string]$Mod.Slug) + '`\)[^|\r\n]*\|[^|\r\n]*\|\s*(?<ver>[^|\s]+)\s*\|'
    $row = [regex]::Match($root, $rowPattern)
    if (-not $row.Success) { throw "Root README.md has no version row for '$($Mod.Slug)': $RootReadme" }
    if ($row.Groups["ver"].Value -ne $Ver) {
        throw "Root README.md version $($row.Groups['ver'].Value) does not match mod.txt $Ver for '$($Mod.Slug)'"
    }

    $verFile = Join-Path $Src "mods\$($Mod.Folder)\version.txt"
    if ($Mod.VersionFile) {
        $inner = Split-Path -Parent $verFile
        if (-not (Test-Path -LiteralPath $inner -PathType Container)) { throw "Mod sources not found: $inner" }
    } elseif (Test-Path -LiteralPath $verFile -PathType Leaf) {
        throw "version.txt exists for a mod without VersionFile: $verFile"
    }
}

$manifestPath = Join-Path $PSScriptRoot "mods.psd1"
if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
    throw "Manifest not found: $manifestPath"
}
$cfg = Import-PowerShellDataFile -LiteralPath $manifestPath
Assert-ModManifest -Cfg $cfg -RepoRoot $PSScriptRoot
$mods = @($cfg.Mods)

if (-not $OutDir) { $OutDir = Join-Path $PSScriptRoot "dist" }
if (-not (Test-Path -LiteralPath $OutDir -PathType Container)) {
    New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
}

if ($Mod -eq "all") {
    $selected = $mods
} else {
    $selected = @($mods | Where-Object { $_.Slug -eq $Mod })
    if ($selected.Count -eq 0) {
        throw "Unknown mod: $Mod. Known: $(($mods | ForEach-Object { $_.Slug }) -join ', ')"
    }
}

Add-Type -AssemblyName "System.IO.Compression"
Add-Type -AssemblyName "System.IO.Compression.FileSystem"
$utf8 = New-Object System.Text.UTF8Encoding($false)

$rootReadme = Join-Path $PSScriptRoot "README.md"
$plan = @()
foreach ($m in $selected) {
    $dir = if ($m.Dir) { $m.Dir } else { $m.Slug }
    $src = Join-Path $PSScriptRoot "mods\$dir"
    $modTxt = Join-Path $src "mod.txt"
    $modText = [System.IO.File]::ReadAllText($modTxt, [System.Text.Encoding]::UTF8)
    $ver = Get-ModVersion -Text $modText -Path $modTxt -Pattern $cfg.VersionLinePattern
    Assert-VersionSurface -Mod $m -Src $src -Ver $ver -RootReadme $rootReadme
    $plan += [pscustomobject]@{ Mod = $m; Src = $src; Ver = $ver }
}

foreach ($p in $plan) {
    $m = $p.Mod
    $src = $p.Src
    $ver = $p.Ver

    Write-Host "=== $($m.Slug) ==="
    Write-Host "Version in mod.txt: $ver"
    if ($m.VersionFile) {
        $verFile = Join-Path $src "mods\$($m.Folder)\version.txt"
        [System.IO.File]::WriteAllText($verFile, $ver + "`n", $utf8)
        $expected = $utf8.GetBytes($ver + "`n")
        $written = [System.IO.File]::ReadAllBytes($verFile)
        if ([System.Convert]::ToBase64String($written) -ne [System.Convert]::ToBase64String($expected)) {
            throw "version.txt write verification failed: $verFile"
        }
        Write-Host "  + mods/$($m.Folder)/version.txt ($ver)"
    }

    $readme = Join-Path $src "README.md"
    $rd = [System.IO.File]::ReadAllText($readme, [System.Text.Encoding]::UTF8)
    $rd2 = ([regex]'(?m)^(\*\*Version:\*\*\s*)\S+').Replace($rd, ('${1}' + $ver))
    if ($rd2 -ne $rd) {
        [System.IO.File]::WriteAllText($readme, $rd2, $utf8)
        Write-Host "README version synced to $ver"
    }
    $check = [regex]::Match(
        [System.IO.File]::ReadAllText($readme, [System.Text.Encoding]::UTF8),
        '(?m)^\*\*Version:\*\*\s*(?<v>\S+)'
    )
    if (-not $check.Success -or $check.Groups["v"].Value -ne $ver) {
        throw "README version sync verification failed: $readme"
    }

    $packExtensions = @($cfg.PackExtensions | ForEach-Object { ([string]$_).ToLowerInvariant() })
    $ignoreExtensions = @($cfg.PackIgnoreExtensions | ForEach-Object { ([string]$_).ToLowerInvariant() })
    $excludedDirs = @($cfg.PackExcludedDirs)
    $excludedPattern = if ($excludedDirs.Count -gt 0) {
        "^(?:" + ((@($excludedDirs | ForEach-Object { [regex]::Escape([string]$_) })) -join "|") + ")/"
    } else { $null }

    $entries = New-Object System.Collections.Generic.List[string]
    $unexpected = New-Object System.Collections.Generic.List[string]
    foreach ($file in Get-ChildItem -LiteralPath $src -Recurse -File) {
        $rel = $file.FullName.Substring($src.Length).TrimStart([char[]]"\/") -replace "\\", "/"
        if ($excludedPattern -and $rel -match $excludedPattern) { continue }
        $ext = $file.Extension.ToLowerInvariant()
        if ($file.Name -in @("mod.txt", "version.txt") -or $ext -in $packExtensions) {
            $entries.Add($rel)
        }
        elseif ($ext -notin $ignoreExtensions) {
            $unexpected.Add($rel)
        }
    }
    if ($unexpected.Count -gt 0) {
        throw ("Unsupported file(s) in {0}:`n  {1}`nAdd the extension to mods.psd1 PackExtensions or move the file out of the mod." -f $src, ($unexpected -join "`n  "))
    }
    $entries = @($entries | Sort-Object)

    if ($entries.Count -eq 0) {
        throw "Nothing to pack in $src"
    }

    $outFile = Join-Path $OutDir $m.Artifact
    # Write beside the artifact so the final move stays on one volume and a
    # failed build never leaves a half-written .vmz behind.
    $tmpZip = Join-Path $OutDir ("." + [System.IO.Path]::GetFileNameWithoutExtension($m.Artifact) + "." + [guid]::NewGuid().ToString("N") + ".tmp")
    try {
        $stream = [System.IO.File]::Create($tmpZip)
        $zip = New-Object System.IO.Compression.ZipArchive($stream, [System.IO.Compression.ZipArchiveMode]::Create)
        try {
            foreach ($en in $entries) {
                $srcPath = Join-Path $src ($en -replace "/", "\")
                Write-Host "  + $en"
                if ($en -like "*.gd") {
                    # Shipped GDScript is stripped of whole-line comments, blank lines
                    # and CR: pure weight saving (about 40%), no code change. The
                    # readable sources under mods\<slug>\ stay untouched.
                    $lines = [System.IO.File]::ReadAllText($srcPath, [System.Text.Encoding]::UTF8) -split "\r?\n"
                    $kept = New-Object System.Collections.Generic.List[string]
                    foreach ($ln in $lines) {
                        $t = $ln.Trim()
                        if ($t -eq "" -or $t.StartsWith("#")) { continue }
                        $kept.Add($ln.TrimEnd())
                    }
                    $bytes = $utf8.GetBytes([string]::Join("`n", $kept) + "`n")
                    $entry = $zip.CreateEntry($en, [System.IO.Compression.CompressionLevel]::Optimal)
                    $es = $entry.Open()
                    $es.Write($bytes, 0, $bytes.Length)
                    $es.Dispose()
                }
                else {
                    [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $srcPath, $en, [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
                }
            }
        }
        finally {
            $zip.Dispose()
            $stream.Dispose()
        }

        if (Test-Path -LiteralPath $outFile) {
            Remove-Item -LiteralPath $outFile -Force
        }
        Move-Item -LiteralPath $tmpZip -Destination $outFile -Force
    }
    catch {
        if (Test-Path -LiteralPath $tmpZip) {
            Remove-Item -LiteralPath $tmpZip -Force -ErrorAction SilentlyContinue
        }
        throw
    }

    $sizeKb = [math]::Round((Get-Item -LiteralPath $outFile).Length / 1KB, 1)
    Write-Host ""
    Write-Host "Pack done: $outFile ($($entries.Count) entries, $sizeKb KB)"
    Write-Host ""
}
