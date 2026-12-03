param(
    [string]$Godot = ""
)

$ErrorActionPreference = "Stop"

$checkRoot = $PSScriptRoot
$repoRoot = Split-Path $checkRoot -Parent
$proj = Join-Path $checkRoot "project"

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

$manifestPath = Join-Path $repoRoot "mods.psd1"
if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
    throw "Manifest not found: $manifestPath"
}
$cfg = Import-PowerShellDataFile -LiteralPath $manifestPath
Assert-ModManifest -Cfg $cfg -RepoRoot $repoRoot
$mods = @($cfg.Mods)

foreach ($m in $mods) {
    $dir = if ($m.Dir) { $m.Dir } else { $m.Slug }
    $modTxt = Join-Path $repoRoot "mods\$dir\mod.txt"
    $modText = [System.IO.File]::ReadAllText($modTxt, [System.Text.Encoding]::UTF8)
    $found = [regex]::Matches($modText, "(?m)" + $cfg.VersionLinePattern)
    if ($found.Count -ne 1) {
        throw "mod.txt must contain exactly one canonical line 'version=`"x.y.z`"': $modTxt"
    }
}

$testsRoot = Join-Path $proj "tests"
if (-not (Test-Path -LiteralPath $testsRoot -PathType Container)) { throw "Tests folder not found: $testsRoot" }
$knownSlugs = @($mods | ForEach-Object { $_.Slug })
foreach ($td in Get-ChildItem -LiteralPath $testsRoot -Directory) {
    if ($td.Name -notin $knownSlugs) {
        throw "Test folder without a mod in mods.psd1: $($td.FullName)"
    }
}

if (-not $Godot) {
    $candidates = @(
        "Godot_v4.6.3-stable_win64_console.exe",
        "godot.exe",
        "godot4.exe"
    )
    $found = $null
    foreach ($c in $candidates) {
        $cmd = Get-Command $c -ErrorAction SilentlyContinue
        if ($cmd) { $found = $cmd.Source; break }
    }
    if (-not $found) {
        $found = Get-ChildItem -Path (Join-Path $repoRoot "tools") -Filter "*_console.exe" -Recurse -ErrorAction SilentlyContinue |
            Select-Object -First 1 -ExpandProperty FullName
    }
    if (-not $found) { throw "Godot binary not found. Pass -Godot <path to Godot_*_console.exe>" }
    $Godot = $found
}

if (-not (Test-Path -LiteralPath $Godot -PathType Leaf)) { throw "Godot binary not found: $Godot" }

Write-Host "Godot: $Godot"
& $Godot --headless --version

foreach ($m in $mods) {
    $dir = if ($m.Dir) { $m.Dir } else { $m.Slug }
    $src = Join-Path $repoRoot "mods\$dir\mods\$($m.Folder)"
    if (-not (Test-Path -LiteralPath $src -PathType Container)) { throw "Mod sources not found: $src" }
    $dst = Join-Path $proj "mods\$($m.Folder)"
    if (Test-Path -LiteralPath $dst) { Remove-Item -LiteralPath $dst -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $dst | Out-Null
    $checkExtensions = @($cfg.CheckExtensions | ForEach-Object { ([string]$_).ToLowerInvariant() })
    foreach ($file in Get-ChildItem -LiteralPath $src -Recurse -File) {
        if ($file.Extension.ToLowerInvariant() -notin $checkExtensions) { continue }
        $rel = $file.FullName.Substring($src.Length).TrimStart([char[]]"\/")
        $target = Join-Path $dst $rel
        $parent = Split-Path -Parent $target
        if (-not (Test-Path -LiteralPath $parent -PathType Container)) {
            New-Item -ItemType Directory -Force -Path $parent | Out-Null
        }
        Copy-Item -LiteralPath $file.FullName -Destination $target -Force
    }
}

# Wipe the whole .godot cache, not just the class cache. The editor cache holds
# already-compiled dependency data, so a script that was broken in a previous run
# could still verify "ok" against its stale compiled copy -- which is exactly how
# a typo'd constant slipped through and took VTKUI down with it. Force a
# clean recompile every run so the check reflects the sources on disk.
$godotCache = Join-Path $proj ".godot"
if (Test-Path -LiteralPath $godotCache) { Remove-Item -LiteralPath $godotCache -Recurse -Force }

$ErrorActionPreference = "Continue"
& $Godot --headless --path $proj --import 2>&1 | Out-Null

$fail = 0
$checked = 0
foreach ($m in $mods) {
    $dst = Join-Path $proj "mods\$($m.Folder)"
    $scripts = Get-ChildItem -LiteralPath $dst -Recurse -File -Filter "*.gd" | Sort-Object FullName
    foreach ($s in $scripts) {
        $rel = $s.FullName.Substring($dst.Length).TrimStart([char[]]"\/") -replace "\\", "/"
        $res = "res://mods/$($m.Folder)/$rel"
        $out = & $Godot --headless --path $proj --check-only --script $res 2>&1 | Out-String
        $bad = ($LASTEXITCODE -ne 0) -or ($out -match "SCRIPT ERROR|Parse Error|Failed to load script")
        $checked++
        if ($bad) {
            $fail++
            Write-Host "FAIL  $($m.Folder)/$rel"
            Write-Host $out.Trim()
        } else {
            Write-Host "ok    $($m.Folder)/$rel"
        }
    }
}

Write-Host ""
if ($fail -ne 0) {
    Write-Warning "Parse check failed: $fail of $checked scripts"
    exit 1
}

Write-Host "Parse check passed: $checked scripts"

# Each test boots its own headless Godot, so an aborted _init() only takes down
# that one script and the run keeps going. Every test_*.gd under a mod's test
# folder runs automatically; helper scripts without the test_ prefix are ignored.
$tests = New-Object System.Collections.Generic.List[string]
foreach ($m in $mods) {
    $td = Join-Path $proj "tests\$($m.Slug)"
    if (-not (Test-Path -LiteralPath $td -PathType Container)) { continue }
    foreach ($file in Get-ChildItem -LiteralPath $td -Recurse -File -Filter "test_*.gd") {
        $rel = $file.FullName.Substring($td.Length).TrimStart([char[]]"\/") -replace "\\", "/"
        $tests.Add("res://tests/$($m.Slug)/$rel")
    }
}
$tests = @($tests | Sort-Object)

foreach ($t in $tests) {
    $tp = Join-Path $proj ($t -replace '^res://', '' -replace '/', '\')
    if (-not (Test-Path -LiteralPath $tp -PathType Leaf)) { throw "Test script missing: $t" }
}

$fail = 0
foreach ($t in $tests) {
    $name = Split-Path $t -Leaf
    Write-Host "--- $name ---"
    # Cap frames: an aborted _init() never reaches quit(), and without this the
    # runner would spin forever instead of letting the verdict logic fire.
    $tout = & $Godot --headless --path $proj --script $t --quit-after 600 2>&1 | Out-String
    Write-Host $tout.Trim()
    # Three signals required: the script exits 0, it never printed FAIL or an
    # engine error, and it did print "tests passed". A silent aborted body used
    # to look like a pass because only the "tests passed" line was checked.
    $ok_line = $tout -match "tests passed"
    $broke = ($tout -match "FAIL") -or ($tout -match "SCRIPT ERROR|Parse Error|Invalid call|Failed to load script")
    if (($LASTEXITCODE -ne 0) -or $broke -or (-not $ok_line)) {
        Write-Host "VERDICT: FAIL  $name"
        $fail++
    } else {
        Write-Host "VERDICT: ok    $name"
    }
}
if ($fail -ne 0) {
    Write-Warning "Tests failed: $fail file(s)"
    exit 1
}
Write-Host "Tests passed: $($tests.Count) file(s)"
