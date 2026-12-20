param(
  [string]$Place = "build\Francotirador.rbxlx"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot

function Resolve-Place([string]$p) {
  if ([System.IO.Path]::IsPathRooted($p)) { return $p }
  $candidate = Join-Path $root $p
  if (Test-Path $candidate) { return $candidate }
  $legacy = Join-Path $root "Francotirador_v0.6.rbxlx"
  if (Test-Path $legacy) { return $legacy }
  return $candidate
}

function Get-SourceText($node) {
  if (-not $node) { return "" }
  $src = $node.SelectSingleNode("Properties/ProtectedString[@name='Source']")
  if (-not $src) { $src = $node.SelectSingleNode("Properties/*[@name='Source']") }
  if (-not $src) { return "" }
  return [string]$src.InnerText
}

$placePath = Resolve-Place $Place
if (-not (Test-Path $placePath)) {
  throw "No existe el place: $placePath`nGenera primero con: powershell -NoProfile -ExecutionPolicy Bypass -File tools/generar_place.ps1"
}

$raw = [System.IO.File]::ReadAllText($placePath, [System.Text.Encoding]::UTF8)
try { [xml]$xml = $raw } catch { throw "El place no es XML valido: $($_.Exception.Message)" }

$problems = New-Object System.Collections.Generic.List[string]
function Check([bool]$cond, [string]$msg) { if (-not $cond) { $script:problems.Add($msg) } }

$expected = @(
  @{ Name = "Config";                  Class = "ModuleScript"; Path = "src\ReplicatedStorage\Config.luau" },
  @{ Name = "MapBuilder";              Class = "ModuleScript"; Path = "src\ServerScriptService\MapBuilder.luau" },
  @{ Name = "RestoreQueue";            Class = "ModuleScript"; Path = "src\ServerScriptService\RestoreQueue.luau" },
  @{ Name = "Scenery";                 Class = "ModuleScript"; Path = "src\ServerScriptService\Scenery.luau" },
  @{ Name = "Style";                   Class = "ModuleScript"; Path = "src\ReplicatedStorage\Style.luau" },
  @{ Name = "ReloadClient";            Class = "LocalScript";  Path = "src\StarterPlayer\StarterPlayerScripts\ReloadClient.client.luau" },
  @{ Name = "SoundClient";             Class = "LocalScript";  Path = "src\StarterPlayer\StarterPlayerScripts\SoundClient.client.luau" },
  @{ Name = "Prison";                  Class = "ModuleScript"; Path = "src\ServerScriptService\Prison.luau" },
  @{ Name = "PrisonClient";            Class = "LocalScript";  Path = "src\StarterPlayer\StarterPlayerScripts\PrisonClient.client.luau" },
  @{ Name = "CoverLookClient";         Class = "LocalScript";  Path = "src\StarterPlayer\StarterPlayerScripts\CoverLookClient.client.luau" },
  @{ Name = "VhsClient";               Class = "LocalScript";  Path = "src\StarterPlayer\StarterPlayerScripts\VhsClient.client.luau" },
  @{ Name = "BuildMapOnStart";         Class = "Script";       Path = "src\ServerScriptService\BuildMapOnStart.server.luau" },
  @{ Name = "CoverDestructionService"; Class = "ModuleScript"; Path = "src\ServerScriptService\CoverDestructionService.luau" },
  @{ Name = "RoleService";             Class = "ModuleScript"; Path = "src\ServerScriptService\RoleService.luau" },
  @{ Name = "SpawnProtection";         Class = "ModuleScript"; Path = "src\ServerScriptService\SpawnProtection.luau" },
  @{ Name = "ShieldService";           Class = "ModuleScript"; Path = "src\ServerScriptService\ShieldService.luau" },
  @{ Name = "ShopService";             Class = "Script";       Path = "src\ServerScriptService\ShopService.server.luau" },
  @{ Name = "ScoreStore";              Class = "ModuleScript"; Path = "src\ServerScriptService\ScoreStore.luau" },
  @{ Name = "ScoreService";            Class = "ModuleScript"; Path = "src\ServerScriptService\ScoreService.luau" },
  @{ Name = "MatchStats";              Class = "ModuleScript"; Path = "src\ServerScriptService\MatchStats.luau" },
  @{ Name = "PlayerCollisions";        Class = "Script";       Path = "src\ServerScriptService\PlayerCollisions.server.luau" },
  @{ Name = "WeaponService";          Class = "Script";       Path = "src\ServerScriptService\WeaponService.server.luau" },
  @{ Name = "MineService";             Class = "Script";       Path = "src\ServerScriptService\MineService.server.luau" },
  @{ Name = "CoverGrabService";        Class = "Script";       Path = "src\ServerScriptService\CoverGrabService.server.luau" },
  @{ Name = "SniperClient";            Class = "LocalScript";  Path = "src\StarterPlayer\StarterPlayerScripts\SniperClient.client.luau" },
  @{ Name = "CoverDestructionClient";  Class = "ModuleScript"; Path = "src\StarterPlayer\StarterPlayerScripts\CoverDestructionClient.luau" },
  @{ Name = "CoverGrabClient";         Class = "LocalScript";  Path = "src\StarterPlayer\StarterPlayerScripts\CoverGrabClient.client.luau" },
  @{ Name = "ScoreClient";             Class = "LocalScript";  Path = "src\StarterPlayer\StarterPlayerScripts\ScoreClient.client.luau" },
  @{ Name = "ScoreboardClient";        Class = "LocalScript";  Path = "src\StarterPlayer\StarterPlayerScripts\ScoreboardClient.client.luau" },
  @{ Name = "ExplosionClient";         Class = "LocalScript";  Path = "src\StarterPlayer\StarterPlayerScripts\ExplosionClient.client.luau" },
  @{ Name = "TouchControls";           Class = "ModuleScript"; Path = "src\StarterPlayer\StarterPlayerScripts\TouchControls.luau" },
  @{ Name = "PadIcons";                Class = "ModuleScript"; Path = "src\StarterPlayer\StarterPlayerScripts\PadIcons.luau" },
  @{ Name = "PosterArt";               Class = "ModuleScript"; Path = "src\StarterPlayer\StarterPlayerScripts\PosterArt.luau" },
  @{ Name = "VoiceClient";             Class = "LocalScript";  Path = "src\StarterPlayer\StarterPlayerScripts\VoiceClient.client.luau" },
  @{ Name = "ShieldClient";            Class = "LocalScript";  Path = "src\StarterPlayer\StarterPlayerScripts\ShieldClient.client.luau" },
  @{ Name = "InstructionsClient";      Class = "LocalScript";  Path = "src\StarterPlayer\StarterPlayerScripts\InstructionsClient.client.luau" }
)

foreach ($item in $expected) {
  $node = $xml.SelectSingleNode("//Item[@class='$($item.Class)']/Properties[string[@name='Name']='$($item.Name)']/..")
  if (-not $node) { $problems.Add("falta el script '$($item.Name)' ($($item.Class)) en el place"); continue }
  $placeSource = Get-SourceText $node
  $srcPath = Join-Path $root $item.Path
  if (-not (Test-Path $srcPath)) { $problems.Add("falta la fuente local: $($item.Path)"); continue }
  $srcSource = [System.IO.File]::ReadAllText($srcPath, [System.Text.Encoding]::UTF8)
  $pNorm = $placeSource -replace "`r`n", "`n"
  $sNorm = $srcSource -replace "`r`n", "`n"
  if ($pNorm -ne $sNorm) { $problems.Add("'$($item.Name)' no coincide con $($item.Path)") }
}

# Minimal structure
$workspace = $xml.SelectSingleNode("//Item[@class='Workspace']")
Check ($null -ne $workspace) "falta Workspace"
Check ($null -eq $xml.SelectSingleNode("//Item[@class='Terrain']")) "el place trae Terrain (debe ir sin Terrain)"

# Referents duplicados
$referents = @{}
foreach ($node in $xml.SelectNodes("//*[@referent]")) {
  $r = $node.referent
  if ($referents.ContainsKey($r)) { $referents[$r] = $referents[$r] + 1 } else { $referents[$r] = 1 }
}
$dups = @($referents.GetEnumerator() | Where-Object { $_.Value -gt 1 })
Check ($dups.Count -eq 0) "hay referents duplicados ($($dups.Count))"

# Scripts deben tener Source no vacio
foreach ($item in $expected) {
  $node = $xml.SelectSingleNode("//Item[@class='$($item.Class)']/Properties[string[@name='Name']='$($item.Name)']/..")
  if ($node) {
    $len = (Get-SourceText $node).Length
    Check ($len -gt 20) "el script '$($item.Name)' esta vacio o truncado ($len chars)"
  }
}

# Map mode: embedded or runtime-built
$mapFolder = $xml.SelectSingleNode("//Item[@class='Folder'][Properties/string[@name='Name']='FrancotiradorMapa']")
$hasEmbeddedMap = $null -ne $mapFolder
$parts = $xml.SelectNodes("//Item[@class='Part' or @class='SpawnLocation']")

if ($hasEmbeddedMap) {
  $spawns = $xml.SelectNodes("//Item[@class='SpawnLocation']")
  $coverCells = $xml.SelectNodes("//Item[@class='Part']/Item[@class='BoolValue'][Properties/string[@name='Name']='Cover' and Properties/bool[@name='Value']='true']")
  $cellSized = $xml.SelectNodes("//Item[@class='Part']/Item[@class='Vector3Value'][Properties/string[@name='Name']='OriginalSize']")
  $platform = $xml.SelectSingleNode("//Item[@class='Part'][Properties/string[@name='Name']='Plataforma']")
  Check ($parts.Count -gt 0) "mapa embebido pero sin Part"
  Check ($spawns.Count -ge 1) "falta SpawnLocation"
  Check ($coverCells.Count -gt 0) "no hay celdas de cobertura (Cover=true)"
  Check ($cellSized.Count -eq $coverCells.Count) "celdas sin OriginalSize (esperadas $($coverCells.Count), con $($cellSized.Count))"
  Check ($null -ne $platform) "falta Plataforma"
} else {
  Check ($null -ne $xml.SelectSingleNode("//Item[@class='Script']/Properties[string[@name='Name']='BuildMapOnStart']/..")) "falta BuildMapOnStart para modo mapa runtime"
}

if ($problems.Count -gt 0) {
  Write-Output "FALLO: $Place"
  foreach ($p in $problems) { Write-Output "  - $p" }
  exit 1
}

$scriptCount = $xml.SelectNodes("//Item[@class='Script' or @class='LocalScript' or @class='ModuleScript']").Count
$sizeKB = [math]::Round((Get-Item $placePath).Length / 1KB, 1)
$mode = if ($hasEmbeddedMap) { "mapa embebido" } else { "mapa runtime (BuildMapOnStart)" }
Write-Output ("OK: {0}  ({1} items, {2} partes, {3} scripts, {4} KB, {5})" -f $Place, $xml.SelectNodes("//Item").Count, $parts.Count, $scriptCount, $sizeKB, $mode)
