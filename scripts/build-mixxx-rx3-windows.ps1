param(
    [string]$WorkRoot = 'C:\rx3-build',
    [ValidateRange(1, 32)][int]$Jobs = 4
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
Set-StrictMode -Version 2.0
$projectRoot = Split-Path -Parent $PSScriptRoot

function Invoke-Checked {
    param([string]$File, [string[]]$Arguments)
    & $File @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$File exited with code $LASTEXITCODE" }
}

function Get-VerifiedDownload {
    param([string]$Url, [string]$Path, [string]$Sha256)
    if (-not (Test-Path -LiteralPath $Path)) {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Write-Host "Downloading $Url"
        Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile ($Path + '.partial')
        if ((Get-FileHash -LiteralPath ($Path + '.partial') -Algorithm SHA256).Hash -ne $Sha256) {
            throw "Incorrect SHA-256: $Url"
        }
        Move-Item -LiteralPath ($Path + '.partial') -Destination $Path -Force
    }
    if ((Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -ne $Sha256) { throw "Corrupted cache: $Path" }
}

try {
    if ($env:OS -ne 'Windows_NT' -or -not [Environment]::Is64BitOperatingSystem -or
        $env:PROCESSOR_ARCHITECTURE -eq 'ARM64' -or $env:PROCESSOR_ARCHITEW6432 -eq 'ARM64') {
        throw 'Building requires Windows x64 on an Intel or AMD processor.'
    }
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (-not (Test-Path $vswhere)) {
        throw 'Install Visual Studio Build Tools 2022 with Desktop development with C++, CMake and the Windows SDK.'
    }
    $vs = & $vswhere -latest -products '*' -version '[17.0,18.0)' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (-not $vs) { throw 'Visual Studio 2022 with x64 C++ tools was not found.' }
    Import-Module (Join-Path $vs 'Common7\Tools\Microsoft.VisualStudio.DevShell.dll')
    Enter-VsDevShell -VsInstallPath $vs -SkipAutomaticLocation -DevCmdArguments '-arch=x64 -host_arch=x64'
    $cmakeTools = Join-Path $vs 'Common7\IDE\CommonExtensions\Microsoft\CMake'
    $env:PATH = (Join-Path $cmakeTools 'CMake\bin') + ';' + (Join-Path $cmakeTools 'Ninja') + ';' + $env:PATH
    foreach ($command in @('cmake', 'ninja', 'git', 'python', 'tar')) {
        if (-not (Get-Command $command -ErrorAction SilentlyContinue)) { throw "Missing build tool: $command." }
    }
    Invoke-Checked -File python -Arguments @('--version')
    Invoke-Checked -File python -Arguments @((Join-Path $PSScriptRoot 'test-windows-installer-contract.py'))
    $WorkRoot = [IO.Path]::GetFullPath($WorkRoot)
    New-Item -ItemType Directory -Path $WorkRoot -Force | Out-Null
    $sourceArchive = Join-Path $WorkRoot 'mixxx-2.6-dfec39a.tar.gz'
    Get-VerifiedDownload -Url 'https://github.com/mixxxdj/mixxx/archive/dfec39a465b43fa80646083086b1f1cf4ed501c3.tar.gz' -Path $sourceArchive `
        -Sha256 '732b6468c760eb6b52e1edf7ba8fdfbaa47407cd7750ceca69577cfb730a7627'
    $depsName = 'mixxx-deps-2.6-x64-windows-rel-a39faac'
    $depsArchive = Join-Path $WorkRoot ($depsName + '.zip')
    Get-VerifiedDownload -Url ("https://downloads.mixxx.org/dependencies/2.6-rel/Windows/$depsName.zip") -Path $depsArchive `
        -Sha256 '550432599e16b5c626d485daa33210e692cfc80a0d728e35aec5b01dbf5d3c73'
    $depsRoot = Join-Path $WorkRoot 'buildenv'
    $deps = Join-Path $depsRoot $depsName
    if (-not (Test-Path (Join-Path $deps '.rx3-extracted'))) {
        if (Test-Path $deps) { throw 'Dependency extraction is incomplete. Move buildenv elsewhere before retrying.' }
        New-Item -ItemType Directory -Path $depsRoot -Force | Out-Null
        Invoke-Checked -File tar -Arguments @('-xf', $depsArchive, '-C', $depsRoot)
        if (-not (Test-Path (Join-Path $deps 'installed\x64-windows-release\bin\Qt6Core.dll'))) { throw 'Dependencies are incomplete.' }
        Set-Content -LiteralPath (Join-Path $deps '.rx3-extracted') -Value $depsName
    }
    # ONNX Runtime with DirectML (stem separation on the GPU, CPU fallback).
    $ortRoot = Join-Path $WorkRoot 'onnxruntime-directml-1.24.4'
    $ortArchive = Join-Path $WorkRoot 'microsoft.ml.onnxruntime.directml.1.24.4.zip'
    Get-VerifiedDownload -Url 'https://api.nuget.org/v3-flatcontainer/microsoft.ml.onnxruntime.directml/1.24.4/microsoft.ml.onnxruntime.directml.1.24.4.nupkg' -Path $ortArchive `
        -Sha256 '57e9f11b73437bef7a309496135d4c1f96b1a8e9ddba60013fa27bfc1d788681'
    if (-not (Test-Path (Join-Path $ortRoot 'runtimes\win-x64\native\onnxruntime.dll'))) {
        Expand-Archive -LiteralPath $ortArchive -DestinationPath $ortRoot -Force
    }
    $dmlRoot = Join-Path $WorkRoot 'directml-1.15.4'
    $dmlArchive = Join-Path $WorkRoot 'microsoft.ai.directml.1.15.4.zip'
    Get-VerifiedDownload -Url 'https://api.nuget.org/v3-flatcontainer/microsoft.ai.directml/1.15.4/microsoft.ai.directml.1.15.4.nupkg' -Path $dmlArchive `
        -Sha256 '4e7cb7ddce8cf837a7a75dc029209b520ca0101470fcdf275c1f49736a3615b9'
    $dmlDll = Join-Path $dmlRoot 'bin\x64-win\DirectML.dll'
    if (-not (Test-Path $dmlDll)) {
        Expand-Archive -LiteralPath $dmlArchive -DestinationPath $dmlRoot -Force
    }
    $source = Join-Path $WorkRoot 'mixxx-dfec39a465b43fa80646083086b1f1cf4ed501c3'
    $patches = @(Get-ChildItem (Join-Path $projectRoot 'patches\00[0-9][0-9]-*.patch') | Sort-Object Name)
    if ($patches.Count -ne 3) { throw 'One of the three NauticMixxx 2.6 patches is missing.' }
    $patchState = ($patches | ForEach-Object { (Get-FileHash $_.FullName -Algorithm SHA256).Hash }) -join ','
    if (-not (Test-Path $source)) {
        Invoke-Checked -File tar -Arguments @('-xzf', $sourceArchive, '-C', $WorkRoot)
        Push-Location $source
        try {
            foreach ($patch in $patches) { Invoke-Checked -File git -Arguments @('apply', '--whitespace=error', $patch.FullName) }
        } finally { Pop-Location }
        Set-Content -LiteralPath (Join-Path $source '.rx3-patched') -Value $patchState
    }
    $marker = Join-Path $source '.rx3-patched'
    if (-not (Test-Path $marker) -or (Get-Content $marker -Raw).Trim() -ne $patchState) {
        throw 'Cached sources do not match these patches. Use another WorkRoot.'
    }
    $windowsIcon = Join-Path $source 'res\images\icons\ic_mixxx.ico'
    Invoke-Checked -File python -Arguments @((Join-Path $PSScriptRoot 'prepare-app-branding.py'), $source, $projectRoot)
    Invoke-Checked -File python -Arguments @((Join-Path $PSScriptRoot 'build-app-icon-windows.py'), $windowsIcon)
    $resourceFile = Join-Path $source 'src\mixxx.rc'
    $resourceText = [IO.File]::ReadAllText($resourceFile)
    $resourceText = $resourceText.Replace('#define VER_PRODUCTNAME_STR         "Mixxx\0"', '#define VER_PRODUCTNAME_STR         "NauticMixxx\0"')
    $resourceText = $resourceText.Replace('#define VER_FILEDESCRIPTION_STR     "Mixxx digital DJ software"', '#define VER_FILEDESCRIPTION_STR     "NauticMixxx digital DJ software"')
    $resourceText = $resourceText.Replace('#define VER_COMPANYNAME_STR         "The Mixxx Development Team"', '#define VER_COMPANYNAME_STR         "NauticMixxx contributors and Mixxx Development Team"')
    $resourceText = $resourceText.Replace('#define VER_ORIGINALFILENAME_STR    "Mixxx.exe"', '#define VER_ORIGINALFILENAME_STR    "NauticMixxx.exe"')
    if (-not $resourceText.Contains('#define VER_PRODUCTNAME_STR         "NauticMixxx\0"') -or
        -not $resourceText.Contains('#define VER_FILEDESCRIPTION_STR     "NauticMixxx digital DJ software"') -or
        -not $resourceText.Contains('#define VER_ORIGINALFILENAME_STR    "NauticMixxx.exe"')) {
        throw 'Windows resource branding did not apply.'
    }
    $utf8WithoutBom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
    [IO.File]::WriteAllText($resourceFile, $resourceText, $utf8WithoutBom)
    $build = Join-Path $WorkRoot 'build'
    $stage = Join-Path $WorkRoot ('stage-' + (Get-Date -Format 'yyyyMMdd-HHmmssfff'))
    $env:MIXXX_VCPKG_ROOT = $deps
    Invoke-Checked -File cmake -Arguments @('-S', $source, '-B', $build, '-G', 'Ninja',
        "-DNAUTICMIX_VERSION=$((Get-Content -LiteralPath (Join-Path $projectRoot 'VERSION') -Raw).Trim())",
        '-DCMAKE_BUILD_TYPE=Release', '-DCMAKE_POLICY_VERSION_MINIMUM=3.5', "-DMIXXX_VCPKG_ROOT=$deps",
        '-DVCPKG_TARGET_TRIPLET=x64-windows-release', '-DQT6=ON', '-DQML=OFF', '-DAU_EFFECTS=OFF',
        '-DBUILD_TESTING=ON', '-DBUILD_BENCH=OFF', '-DOPTIMIZE=portable', '-DDEBUG_ASSERTIONS_FATAL=OFF',
        '-DBULK=ON', '-DFFMPEG=ON', '-DSTEM=ON', '-DHSS1394=ON', '-DLOCALECOMPARE=ON', '-DMAD=ON',
        '-DMEDIAFOUNDATION=ON', '-DMODPLUG=ON', '-DWAVPACK=ON', '-DDOWNLOAD_MANUAL=OFF',
        "-DNAUTIC_ONNXRUNTIME_ROOT=$ortRoot", "-DNAUTIC_DIRECTML_DLL=$dmlDll")
    Invoke-Checked -File cmake -Arguments @('--build', $build, '--target', 'mixxx', 'mixxx-test', 'NauticUpdateHelper', '--parallel', "$Jobs", '--', '-k', '0')
    $env:QT_QPA_PLATFORM = 'offscreen'
    $env:NAUTIC_RX3_STYLESHEET = Join-Path $projectRoot 'skins\XDJ_RX3_Mixxx\style.qss'
    $env:NAUTIC_SKIN_DIR = (Join-Path $projectRoot 'skins\XDJ_RX3_Mixxx').Replace('\', '/')
    $env:PATH = (Join-Path $deps 'installed\x64-windows-release\bin') + ';' + $env:PATH
    $env:PATH = (Join-Path $ortRoot 'runtimes\win-x64\native') + ';' + (Join-Path $dmlRoot 'bin\x64-win') + ';' + $env:PATH
    $testXml = Join-Path $build 'rx3-tests.xml'
    Push-Location $build
    try {
        Invoke-Checked -File (Join-Path $build 'mixxx-test.exe') -Arguments @(
            '--gtest_filter=IntegratedUpdaterTest.*:UpdatePayloadTest.*:StartupUpdateCheckerTest.*:StartupUpdateDialogTest.*:StreamCompletionTest.*:LibraryTableViewStateTest.*:Rx3*:BeatGridTest.*:BeatMapTest.*:BeatsTest.*:CueTest.*:CueControlTest.*:WPushButtonTest.*:RekordboxDecoderTimingTest.*:RekordboxUsbSessionAudioTest.*:RekordboxWaveformImporterTest.*',
            "--gtest_output=xml:$testXml")
    } finally { Pop-Location }
    Invoke-Checked -File cmake -Arguments @('--install', $build, '--prefix', $stage)
    Move-Item -LiteralPath (Join-Path $stage 'mixxx.exe') -Destination (Join-Path $stage 'NauticMixxx.exe')
    Copy-Item -LiteralPath $windowsIcon -Destination (Join-Path $stage 'NauticMixxx.ico')
    $exeInfo = (Get-Item -LiteralPath (Join-Path $stage 'NauticMixxx.exe')).VersionInfo
    if ($exeInfo.ProductName -ne 'NauticMixxx' -or
        $exeInfo.OriginalFilename -ne 'NauticMixxx.exe' -or
        $exeInfo.FileDescription -ne 'NauticMixxx digital DJ software') {
        throw "Windows executable metadata is incorrect: $($exeInfo | Out-String)"
    }
    Copy-Item -LiteralPath (Join-Path $projectRoot 'skins\XDJ_RX3_Mixxx') -Destination (Join-Path $stage 'skins') -Recurse -Force
    Copy-Item -LiteralPath $testXml -Destination (Join-Path $stage 'rx3-tests.xml')
    $info = @{ version = (Get-Content -LiteralPath (Join-Path $projectRoot 'VERSION') -Raw).Trim(); product = 'NauticMixxx'; platform = 'windows-x64'; baseMixxxVersion = '2.6-dfec39a'; testsPassed = $true; patches = $patchState;
        executableSha256 = (Get-FileHash (Join-Path $stage 'NauticMixxx.exe') -Algorithm SHA256).Hash.ToLowerInvariant() }
    $info | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $stage 'rx3-build.json') -Encoding UTF8
    $makensis = Join-Path ${env:ProgramFiles(x86)} 'NSIS\makensis.exe'
    if (-not (Test-Path -LiteralPath $makensis)) { throw 'NSIS is required to build the Windows setup EXE.' }
    Invoke-Checked -File python -Arguments @((Join-Path $PSScriptRoot 'package-rx3-windows-native.py'), '--runtime', $stage, '--source', $source, '--makensis', $makensis)
    Write-Host 'Native NauticMixxx setup EXE generated in build.' -ForegroundColor Green
} catch {
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
