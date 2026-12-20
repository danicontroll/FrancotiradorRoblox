param(
  [string]$OutFile = "build/Francotirador.rbxlx"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$outPath = Join-Path $root $OutFile
$outDir = Split-Path -Parent $outPath
if (-not (Test-Path $outDir)) { New-Item -ItemType Directory -Force -Path $outDir | Out-Null }

function Esc([string]$s) { return [System.Security.SecurityElement]::Escape($s) }
function Read-Src([string]$rel) {
  $full = Join-Path $root $rel
  if (-not (Test-Path $full)) { throw "No existe $full" }
  return [System.IO.File]::ReadAllText($full, [System.Text.Encoding]::UTF8)
}
function CData([string]$s) {
  $safe = $s -replace ']]>', ']]]]><![CDATA[>'
  return "<![CDATA[$safe]]>"
}

$configSrc = Read-Src "src\ReplicatedStorage\Config.luau"
$mapSrc    = Read-Src "src\ServerScriptService\MapBuilder.luau"
$buildSrc  = Read-Src "src\ServerScriptService\BuildMapOnStart.server.luau"
$restoreSrc = Read-Src "src\ServerScriptService\RestoreQueue.luau"
$destructSrc = Read-Src "src\ServerScriptService\CoverDestructionService.luau"
$roleSrc   = Read-Src "src\ServerScriptService\RoleService.luau"
$protectSrc = Read-Src "src\ServerScriptService\SpawnProtection.luau"
$shieldSrc = Read-Src "src\ServerScriptService\ShieldService.luau"
$shopSrc = Read-Src "src\ServerScriptService\ShopService.server.luau"
$shieldClientSrc = Read-Src "src\StarterPlayer\StarterPlayerScripts\ShieldClient.client.luau"
$storeSrc  = Read-Src "src\ServerScriptService\ScoreStore.luau"
$scoreSrc  = Read-Src "src\ServerScriptService\ScoreService.luau"
$statsSrc  = Read-Src "src\ServerScriptService\MatchStats.luau"
$collideSrc = Read-Src "src\ServerScriptService\PlayerCollisions.server.luau"
$weaponSrc = Read-Src "src\ServerScriptService\WeaponService.server.luau"
$mineSrc   = Read-Src "src\ServerScriptService\MineService.server.luau"
$grabSrc   = Read-Src "src\ServerScriptService\CoverGrabService.server.luau"
$clientSrc = Read-Src "src\StarterPlayer\StarterPlayerScripts\SniperClient.client.luau"
$fxSrc     = Read-Src "src\StarterPlayer\StarterPlayerScripts\CoverDestructionClient.luau"
$grabClientSrc = Read-Src "src\StarterPlayer\StarterPlayerScripts\CoverGrabClient.client.luau"

$scoreClientSrc = Read-Src "src\StarterPlayer\StarterPlayerScripts\ScoreClient.client.luau"

$boardClientSrc = Read-Src "src\StarterPlayer\StarterPlayerScripts\ScoreboardClient.client.luau"

$explosionClientSrc = Read-Src "src\StarterPlayer\StarterPlayerScripts\ExplosionClient.client.luau"

$touchSrc = Read-Src "src\StarterPlayer\StarterPlayerScripts\TouchControls.luau"
$padIconsSrc = Read-Src "src\StarterPlayer\StarterPlayerScripts\PadIcons.luau"
$posterArtSrc = Read-Src "src\StarterPlayer\StarterPlayerScripts\PosterArt.luau"
$voiceSrc = Read-Src "src\StarterPlayer\StarterPlayerScripts\VoiceClient.client.luau"

$scenerySrc = Read-Src "src\ServerScriptService\Scenery.luau"
$coverLookSrc = Read-Src "src\StarterPlayer\StarterPlayerScripts\CoverLookClient.client.luau"
$vhsSrc = Read-Src "src\StarterPlayer\StarterPlayerScripts\VhsClient.client.luau"

$prisonSrc = Read-Src "src\ServerScriptService\Prison.luau"
$prisonClientSrc = Read-Src "src\StarterPlayer\StarterPlayerScripts\PrisonClient.client.luau"

$styleSrc = Read-Src "src\ReplicatedStorage\Style.luau"
$reloadClientSrc = Read-Src "src\StarterPlayer\StarterPlayerScripts\ReloadClient.client.luau"
$soundClientSrc = Read-Src "src\StarterPlayer\StarterPlayerScripts\SoundClient.client.luau"
$instructionsSrc = Read-Src "src\StarterPlayer\StarterPlayerScripts\InstructionsClient.client.luau"

$script:nextReferent = 0
function New-Ref() { $script:nextReferent++; return "RBX" + $script:nextReferent }

$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine('<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">')
[void]$sb.AppendLine('  <External>null</External>')
[void]$sb.AppendLine('  <External>nil</External>')

# Workspace (empty; BuildMapOnStart builds map at runtime)
[void]$sb.AppendLine('  <Item class="Workspace" referent="RBX_WORKSPACE">')
[void]$sb.AppendLine('    <Properties><string name="Name">Workspace</string><bool name="FilteringEnabled">true</bool></Properties>')
[void]$sb.AppendLine('  </Item>')

[void]$sb.AppendLine('  <Item class="Lighting" referent="RBX_LIGHTING">')
[void]$sb.AppendLine('    <Properties>')
[void]$sb.AppendLine('      <string name="Name">Lighting</string>')
# El resto de la luz la pone Scenery con Config.Look. Technology no se puede
# cambiar desde un script: 3 = ShadowMap (sombras nitidas, apto para movil).
[void]$sb.AppendLine('      <token name="Technology">3</token>')
[void]$sb.AppendLine('      <bool name="GlobalShadows">true</bool>')
[void]$sb.AppendLine('    </Properties>')
[void]$sb.AppendLine('  </Item>')

# ReplicatedStorage
[void]$sb.AppendLine('  <Item class="ReplicatedStorage" referent="RBX_RS">')
[void]$sb.AppendLine('    <Properties><string name="Name">ReplicatedStorage</string></Properties>')
$ref = New-Ref
[void]$sb.AppendLine("    <Item class=""ModuleScript"" referent=""$ref""><Properties><string name=""Name"">Config</string><ProtectedString name=""Source"">$(CData $configSrc)</ProtectedString></Properties></Item>")
[void]$sb.AppendLine("    <Item class=""ModuleScript"" referent=""STYLE""><Properties><string name=""Name"">Style</string><ProtectedString name=""Source"">$(CData $styleSrc)</ProtectedString></Properties></Item>")
[void]$sb.AppendLine('  </Item>')

# ServerScriptService
[void]$sb.AppendLine('  <Item class="ServerScriptService" referent="RBX_SSS">')
[void]$sb.AppendLine('    <Properties><string name="Name">ServerScriptService</string></Properties>')
foreach ($pair in @(
    @("ModuleScript", "MapBuilder", $mapSrc),
    @("ModuleScript", "RestoreQueue", $restoreSrc),
    @("ModuleScript", "Scenery", $scenerySrc),
    @("ModuleScript", "Prison", $prisonSrc),
    @("Script", "BuildMapOnStart", $buildSrc),
    @("ModuleScript", "CoverDestructionService", $destructSrc),
    @("ModuleScript", "RoleService", $roleSrc),
    @("ModuleScript", "SpawnProtection", $protectSrc),
    @("ModuleScript", "ShieldService", $shieldSrc),
    @("Script", "ShopService", $shopSrc),
    @("ModuleScript", "ScoreStore", $storeSrc),
    @("ModuleScript", "ScoreService", $scoreSrc),
    @("ModuleScript", "MatchStats", $statsSrc),
    @("Script", "PlayerCollisions", $collideSrc),
    @("Script", "WeaponService", $weaponSrc),
    @("Script", "MineService", $mineSrc),
    @("Script", "CoverGrabService", $grabSrc)
)) {
  $ref = New-Ref
  [void]$sb.AppendLine("    <Item class=""$($pair[0])"" referent=""$ref""><Properties><string name=""Name"">$(Esc $pair[1])</string><bool name=""Disabled"">false</bool><ProtectedString name=""Source"">$(CData $pair[2])</ProtectedString></Properties></Item>")
}
[void]$sb.AppendLine('  </Item>')

# StarterPlayer
[void]$sb.AppendLine('  <Item class="StarterPlayer" referent="RBX_SP">')
[void]$sb.AppendLine('    <Properties><string name="Name">StarterPlayer</string></Properties>')
[void]$sb.AppendLine('    <Item class="StarterPlayerScripts" referent="RBX_SPS">')
[void]$sb.AppendLine('      <Properties><string name="Name">StarterPlayerScripts</string></Properties>')
foreach ($pair in @(
    @("ModuleScript", "CoverDestructionClient", $fxSrc),
    @("LocalScript", "SniperClient", $clientSrc),
    @("LocalScript", "CoverGrabClient", $grabClientSrc),
    @("LocalScript", "ScoreClient", $scoreClientSrc),
    @("LocalScript", "ScoreboardClient", $boardClientSrc),
    @("LocalScript", "ExplosionClient", $explosionClientSrc),
    @("ModuleScript", "TouchControls", $touchSrc),
    @("ModuleScript", "PadIcons", $padIconsSrc),
    @("ModuleScript", "PosterArt", $posterArtSrc),
    @("LocalScript", "VoiceClient", $voiceSrc),
    @("LocalScript", "ShieldClient", $shieldClientSrc),
    @("LocalScript", "InstructionsClient", $instructionsSrc),
    @("LocalScript", "CoverLookClient", $coverLookSrc),
    @("LocalScript", "VhsClient", $vhsSrc),
    @("LocalScript", "PrisonClient", $prisonClientSrc),
    @("LocalScript", "SoundClient", $soundClientSrc),
    @("LocalScript", "ReloadClient", $reloadClientSrc)
)) {
  $ref = New-Ref
  [void]$sb.AppendLine("      <Item class=""$($pair[0])"" referent=""$ref""><Properties><string name=""Name"">$(Esc $pair[1])</string><bool name=""Disabled"">false</bool><ProtectedString name=""Source"">$(CData $pair[2])</ProtectedString></Properties></Item>")
}
[void]$sb.AppendLine('    </Item>')
[void]$sb.AppendLine('  </Item>')

# Players: personas por servidor, desde Config.Server.MaxPlayers
if ($configSrc -notmatch 'MaxPlayers\s*=\s*(\d+)') { throw "Config.Server.MaxPlayers no encontrado" }
$maxPlayers = $Matches[1]
$ref = New-Ref
[void]$sb.AppendLine("  <Item class=""Players"" referent=""$ref""><Properties><string name=""Name"">Players</string><int name=""MaxPlayersInternal"">$maxPlayers</int><int name=""PreferredPlayersInternal"">$maxPlayers</int></Properties></Item>")

foreach ($svc in @("ReplicatedFirst","StarterGui","StarterPack","SoundService","ServerStorage")) {
  $ref = New-Ref
  [void]$sb.AppendLine("  <Item class=""$svc"" referent=""$ref""><Properties><string name=""Name"">$svc</string></Properties></Item>")
}

[void]$sb.AppendLine('</roblox>')

$utf8 = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($outPath, $sb.ToString(), $utf8)

[xml]$check = [System.IO.File]::ReadAllText($outPath, [System.Text.Encoding]::UTF8)
$itemCount = $check.SelectNodes("//Item").Count
$scriptCount = $check.SelectNodes("//Item[@class='Script' or @class='LocalScript' or @class='ModuleScript']").Count
Write-Output "OK -> $outPath"
Write-Output "Items: $itemCount  |  Scripts: $scriptCount"
Write-Output ("Tamano: {0:N1} KB" -f ((Get-Item $outPath).Length / 1KB))
