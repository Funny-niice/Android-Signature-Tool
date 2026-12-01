param(
    [Parameter(Mandatory = $true)][string]$SdkDir,
    [string]$JdkHome = $env:JAVA_HOME,
    [switch]$KeepArtifacts
)
$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'apk_tool.ps1')
$sourceRoot = $script:Root
$runRoot = Join-Path ([IO.Path]::GetTempPath()) ('apk-integration-' + [guid]::NewGuid().ToString('N'))
$work = Join-Path $runRoot ([string][char]0x6E38 + [char]0x620F + ' !%PATH%&=')
New-Item -ItemType Directory -Path $work -Force | Out-Null
$script:Root = $work
$script:LogFile = Join-Path $work 'integration.log'
$script:Secrets = @('Test !%PATH%&=123' + [char]0x6D4B + [char]0x8BD5)
$oldPassword = $env:APK_TEST_PASSWORD
$env:APK_TEST_PASSWORD = $script:Secrets[0]
function Assert($Condition, [string]$Message) { if (-not $Condition) { throw $Message } }
$succeeded = $false
try {
    foreach ($directory in @('tools', 'framework', 'output', 'temp')) {
        New-Item -ItemType Directory -Path (Join-Path $work $directory) | Out-Null
    }
    foreach ($name in @('apk_tool.ps1', 'apk_tool.bat', 'apk_tool_core.bat', 'ui_zh.ps1', 'tools\apktool.jar', 'tools\zipalign.exe', 'framework\1.apk')) {
        Copy-Item -LiteralPath (Join-Path $sourceRoot $name) -Destination (Join-Path $work $name)
    }
    $buildTools = Join-Path $SdkDir 'build-tools\29.0.2'
    $manifest = @'
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="org.example.signaturetooltest" android:versionCode="1" android:versionName="1.0">
  <uses-sdk android:minSdkVersion="21" android:targetSdkVersion="28"/>
  <application android:label="Signature Tool Test">
    <activity android:name=".MainActivity" android:exported="true">
      <intent-filter><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.LAUNCHER"/></intent-filter>
    </activity>
  </application>
</manifest>
'@
    [IO.File]::WriteAllText((Join-Path $work 'AndroidManifest.xml'), $manifest)
    $seed = Join-Path $work 'sample.apk'
    Invoke-Tool "$buildTools\aapt.exe" @('package', '-f', '-M', "$work\AndroidManifest.xml", '-I', "$SdkDir\platforms\android-28\android.jar", '-F', $seed)
    $keystore = Join-Path $work 'test!%PATH%&=.keystore'
    Invoke-Tool "$JdkHome\bin\keytool.exe" @('-genkeypair', '-alias', 'test', '-keyalg', 'RSA', '-keysize', '2048', '-validity', '2', '-dname', 'CN=Signature Tool Test', '-keystore', $keystore, '-storepass:env', 'APK_TEST_PASSWORD', '-keypass:env', 'APK_TEST_PASSWORD', '-noprompt')
    Invoke-Tool "$JdkHome\bin\keytool.exe" @('-exportcert', '-alias', 'test', '-keystore', $keystore, '-storepass:env', 'APK_TEST_PASSWORD', '-file', "$work\test.der")
    $certificateHash = (Get-FileHash -LiteralPath "$work\test.der" -Algorithm SHA256).Hash
    $configLines = @("SDK_DIR=$SdkDir", 'BUILD_TOOLS_VERSION=29.0.2', "V1_JARSIGNER_PATH=$JdkHome\bin\jarsigner.exe")
    foreach ($mode in 1..3) {
        $configLines += @("V${mode}_KEYSTORE_PATH=$keystore", "V${mode}_KEYSTORE_ALIAS=test", "V${mode}_KEYSTORE_PASSWORD=$env:APK_TEST_PASSWORD", "V${mode}_KEY_PASSWORD=")
    }
    [IO.File]::WriteAllLines((Join-Path $work 'config.ini'), $configLines, [Text.UTF8Encoding]::new($false))
    Read-Configuration
    Assert ((Check-Dependencies) -eq 0) 'Dependency check failed'
    $seedHash = (Get-FileHash -LiteralPath $seed).Hash
    $decoded = Decode-Apk $seed
    $smaliDirectory = Join-Path $decoded 'smali\org\example\signaturetooltest'
    New-Item -ItemType Directory -Path $smaliDirectory -Force | Out-Null
    $smali = @'
.class public Lorg/example/signaturetooltest/MainActivity;
.super Landroid/app/Activity;
.method public constructor <init>()V
    .locals 0
    invoke-direct {p0}, Landroid/app/Activity;-><init>()V
    return-void
.end method
.method public onCreate(Landroid/os/Bundle;)V
    .locals 0
    invoke-super {p0, p1}, Landroid/app/Activity;->onCreate(Landroid/os/Bundle;)V
    return-void
.end method
'@
    [IO.File]::WriteAllText((Join-Path $smaliDirectory 'MainActivity.smali'), $smali)
    Invoke-Tool "$work\apk_tool.bat" @('--check')
    Invoke-Tool "$work\apk_tool.bat" @('--help')
    $menuStart = New-Object Diagnostics.ProcessStartInfo
    $menuStart.FileName = (Get-Command powershell.exe).Source
    $menuStart.Arguments = '-NoProfile -ExecutionPolicy Bypass -File "' + $work + '\apk_tool.ps1"'
    $menuStart.UseShellExecute = $false
    $menuStart.CreateNoWindow = $true
    $menuStart.RedirectStandardInput = $true
    $menuStart.RedirectStandardOutput = $true
    $menuStart.RedirectStandardError = $true
    $menu = [Diagnostics.Process]::Start($menuStart)
    try {
        $menu.StandardInput.Write('5')
        $menu.StandardInput.Flush()
        if (-not $menu.WaitForExit(15000)) { $menu.Kill(); throw 'Menu did not exit' }
        Assert ($menu.ExitCode -eq 0) 'Menu smoke test failed'
        Assert ($menu.StandardOutput.ReadToEnd().Contains('1.')) 'Menu was not displayed'
    } finally { $menu.Dispose() }
    Invoke-Tool "$work\apk_tool.bat" @('--build', $decoded)
    $rebuilt = Join-Path $work 'output\sample_rebuilt.apk'
    Assert (Test-Path -LiteralPath $rebuilt -PathType Leaf) 'CLI did not build short output name'
    $rebuiltHash = (Get-FileHash -LiteralPath $rebuilt).Hash
    foreach ($mode in 1..3) {
        Invoke-Tool "$work\apk_tool.bat" @("--sign-v$mode", $rebuilt)
        $signed = Join-Path $work "output\sample_signed_v$mode.apk"
        Assert (Test-Path -LiteralPath $signed -PathType Leaf) "Missing V$mode output"
        Invoke-Tool "$buildTools\zipalign.exe" @('-c', '-v', '4', $signed)
        $verification = & "$JdkHome\bin\java.exe" -jar "$buildTools\lib\apksigner.jar" verify --verbose --print-certs $signed 2>&1
        Assert ($LASTEXITCODE -eq 0) "Independent V$mode verification failed"
        $text = $verification -join [Environment]::NewLine
        Assert ($text -match 'Verified using v1 scheme.*true') "Missing V1 in mode $mode"
        if ($mode -ge 2) { Assert ($text -match 'Verified using v2 scheme.*true') "Missing V2 in mode $mode" }
        if ($mode -eq 3) { Assert ($text -match 'Verified using v3 scheme.*true') 'Missing V3' }
        if ($mode -eq 1) { Assert ($text -notmatch 'Verified using v2 scheme.*true') 'Unexpected V2 signature' }
        if ($mode -le 2) { Assert ($text -notmatch 'Verified using v3 scheme.*true') 'Unexpected V3 signature' }
        Assert ($text -match [regex]::Escape($certificateHash)) 'Signing certificate differs from test certificate'
        [IO.File]::WriteAllText((Join-Path $work "verify-v$mode.txt"), $text)
    }
    $firstSigned = Join-Path $work 'output\sample_signed_v2.apk'
    $firstHash = (Get-FileHash -LiteralPath $firstSigned).Hash
    Invoke-Tool "$work\apk_tool.bat" @('--sign-v2', $firstSigned)
    Assert (Test-Path -LiteralPath "$work\output\sample_signed_v2_1.apk") 'Repeated signing name grew'
    Assert ((Get-FileHash -LiteralPath $firstSigned).Hash -eq $firstHash) 'Existing signed APK overwritten'
    Assert ((Get-FileHash -LiteralPath $seed).Hash -eq $seedHash) 'Original APK changed'
    Assert ((Get-FileHash -LiteralPath $rebuilt).Hash -eq $rebuiltHash) 'Rebuilt input changed'
    Assert (@(Get-ChildItem -LiteralPath "$work\temp").Count -eq 0) 'Signing temp not cleaned'
    $badConfig = $configLines -replace [regex]::Escape($env:APK_TEST_PASSWORD), 'wrong-password'
    [IO.File]::WriteAllLines((Join-Path $work 'config.ini'), $badConfig)
    $failed = $false
    try { Invoke-Tool "$work\apk_tool.bat" @('--sign-v2', $rebuilt) } catch { $failed = $true }
    Assert $failed 'Wrong password returned success'
    [IO.File]::WriteAllLines((Join-Path $work 'config.ini'), $configLines)
    [IO.File]::WriteAllText((Join-Path $work 'invalid.apk'), 'not an APK')
    $failed = $false
    try { Invoke-Tool "$work\apk_tool.bat" @('--sign-v1', "$work\invalid.apk") } catch { $failed = $true }
    Assert $failed 'Invalid APK returned success'
    # Inject actual child-process failures after validating a genuine input APK.
    $alignFailure = Join-Path $work 'align-failure.bat'
    [IO.File]::WriteAllText($alignFailure, "@echo off`r`nexit /b 6`r`n")
    $verifyFailure = Join-Path $work 'verify-failure.bat'
    $verifyFailureScript = @'
@echo off
if /i "%~1"=="verify" exit /b 8
:scan
if "%~1"=="" exit /b 9
if "%~1"=="--out" goto output
shift
goto scan
:output
shift
echo candidate > "%~1"
exit /b 0
'@
    [IO.File]::WriteAllText($verifyFailure, $verifyFailureScript.Replace("`r", '').Replace("`n", "`r`n"))
    $failureCases = @(
        @('--sign-v1', 'V1_JARSIGNER_PATH=missing.exe'),
        @('--sign-v2', 'V2_APKSIGNER_PATH=missing.bat'),
        @('--check', 'V3_APKSIGNER_PATH=missing.bat'),
        @('--sign-v2', "ZIPALIGN_PATH=$alignFailure"),
        @('--sign-v2', "V2_APKSIGNER_PATH=$verifyFailure")
    )
    foreach ($case in $failureCases) {
        [IO.File]::WriteAllLines((Join-Path $work 'config.ini'), @($configLines) + @($case[1]))
        $outputsBefore = @(Get-ChildItem -LiteralPath "$work\output" -File | ForEach-Object Name)
        $failed = $false
        $callArguments = if ($case[0] -eq '--check') { @('--check') } else { @($case[0], $rebuilt) }
        try { Invoke-Tool "$work\apk_tool.bat" $callArguments } catch { $failed = $true }
        Assert $failed "Failure returned success: $($case[1])"
        $outputsAfter = @(Get-ChildItem -LiteralPath "$work\output" -File | ForEach-Object Name)
        Assert (-not (Compare-Object $outputsBefore $outputsAfter)) 'Failed signing left an output APK'
    }
    [IO.File]::WriteAllLines((Join-Path $work 'config.ini'), $configLines)
    $failureLog = [IO.File]::ReadAllText($script:LogFile)
    Assert ($failureLog.Contains('(exit 6)')) 'Alignment failure did not reach child exit 6'
    Assert ($failureLog.Contains('(exit 8)')) 'Verification failure did not reach child exit 8'
    Assert (@(Get-ChildItem -LiteralPath "$work\temp").Count -eq 0) 'Failed signing temp not cleaned'
    foreach ($log in Get-ChildItem -LiteralPath $work -Filter *.log -Recurse) {
        Assert (-not ([IO.File]::ReadAllText($log.FullName)).Contains($env:APK_TEST_PASSWORD)) 'Password leaked'
    }
    Write-Output 'PASS: real decode/build, V1/V2/V3 independent verification, CLI failures, repeat signing, input hashes, cleanup and secret checks.'
    $succeeded = $true
} finally {
    $env:APK_TEST_PASSWORD = $oldPassword
    if ($KeepArtifacts -or -not $succeeded) {
        Write-Host "ARTIFACTS=$work"
    } else {
        $tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
        $resolved = [IO.Path]::GetFullPath($runRoot)
        if ([IO.Path]::GetDirectoryName($resolved) -ne $tempRoot -or [IO.Path]::GetFileName($resolved) -notmatch '^apk-integration-[0-9a-f]{32}$') {
            throw 'Unsafe integration test cleanup path'
        }
        Remove-Item -LiteralPath $resolved -Recurse -Force
        Write-Output 'CLEANED: integration test artifacts and disposable certificate.'
    }
}
