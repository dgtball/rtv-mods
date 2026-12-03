param(
    [string]$Godot = ""
)

$ErrorActionPreference = "Stop"

$checkRoot = $PSScriptRoot
$repoRoot = Split-Path $checkRoot -Parent
$proj = Join-Path $checkRoot "project"

function Assert-ModManifest {
    param([object[]]$Mods)
    if ($null -eq $Mods -or $Mods.Count -eq 0) { throw "mods.psd1: Mods is empty" }
    foreach ($m in $Mods) {
        foreach ($key in @("Slug", "Folder", "Artifact")) {
            if (-not $m.ContainsKey($key) -or [string]::IsNullOrWhiteSpace([string]$m[$key])) {
                throw "mods.psd1: every mod needs a non-empty $key"
            }
        }
        if ([string]$m.Artifact -notmatch '(?i)\.vmz$') {
            throw "mods.psd1: Artifact must end with .vmz: $($m.Artifact)"
        }
    }
    foreach ($key in @("Slug", "Folder", "Artifact")) {
        $vals = @($Mods | ForEach-Object { ([string]$_[$key]).ToLowerInvariant() })
        $dupes = @($vals | Group-Object | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name })
        if ($dupes.Count -gt 0) {
            throw "mods.psd1: duplicate ${key}: $($dupes -join ', ')"
        }
    }
}

$manifestPath = Join-Path $repoRoot "mods.psd1"
if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
    throw "Manifest not found: $manifestPath"
}
$cfg = Import-PowerShellDataFile -LiteralPath $manifestPath
Assert-ModManifest -Mods @($cfg.Mods)
$mods = @($cfg.Mods)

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
