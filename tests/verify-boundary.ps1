# Run after install-resident.ps1. A staged export can use -Project <directory>
# while the gitlink and engine files always come from this checkout.
param(
    [string]$Project = (Split-Path -Parent $PSScriptRoot),
    [ValidateSet('Regions','World')][string]$Module = 'Regions'
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$voxel = Join-Path $repo 'somevoxel'
$source = Join-Path $voxel 'godot/gpu/resident'
$projectRoot = (Get-Item -LiteralPath $Project).FullName
$addon = Join-Path $projectRoot 'addons/somevoxel'
$resident = (Get-Item -LiteralPath (Join-Path $addon 'gpu/resident')).FullName

# Use the index so a newly staged gitlink can be tested before committing.
$pin = git -C $repo ls-files --stage -- somevoxel
if ($LASTEXITCODE -ne 0 -or $pin -cnotmatch '^160000 ([0-9a-f]{40,64}) 0\tsomevoxel$') {
    throw 'Expected a single SomeVoxel gitlink in the SomeCar index.'
}
$expected = $Matches[1]
$actual = git -C $voxel rev-parse --verify HEAD
if ($LASTEXITCODE -ne 0 -or $actual -cne $expected) {
    throw "Expected SomeVoxel $expected, found $actual. Check the submodule checkout."
}
$dirty = git --no-optional-locks -C $voxel status --porcelain --untracked-files=all -- godot/gpu/resident godot/install-resident.ps1 godot/sync-resident-shaders.ps1
if ($LASTEXITCODE -ne 0 -or $dirty) { throw "Uncommitted engine sources or installer changes: $dirty" }
$copies = git -C $repo ls-files -- addons/somevoxel
if ($LASTEXITCODE -ne 0 -or $copies) { throw 'The generated SomeVoxel addon must not be tracked by SomeCar.' }

# Follow the same relative source graph as the installer, independent of
# which files happen to be present in the generated addon directory.
$entry = if ($Module -eq 'Regions') { 'regions.gd' } else { 'solver.gd' }
$dependencies = '(?m)(?:^\s*#\s*include\s+|\bextends\s+|\b(?:pre)?load\s*\(\s*)["'']([^"'']+)["'']'
$application = '\bInput\.|OS\.get_cmdline|res://|user://|\.(?:tscn|tres|png|svg|ogg|wav)\b|\bSome(?:Avatar|Car)\b'
# Keep the general world's input actions, material edits and box seeding
# out of the racing module, even if a future preload pulls them back in.
$unrelated = '^(?:solver\.gd$|interactions?[_.]|floor_|(?:techniques|free_throw|head_contact|mixed_grains|' +
    'linear_impact|elements|grain_pressure|stone_support|wall_contact|seed_layout)\.)'
$sources = @{}
function Register-EngineFile([string]$Name) {
    if ($Name -cnotmatch '^[a-zA-Z0-9_]+\.(gd|gdshader|gdshaderinc|glsl|glslinc)$') {
        throw "Non-local dependency or asset in $Module export: $Name"
    }
    if ($sources.ContainsKey($Name)) { return }
    if ($Module -eq 'Regions' -and $Name -match $unrelated) { throw "Unexpected Regions dependency: $Name" }
    if (!(Test-Path -LiteralPath (Join-Path $source $Name) -PathType Leaf)) {
        throw "SomeVoxel $expected lacks the $Module source $Name."
    }
    $text = [IO.File]::ReadAllText((Join-Path $source $Name)).Replace("`r`n","`n")
    if ($text -cmatch $application) { throw "Game dependency in engine file $Name ($($Matches[0]))" }
    $sources[$Name] = $text
    foreach ($ref in [regex]::Matches($text,$dependencies)) {
        Register-EngineFile $ref.Groups[1].Value
    }
}
Register-EngineFile $entry

# Godot may already have generated sidecars after a previous editor import.
foreach ($file in Get-ChildItem -LiteralPath $addon -Force -Recurse -File) {
    $name = $file.Name -creplace '\.(uid|import)$',''
    if ($file.DirectoryName -ne $resident -or !$sources.ContainsKey($name)) {
        throw "Unexpected file in installed addon: $($file.FullName)"
    }
}

# Compare normalized source text but compute shader stamps from the actual
# installed bytes. The editor checkout and the submodule may use LF/CRLF.
function Get-ShaderStamps([string]$Name, [hashtable]$Seen) {
    foreach ($ref in [regex]::Matches($sources[$Name],'(?m)^\s*#\s*include\s+"([^"]+)"')) {
        $child = $ref.Groups[1].Value
        if ($Seen.ContainsKey($child)) { continue }
        $Seen[$child] = $true
        (Get-FileHash -LiteralPath (Join-Path $resident $child) -Algorithm SHA256).Hash
        Get-ShaderStamps $child $Seen
    }
}
$stamped = 0
foreach ($name in $sources.Keys) {
    $text = $sources[$name]
    if ($name.EndsWith('.glsl')) {
        $text = $text -creplace '\n// Included sources [A-F0-9]{64}(?: [A-F0-9]{64})*\n\z',''
        $stamps = @(Get-ShaderStamps $name @{}) -join ' '
        if ($stamps) {
            $text += "`n// Included sources $stamps`n"
            $stamped++
        }
    }
    $installed = [IO.File]::ReadAllText((Join-Path $resident $name)).Replace("`r`n","`n")
    if (!$installed.Equals($text,[StringComparison]::Ordinal)) { throw "Modified engine source or stale include hashes in $name" }
}

# Only the public solver, geometry and contact APIs belong in the game.
# Also catch direct edits of published buffers and player physics fields.
$public = @($entry,'structure.gd','solid_assembly.gd','compound.gd','solid_material.gd','planar_contact.gd')
$private = '\bDeviceWork\b|\._work\b|\.(?:buffer_update|compute_list_begin|create_local_rendering_device)\s*\('
if ($Module -eq 'Regions') { $private += '|\.GridExchange\b' }
$write = '\b(?:rig|bodies|spalls|exchange)\s*\[[^\]\r\n]+\]\s*[-+*/]?=(?!=)|\b(?:player|driver)\.(?:pose|velocity|angular|rig)\b[\w.]*\s*[-+*/]?=(?!=)'
$game = @(
    Get-ChildItem -LiteralPath $projectRoot -File
    foreach ($folder in Get-ChildItem -LiteralPath $projectRoot -Directory) {
        if ($folder.Name -in 'addons','somevoxel','build','.godot','.git') { continue }
        Get-ChildItem -LiteralPath $folder.FullName -Recurse -File
    }
)
$loaded = $false
foreach ($file in $game) {
    if ($file.Extension -notin '.gd','.tscn','.tres','.godot','.gdshader','.gdshaderinc','.glsl','.glslinc') { continue }
    $code = [IO.File]::ReadAllText($file.FullName)
    if ($code -cmatch $private -or $code -cmatch $write) {
        throw "Engine implementation access or snapshot write in $($file.Name): $($Matches[0])"
    }
    if ($file.Name -eq 'driver.gd') {
        # Only the snapshot reader assigns the controller's cached state.
        foreach ($method in [regex]::Split($code,'(?m)(?=^func )')) {
            if ($method -cmatch '^func read\(') { continue }
            if ($method -cmatch '(?m)^\s*(?:self\.)?(?:pose|velocity|angular|rig)(?:\.\w+)*\s*[-+*/]?=(?!=)') {
                throw "Driver modifies physics state outside read(): $($Matches[0].Trim())"
            }
        }
    }
    foreach ($ref in [regex]::Matches($code,'["'']([^"''\r\n]*?somevoxel/[^"''\r\n]+)["'']')) {
        $path = $ref.Groups[1].Value
        if ($path -cnotmatch '^res://addons/somevoxel/gpu/resident/(\w+\.gd)$' -or
            $Matches[1] -cnotin $public -or !$sources.ContainsKey($Matches[1])) {
            throw "Non-public engine reference in $($file.Name): $path"
        }
        if ($Matches[1] -ceq $entry) { $loaded = $true }
    }
}
if (!$loaded) { throw "SomeCar does not reference the requested $Module entry $entry." }
Write-Host "Verified SomeCar $Module boundary at $expected ($($sources.Count) files, $stamped shader stamps)."
