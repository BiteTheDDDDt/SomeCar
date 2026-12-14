param(
    [string]$Godot = (Join-Path $PSScriptRoot '../SomeSide/tools/runtime/Godot_v4.7.2-stable_win64.exe'),
    [string]$Template = (Join-Path $PSScriptRoot '../SomeSide/tools/runtime/templates/windows_release_x86_64.exe')
)

$ErrorActionPreference = 'Stop'
if ($env:OS -ne 'Windows_NT') { throw 'The packaged race test requires Windows and a Vulkan device.' }
$engine = (Get-Item -LiteralPath $Godot).FullName
$release = (Get-Item -LiteralPath $Template).FullName.Replace('\','/')
$voxel = Join-Path $PSScriptRoot 'somevoxel'
. (Join-Path $voxel 'tests/background-window.ps1')

function Get-OutputFolder([string]$Path) {
    $folder = [IO.Directory]::CreateDirectory($Path)
    if ($folder.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Unexpected directory link: $Path" }
    return $folder.FullName
}

function Assert-OutputFile([string]$Path) {
    if (Test-Path -LiteralPath $Path) {
        $file = Get-Item -LiteralPath $Path -Force
        if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Expected a local output file: $Path"
        }
    }
}

function Save-VerificationFile([string]$Path) {
    $dest = Join-Path $verify ([IO.Path]::GetFileName($Path))
    Assert-OutputFile $dest
    Copy-Item -LiteralPath $Path -Destination $dest -Force
}

function Invoke-BuildStage([string]$Name, [string]$Executable, [string[]]$Options, [switch]$RetryImport) {
    # The runner adds --audio-driver Dummy and never activates the private desktop.
    $log = Join-Path $work "$Name.log"
    $flags = @('--log-file', $log) + $Options
    try {
        $code = Invoke-BackgroundLab -Executable $Executable -Options $flags -TimeoutMs 240000
    } finally {
        if (Test-Path -LiteralPath $log -PathType Leaf) { Save-VerificationFile $log }
    }
    if ($RetryImport -and $code -eq -1073741819) {
        # Serialized imports can still encounter a Windows editor access violation.
        Invoke-BuildStage 'import-retry' $Executable $Options
        return
    }
    if ($code -ne 0 -or !(Test-Path -LiteralPath $log -PathType Leaf) -or
            (Get-Item -LiteralPath $log).Length -eq 0 -or
            (Select-String -LiteralPath $log -Pattern 'ERROR:|Parse Error:' -Quiet)) {
        throw "SomeCar $Name failed ($code). See $verify\$Name.log"
    }
    Write-Host "Passed $Name"
}

$build = Get-OutputFolder (Join-Path $PSScriptRoot 'build')
$ignore = Join-Path $build '.gdignore'
if (!(Test-Path -LiteralPath $ignore)) { New-Item -ItemType File -Path $ignore | Out-Null }
$verify = Get-OutputFolder (Join-Path $build 'verify')
$id = 'windows-staging-' + [Guid]::NewGuid().ToString('N')
$work = Join-Path $build $id
New-Item -ItemType Directory -Path $work | Out-Null
try {
    # The editor sees only game sources and the engine's standalone component.
    $project = Get-OutputFolder (Join-Path $work 'project')
    $package = Get-OutputFolder (Join-Path $work 'package')
    $captures = Get-OutputFolder (Join-Path $work 'captures')
    foreach ($item in 'project.godot','race.tscn','art','game','export_presets.cfg') {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot $item) -Destination $project -Recurse
    }
    $config = [IO.File]::ReadAllText((Join-Path $project 'project.godot'))
    if ($config -notmatch '(?m)^config/version="([0-9]+\.[0-9]+\.[0-9]+[-+a-zA-Z0-9.]*)"\s*$') {
        throw 'A package version is required in project.godot.'
    }
    $name = "SomeCar-$($Matches[1])-windows-x64.zip"
    $presetPath = Join-Path $project 'export_presets.cfg'
    $preset = [IO.File]::ReadAllText($presetPath)
    $section = '[preset.0.options]'
    if (!$preset.Contains($section)) { throw 'Missing Windows preset options.' }
    $preset = $preset -replace '(?m)^custom_template/release=.*\r?\n',''
    $preset = $preset.Replace($section, $section + [Environment]::NewLine + 'custom_template/release="' + $release + '"')
    [IO.File]::WriteAllText($presetPath, $preset)
    & (Join-Path $voxel 'godot/install-resident.ps1') -Module Regions -Destination (Join-Path $project 'addons/somevoxel/gpu/resident')
    & (Join-Path $PSScriptRoot 'tests/verify-boundary.ps1') -Project $project

    $headless = @('--headless', '--path', $project)
    Invoke-BuildStage 'import' $engine ($headless + @('--editor','--import')) -RetryImport
    & (Join-Path $voxel 'tests/verify-resident-imports.ps1') -Project $project
    Invoke-BuildStage 'grid' $engine ($headless + @('--script',(Join-Path $PSScriptRoot 'tests/bake-grid.gd')))
    foreach ($layout in 'oasis.grid','falls.grid','tide.grid') {
        if (!(Test-Path -LiteralPath (Join-Path $project $layout) -PathType Leaf)) {
            throw "No packed initial layout for $layout."
        }
    }
    $exe = Join-Path $package 'SomeCar.exe'
    Invoke-BuildStage 'export' $engine ($headless + @('--export-release','Windows',$exe))
    if (!(Test-Path -LiteralPath $exe -PathType Leaf) -or (Get-Item -LiteralPath $exe).Length -eq 0 -or
            @(Get-ChildItem -LiteralPath $package -Force).Count -ne 1) {
        throw 'Expected a self-contained SomeCar.exe.'
    }

    $sprint = Get-OutputFolder (Join-Path $work 'sprint')
    Invoke-BuildStage 'sprint' $exe @('--rendering-driver','vulkan','--resolution','1440x810','--disable-vsync',
        '--','--race-test','--live','--garage-swap','--sprint',"--captures=$sprint")
    if (!(Select-String -LiteralPath (Join-Path $work 'sprint.log') -SimpleMatch 'Verified SomeCar sprint' -Quiet)) {
        throw "Menu and sprint test failed. See $verify\sprint.log"
    }
    Save-VerificationFile (Join-Path $sprint 'pace.png')

    Invoke-BuildStage 'race' $exe @('--rendering-driver','vulkan','--resolution','1440x810','--disable-vsync',
        '--','--race-test',"--captures=$captures")
    $image = Join-Path $captures 'race.png'
    if (!(Select-String -LiteralPath (Join-Path $work 'race.log') -SimpleMatch 'Verified SomeCar race' -Quiet) -or
            !(Test-Path -LiteralPath $image -PathType Leaf) -or (Get-Item -LiteralPath $image).Length -lt 33 -or
            [BitConverter]::ToString([IO.File]::ReadAllBytes($image),0,8) -ne '89-50-4E-47-0D-0A-1A-0A') {
        throw "The packaged race did not produce a verified run and a fresh PNG. See $verify\race.log"
    }
    foreach ($png in Get-ChildItem -LiteralPath $captures -File -Filter '*.png') { Save-VerificationFile $png.FullName }

    $desert = Get-OutputFolder (Join-Path $work 'desert')
    Invoke-BuildStage 'oasis' $exe @('--rendering-driver','vulkan','--resolution','1440x810','--disable-vsync',
        '--','--race-test','--desert',"--captures=$desert")
    if (!(Select-String -LiteralPath (Join-Path $work 'oasis.log') -SimpleMatch 'Verified SomeCar race' -Quiet) -or
            !(Select-String -LiteralPath (Join-Path $work 'oasis.log') -SimpleMatch 'Loaded packed grid' -Quiet)) {
        throw "The packaged off-road race failed verification. See $verify\oasis.log"
    }
    foreach ($shot in 'start','stream','spray','wall','nose','telemetry','ramp','flight','finish') {
        $source = Join-Path $desert "$shot.png"
        $target = Join-Path $verify "oasis-$shot.png"
        Assert-OutputFile $target
        Copy-Item -LiteralPath $source -Destination $target -Force
    }

    $sky = Get-OutputFolder (Join-Path $work 'sky')
    Invoke-BuildStage 'sky' $exe @('--rendering-driver','vulkan','--resolution','1440x810','--disable-vsync',
        '--','--race-test','--sky',"--captures=$sky")
    if (!(Select-String -LiteralPath (Join-Path $work 'sky.log') -SimpleMatch 'Verified SomeCar race' -Quiet) -or
            !(Select-String -LiteralPath (Join-Path $work 'sky.log') -SimpleMatch 'Loaded packed falls grid' -Quiet)) {
        throw "The packaged mountain race failed verification. See $verify\sky.log"
    }
    foreach ($shot in 'start','ramp','flight','falls','lip','curtain','finish') {
        $target = Join-Path $verify "sky-$shot.png"
        Assert-OutputFile $target
        Copy-Item -LiteralPath (Join-Path $sky "$shot.png") -Destination $target -Force
    }

    foreach ($stage in 'tide','tide-truck') {
        $tide = Get-OutputFolder (Join-Path $work $stage)
        $options = @('--rendering-driver','vulkan','--resolution','1440x810','--disable-vsync',
            '--','--race-test','--tide',"--captures=$tide")
        if ($stage -eq 'tide-truck') { $options += '--truck' }
        Invoke-BuildStage $stage $exe $options
        $log = Join-Path $work "$stage.log"
        if (!(Select-String -LiteralPath $log -SimpleMatch 'Verified SomeCar race' -Quiet) -or
                !(Select-String -LiteralPath $log -SimpleMatch 'Loaded packed tide grid' -Quiet)) {
            throw "The packaged sand race failed verification. See $verify\$stage.log"
        }
        foreach ($shot in 'start','ramp','crest','lagoon','spray','summit','crossing','telemetry','finish') {
            $target = Join-Path $verify "$stage-$shot.png"
            Assert-OutputFile $target
            Copy-Item -LiteralPath (Join-Path $tide "$shot.png") -Destination $target -Force
        }
    }

    Invoke-BuildStage 'live' $exe @('--rendering-driver','vulkan','--resolution','1440x810','--disable-vsync',
        '--','--race-test','--desert','--live')
    if (!(Select-String -LiteralPath (Join-Path $work 'live.log') -SimpleMatch 'Verified SomeCar race' -Quiet)) {
        throw "Asynchronous off-road controls failed. See $verify\live.log"
    }

    foreach ($test in 'coast-drift','coast-hold','coast-hold-truck','oasis-drift','oasis-drift-truck') {
        $frames = Get-OutputFolder (Join-Path $work $test)
        $options = @('--rendering-driver','vulkan','--resolution','1440x810','--disable-vsync',
            '--','--race-test','--live','--handling','--wait',"--captures=$frames")
        $shots = @('drift','burst','caught')
        if ($test -like '*-truck') { $options += '--truck' }
        if ($test -like 'oasis-*') { $options += @('--desert','--left','--counter') }
        elseif ($test -like 'coast-hold*') {
            $options += @('--hold','--expert')
            $shots += 'max'
        } else { $options += @('--bend','--neutral','--expert') }
        Invoke-BuildStage $test $exe $options
        if (!(Select-String -LiteralPath (Join-Path $work "$test.log") -SimpleMatch 'Verified SomeCar handling' -Quiet)) {
            throw "Drift verification failed. See $verify\$test.log"
        }
        $sound = Join-Path $verify "$test.wav"
        Assert-OutputFile $sound
        Copy-Item -LiteralPath (Join-Path $frames 'drift.wav') -Destination $sound -Force
        foreach ($shot in $shots) {
            $target = Join-Path $verify "$test-$shot.png"
            Assert-OutputFile $target
            Copy-Item -LiteralPath (Join-Path $frames "$shot.png") -Destination $target -Force
        }
    }

    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = Join-Path $work $name
    [IO.Compression.ZipFile]::CreateFromDirectory($package,$zip)
    $archive = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
        $entry = $archive.GetEntry('SomeCar.exe')
        if (!$entry -or $archive.Entries.Count -ne 1) { throw 'Unexpected ZIP contents.' }
        $stream = $entry.Open()
        try { $digest = (Get-FileHash -Algorithm SHA256 -InputStream $stream).Hash }
        finally { $stream.Dispose() }
        if ($digest -ne (Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash) { throw 'ZIP checksum mismatch.' }
    } finally { $archive.Dispose() }

    # Publish only the two named artifacts. Keep unrelated files and prior versions.
    $windows = Get-OutputFolder (Join-Path $build 'windows')
    $target = Join-Path $windows 'SomeCar.exe'
    $bundle = Join-Path $build $name
    Assert-OutputFile $target
    Assert-OutputFile $bundle
    $oldZip = Join-Path $work 'previous.zip'
    $hadZip = Test-Path -LiteralPath $bundle
    if ($hadZip) { [IO.File]::Replace($zip,$bundle,$oldZip) }
    else { [IO.File]::Move($zip,$bundle) }
    try {
        if (Test-Path -LiteralPath $target) { [IO.File]::Replace($exe,$target,(Join-Path $work 'previous.exe')) }
        else { [IO.File]::Move($exe,$target) }
    } catch {
        if ($hadZip) { [IO.File]::Replace($oldZip,$bundle,(Join-Path $work 'failed.zip')) }
        else { [IO.File]::Move($bundle,$zip) }
        throw
    }
    Write-Host "Verified and published $target (SHA256 $digest)"
    Write-Host "Archive $bundle"
} finally {
    $staging = Get-Item -LiteralPath $work -Force -ErrorAction SilentlyContinue
    if ($staging -and $staging.PSIsContainer -and $staging.Parent.FullName -eq $build -and
            $staging.Name -ceq $id -and !($staging.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        Remove-Item -LiteralPath $staging.FullName -Recurse -Force
    }
}
