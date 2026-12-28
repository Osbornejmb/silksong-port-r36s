param(
    [Parameter(Mandatory = $true)]
    [string]$PortMasterUnity,
    # 6000.0.50f1 for Silksong 1.0, 6000.0.61f1 for Silksong 1.1
    [string]$Version = '6000.0.50f1',
    [string]$Editor = "$env:ProgramFiles\Unity\Hub\Editor\$Version\Editor\Unity.exe",
    [string]$OutputDirectory = "$env:LOCALAPPDATA\SilksongPort\donors"
)

$ErrorActionPreference = 'Stop'
$source = Join-Path $PortMasterUnity 'tools/donor/Assets'
foreach ($folder in 'Editor', 'Scripts') {
    $path = Join-Path $source $folder
    if (-not (Test-Path -LiteralPath $path -PathType Container)) {
        throw "Donor assets are missing at $path. Set -PortMasterUnity to the PortMaster Unity checkout directory."
    }
}
if (-not (Test-Path -LiteralPath $Editor -PathType Leaf)) {
    throw "Unity $Version was not found at $Editor"
}
$editorDirectory = Split-Path -Parent $Editor
$android = Join-Path $editorDirectory 'Data\PlaybackEngines\AndroidPlayer'
if (-not $env:DONOR_SDK) { $env:DONOR_SDK = Join-Path $android 'SDK' }
if (-not $env:DONOR_NDK) { $env:DONOR_NDK = Join-Path $android 'NDK' }
if (-not $env:DONOR_JDK) { $env:DONOR_JDK = Join-Path $android 'OpenJDK' }
foreach ($tool in @("$env:DONOR_SDK\platform-tools\adb.exe", "$env:DONOR_NDK\source.properties", "$env:DONOR_JDK\bin\java.exe")) {
    if (-not (Test-Path -LiteralPath $tool -PathType Leaf)) {
        throw "Unity's Android tool is missing at $tool"
    }
}
$foreignAdb = Get-Process adb -ErrorAction SilentlyContinue | Where-Object {
    $_.Path -ne "$env:DONOR_SDK\platform-tools\adb.exe"
}
if ($foreignAdb) { throw 'Close the other Android SDK adb session before running Unity.' }

$scratch = Join-Path ([System.IO.Path]::GetTempPath()) ("silksong-unity-" + [guid]::NewGuid().ToString('N'))
$profiles = @(
    @{ Method = 'MonoArmv7'; Abi = 'armeabi-v7a'; Name = "donor-$Version-mono-armv7.apk"; Library = 'libmonobdwgc-2.0.so' },
    @{ Method = 'Il2cppArm64'; Abi = 'arm64-v8a'; Name = "donor-$Version-il2cpp-arm64.apk"; Library = 'libil2cpp.so' }
)
Add-Type -AssemblyName System.IO.Compression.FileSystem
foreach ($profile in $profiles) {
    $project = Join-Path $scratch $profile.Method
    $assets = Join-Path $project 'Assets'
    New-Item -ItemType Directory -Path $assets -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $source 'Editor'), (Join-Path $source 'Scripts') -Destination $assets -Recurse
    $log = Join-Path $project 'build.log'
    $arguments = "-batchmode -nographics -quit -projectPath `"$project`" -buildTarget Android -executeMethod DonorBuild.$($profile.Method) -logFile `"$log`""
    Write-Host "Building $($profile.Name). Unity log at $log"
    $run = Start-Process -FilePath $Editor -ArgumentList $arguments -WorkingDirectory $project -WindowStyle Hidden -PassThru
    $run.WaitForExit()
    $apk = Join-Path $project "out/$($profile.Name)"
    if ($run.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $apk -PathType Leaf)) {
        throw "Unity build failed with exit code $($run.ExitCode). See $log"
    }
    $zip = [System.IO.Compression.ZipFile]::OpenRead($apk)
    try {
        foreach ($name in @('AndroidManifest.xml', "lib/$($profile.Abi)/libunity.so", "lib/$($profile.Abi)/$($profile.Library)")) {
            $entry = $zip.GetEntry($name)
            if (-not $entry -or $entry.Length -eq 0) { throw "$apk is missing $name" }
        }
    } finally {
        $zip.Dispose()
    }
}

New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
foreach ($profile in $profiles) {
    $project = Join-Path $scratch $profile.Method
    Copy-Item -LiteralPath (Join-Path $project "out/$($profile.Name)") -Destination $OutputDirectory
    Copy-Item -LiteralPath (Join-Path $project 'build.log') -Destination (Join-Path $OutputDirectory "$($profile.Method).log")
}
Get-FileHash -LiteralPath ($profiles | ForEach-Object { Join-Path $OutputDirectory $_.Name })
