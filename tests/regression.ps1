$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'apk_tool.ps1')
$scratch = Join-Path ([IO.Path]::GetTempPath()) ('apk-regression-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $scratch | Out-Null
$oldHome = $env:ANDROID_HOME
$oldSdk = $env:ANDROID_SDK_ROOT
$oldJava = $env:JAVA_HOME
$oldPath = $env:PATH
function Assert($Condition, [string]$Message) { if (-not $Condition) { throw $Message } }
function Assert-Throws([scriptblock]$Action, [string]$Message) {
    $thrown = $false
    try { & $Action } catch { $thrown = $true }
    Assert $thrown $Message
}
try {
    $script:Root = $scratch
    $script:LogFile = Join-Path $scratch 'test.log'
    foreach ($folder in @('output', 'temp', 'tools', 'framework')) { New-Item -ItemType Directory -Path (Join-Path $scratch $folder) | Out-Null }
    $secret = 'pw !%PATH%&=abc' + [char]0x6D4B + [char]0x8BD5
    [IO.File]::WriteAllText((Join-Path $scratch 'config.ini'), ("V1_KEYSTORE_PASSWORD=$secret" + [Environment]::NewLine + 'V1_KEY_PASSWORD==start=end'))
    Read-Configuration
    Assert ($script:Config.V1_KEYSTORE_PASSWORD -ceq $secret) 'Password characters changed'
    Assert ($script:Config.V1_KEY_PASSWORD -ceq '=start=end') 'Leading equals changed'
    Write-Log "Fake tool echoed $secret"
    Assert (-not ([IO.File]::ReadAllText($script:LogFile)).Contains($secret)) 'Password leaked to log'
    $cases = @(
        @('app', 'app'), @('app_decoded', 'app'),
        @('app_decoded_2_rebuilt_signed_v3_4', 'app'),
        @('app_decoded_20261127_123456_789_rebuilt_20261127_123457_001_signed_v2_20261127_123458_002_1', 'app'),
        @('app_decoded_1234_5678_2', 'app'), @('my app.v2_signed_v1', 'my app.v2'),
        @(';app_rebuilt', ';app'), @('my & app_signed_v2', 'my & app'),
        @('my_decoded_notes', 'my_decoded_notes'), @('_decoded', '_decoded'),
        @(([string][char]0x6E38 + [char]0x620F + '!%PATH%&_rebuilt'), ([string][char]0x6E38 + [char]0x620F + '!%PATH%&'))
    )
    foreach ($case in $cases) { Assert ((Base-Name $case[0]) -ceq $case[1]) "Name changed: $($case[0])" }
    foreach ($name in @('app_rebuilt.apk', 'app_rebuilt_1.apk')) { New-Item -ItemType File -Path (Join-Path $scratch "output\$name") | Out-Null }
    New-Item -ItemType Directory -Path (Join-Path $scratch 'output\app_decoded') | Out-Null
    Assert ((Unique-Output 'app_rebuilt.apk') -eq "$scratch\output\app_rebuilt_2.apk") 'File collision'
    Assert ((Unique-Output 'app_decoded' $true) -eq "$scratch\output\app_decoded_1") 'Directory collision'
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    Add-Type -AssemblyName System.IO.Compression
    $badApk = Join-Path $scratch 'raw-manifest.apk'
    $zip = [IO.Compression.ZipFile]::Open($badApk, [IO.Compression.ZipArchiveMode]::Create)
    try {
        $writer = New-Object IO.StreamWriter($zip.CreateEntry('AndroidManifest.xml').Open())
        try { $writer.Write('<manifest/>') } finally { $writer.Dispose() }
    } finally { $zip.Dispose() }
    Assert-Throws { Require-Apk $badApk } 'Raw XML manifest accepted as APK'
    $script:Config = @{ SDK_DIR = 'sdk' }
    foreach ($version in @('9.0.0', '35.0.0', '36.0.0-rc1')) {
        $folder = Join-Path $scratch "sdk\build-tools\$version"
        New-Item -ItemType Directory -Path $folder -Force | Out-Null
        New-Item -ItemType File -Path "$folder\zipalign.exe", "$folder\apksigner.bat" | Out-Null
    }
    $tools = Resolve-BuildTools 2
    Assert ($tools.Apksigner -like '*\35.0.0\apksigner.bat') 'Numeric/stable version selection'
    New-Item -ItemType File -Path "$scratch\chosen.exe", "$scratch\chosen.bat" | Out-Null
    $script:Config.ZIPALIGN_PATH = 'chosen.exe'
    $script:Config.V2_APKSIGNER_PATH = 'chosen.bat'
    $tools = Resolve-BuildTools 2
    Assert ($tools.Zipalign -eq "$scratch\chosen.exe" -and $tools.Apksigner -eq "$scratch\chosen.bat") 'Explicit tools overwritten'
    $script:Config.V2_APKSIGNER_PATH = 'missing.bat'
    Assert-Throws { Resolve-BuildTools 2 } 'Invalid signer path accepted'
    $script:Config.V1_JARSIGNER_PATH = 'missing.exe'
    Assert-Throws { Resolve-Jarsigner } 'Invalid jarsigner path accepted'
    $env:ANDROID_HOME = "$scratch\missing-sdk"
    $env:ANDROID_SDK_ROOT = ''
    $env:JAVA_HOME = ''
    $env:PATH = "$env:SystemRoot\System32"
    $script:Config = @{}
    New-Item -ItemType File -Path "$scratch\tools\zipalign.exe", "$scratch\tools\apktool.jar" | Out-Null
    Assert-Throws { Resolve-BuildTools 2 } 'Missing apksigner accepted'
    Assert-Throws { Resolve-Jarsigner } 'Missing jarsigner accepted'
    Assert ((Check-Dependencies) -eq 1) 'Missing dependencies reported success'
    # A real child process verifies nonzero failures and safe batch argument forwarding.
    $env:PATH = $oldPath
    $env:JAVA_HOME = $oldJava
    $fake = Join-Path $scratch 'echo !%PATH%&=.bat'
    [IO.File]::WriteAllText($fake, "@echo off" + [Environment]::NewLine + 'echo "%~1"' + [Environment]::NewLine + 'exit /b 7')
    Assert-Throws { Invoke-Tool $fake @('arg!%PATH%&=value') } 'Child failure reported success'
    Assert (([IO.File]::ReadAllText($script:LogFile)).Contains('arg!%PATH%&=value')) 'Batch argument characters changed'
    $env:ANDROID_HOME = ''
    $env:ANDROID_SDK_ROOT = ''
    $script:Config = @{ V1_JARSIGNER_PATH = "$env:JAVA_HOME\bin\jarsigner.exe"; V2_APKSIGNER_PATH = "$scratch\chosen.bat"; V3_APKSIGNER_PATH = "$scratch\chosen.bat" }
    Assert ((Check-Dependencies) -eq 0) 'Complete dependencies rejected'
    Write-Output 'PASS: configuration, secrets, 11 names, collisions, tool priority, versions, missing dependencies, child failures and batch arguments.'
} finally {
    $env:ANDROID_HOME = $oldHome
    $env:ANDROID_SDK_ROOT = $oldSdk
    $env:JAVA_HOME = $oldJava
    $env:PATH = $oldPath
    $tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
    if (-not ([IO.Path]::GetFullPath($scratch)).StartsWith($tempRoot, [StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe test cleanup path' }
    Remove-Item -LiteralPath $scratch -Recurse -Force
}
