@{
    Mods = @(
        @{ Slug = "vostok-toolkit";   Folder = "VTK";           Artifact = "VostokToolkit.vmz";   VersionFile = $true  },
        @{ Slug = "thermal-vtk";      Folder = "ThermalVTK";    Artifact = "ThermalVTK.vmz";      VersionFile = $true  },
        @{ Slug = "gimme-the-loot";   Folder = "RoadToLoot";    Artifact = "GimmeTheLoot.vmz";    VersionFile = $true  },
        @{ Slug = "jcm-freeze";       Folder = "jcm-freeze";    Artifact = "Freeze.vmz";          VersionFile = $false },
        @{ Slug = "knife-or-pistol";  Folder = "KnifeOrPistol"; Artifact = "KnifeOrPistol.vmz";   VersionFile = $false },
        @{ Slug = "stop-spitting";    Folder = "StopSpitting";  Artifact = "StopSpitting.vmz";    VersionFile = $false },
        @{ Slug = "battery-extractor"; Folder = "BatteryExtractor"; Artifact = "BatteryExtractor.vmz"; VersionFile = $false },
        @{ Slug = "more-cat-food";    Folder = "MoreCatFood";   Artifact = "MoreCatFood.vmz";     VersionFile = $false; Dir = "MoreCatFood" },
        @{ Slug = "any-weapon-slots"; Folder = "AnyWeaponSlots"; Artifact = "AnyWeaponSlots.vmz"; VersionFile = $false },
        @{ Slug = "death-stash";      Folder = "DeathStash";    Artifact = "DeathStash.vmz";      VersionFile = $false },
        @{ Slug = "skywatch";         Folder = "SkyWatch";      Artifact = "SkyWatch.vmz";      VersionFile = $false }
    )
    PackExtensions       = @(".gd", ".tres", ".tscn", ".gdshader", ".webp", ".png", ".ogg", ".obj", ".glb")
    PackIgnoreExtensions = @(".uid", ".import", ".bak", ".tmp", ".md", ".vmz")
    CheckExtensions      = @(".gd", ".tres", ".gdshader")
    PackExcludedDirs     = @("assets", "tests", ".godot")
}
