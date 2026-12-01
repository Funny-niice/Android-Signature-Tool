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
    $script:Config.SDK_DIR = 'missing-sdk'
    $script:Config.BUILD_TOOLS_VERSION = 'missing-version'
    $null = Resolve-BuildTools 2
    $script:Config.Remove('ZIPALIGN_PATH')
    Assert-Throws { Resolve-BuildTools 2 } 'Invalid explicit SDK accepted'
    $script:Config.SDK_DIR = 'sdk'
    Assert-Throws { Resolve-BuildTools 2 } 'Invalid explicit version accepted'
    $script:Config.Remove('SDK_DIR')
    $script:Config.Remove('BUILD_TOOLS_VERSION')
    $script:Config.V2_APKSIGNER_PATH = 'missing.bat'
    Assert-Throws { Resolve-BuildTools 2 } 'Invalid signer path accepted'
    $script:Config.V1_JARSIGNER_PATH = 'missing.exe'
    Assert-Throws { Resolve-Jarsigner } 'Invalid jarsigner path accepted'
    $env:ANDROID_HOME = "$scratch\missing-sdk"
    $env:ANDROID_SDK_ROOT = ''
    $env:JAVA_HOME = ''
    $env:PATH = "$env:SystemRoot\System32"
    $javaHome = Join-Path $scratch 'jdk'
    New-Item -ItemType Directory -Path "$javaHome\bin" | Out-Null
    New-Item -ItemType File -Path "$javaHome\bin\java.exe" | Out-Null
    $env:JAVA_HOME = $javaHome
    Assert ((Require-Java) -eq "$javaHome\bin\java.exe") 'JAVA_HOME fallback failed'
    $env:JAVA_HOME = "$scratch\missing-jdk"
    Assert-Throws { Require-Java } 'Missing JAVA_HOME executable accepted'
    $env:JAVA_HOME = ''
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
    $safeBatch = Join-Path $scratch 'marker.cmd'
    $marker = Join-Path $scratch 'executed.txt'
    [IO.File]::WriteAllText($safeBatch, "@echo off`r`necho executed > `"$marker`"`r`n")
    foreach ($argument in @('bad"argument', "bad`rargument", "bad`nargument")) {
        Assert-Throws { Invoke-Tool $safeBatch @($argument) } 'Unsafe batch argument accepted'
        Assert (-not (Test-Path -LiteralPath $marker)) 'Unsafe batch was executed'
    }
    foreach ($tool in @('bad"tool.cmd', "bad`rtool.bat", "bad`ntool.cmd")) {
        Assert-Throws { Invoke-Tool $tool @('safe') } 'Unsafe batch path accepted'
    }
    $env:ANDROID_HOME = ''
    $env:ANDROID_SDK_ROOT = ''
    $script:Config = @{ V1_JARSIGNER_PATH = "$env:JAVA_HOME\bin\jarsigner.exe"; V2_APKSIGNER_PATH = "$scratch\chosen.bat"; V3_APKSIGNER_PATH = "$scratch\chosen.bat" }
    Assert ((Check-Dependencies) -eq 0) 'Complete dependencies rejected'
    # Exercise workflow entry points with deterministic tools and no user certificates.
    $inputApk = Join-Path $scratch 'sample.apk'
    [IO.File]::WriteAllText($inputApk, 'test APK')
    $project = Join-Path $scratch 'project'
    New-Item -ItemType Directory -Path $project | Out-Null
    Assert ((Normalize-InputPath ('  "' + $inputApk + '"  ')) -eq $inputApk) 'Quoted spaced path changed'
    $driveRoot = [IO.Path]::GetPathRoot($scratch)
    Assert ((Normalize-InputPath (' "' + $driveRoot + '" ')) -eq $driveRoot) 'Drive root changed'
    function Require-Java { return 'java.exe' }
    function Require-Apk { param($Path) }
    function Resolve-Jarsigner { return 'jarsigner.exe' }
    function Resolve-BuildTools { param($Mode) return @{ Zipalign = 'zipalign.exe'; Apksigner = 'apksigner.exe' } }
    $script:Opened = 0
    function Start-Process { param($FilePath, $ArgumentList) $script:Opened++ }
    $script:Calls = @()
    $script:FailVerify = $false
    function Invoke-Tool {
        param($Tool, $ToolArguments)
        $script:Calls += ,@($Tool, @($ToolArguments))
        $operation = $ToolArguments[0]
        if ($operation -in @('verify', '-verify')) {
            Assert (Test-Path -LiteralPath $ToolArguments[-1]) 'Verification candidate missing'
            if ($script:FailVerify) { throw 'Injected verification failure' }
            return
        }
        if ($operation -eq '-jar' -and $ToolArguments[2] -eq 'd') {
            New-Item -ItemType Directory -Path $ToolArguments[6] | Out-Null
            return
        }
        $outputIndex = [array]::IndexOf($ToolArguments, '-o')
        if ($outputIndex -lt 0) { $outputIndex = [array]::IndexOf($ToolArguments, '-signedjar') }
        if ($outputIndex -lt 0) { $outputIndex = [array]::IndexOf($ToolArguments, '--out') }
        $destination = if ($outputIndex -ge 0) { $ToolArguments[$outputIndex + 1] } else { $ToolArguments[-1] }
        [IO.File]::WriteAllText($destination, 'candidate')
    }
    $null = Decode-Apk ('  "' + $inputApk + '"  ')
    Assert ($script:Opened -eq 0) 'Default decode opened Explorer'
    $null = Decode-Apk $inputApk -OpenOutput
    Assert ($script:Opened -eq 1) 'Interactive decode did not open Explorer'
    $null = Build-Apk ('  "' + $project + '\"  ')
    $null = Build-Apk $driveRoot
    Assert ($script:Calls[-1][1][-1] -eq $driveRoot) 'Build stripped drive root separator'
    foreach ($mode in 1..3) {
        $script:Config = @{
            "V${mode}_KEYSTORE_PATH" = $inputApk
            "V${mode}_KEYSTORE_ALIAS" = 'test'
            "V${mode}_KEYSTORE_PASSWORD" = 'test-password'
        }
        $script:Calls = @()
        $script:FailVerify = $false
        $result = Sign-Apk ('  "' + $inputApk + '"  ') $mode
        Assert (Test-Path -LiteralPath $result) "V$mode output missing"
        $expected = if ($mode -eq 1) { 'jarsigner.exe,zipalign.exe,jarsigner.exe' } else { 'zipalign.exe,apksigner.exe,apksigner.exe' }
        Assert (($script:Calls | ForEach-Object { $_[0] }) -join ',' -eq $expected) "V$mode tool order incorrect"
        Assert ($script:Calls[-1][1][-1] -like "$scratch\temp\sign_*\verified.apk") 'Verification used final output'
        $hash = (Get-FileHash -LiteralPath $result).Hash
        $before = @(Get-ChildItem -LiteralPath "$scratch\output" | ForEach-Object Name)
        $script:FailVerify = $true
        Assert-Throws { Sign-Apk $inputApk $mode } "V$mode verification failure accepted"
        $after = @(Get-ChildItem -LiteralPath "$scratch\output" | ForEach-Object Name)
        Assert (-not (Compare-Object $before $after)) "V$mode failure left output"
        Assert ((Get-FileHash -LiteralPath $result).Hash -eq $hash) 'Existing signed APK changed'
        Assert (@(Get-ChildItem -LiteralPath "$scratch\temp").Count -eq 0) 'Signing temp left behind'
    }
    Write-Output 'PASS: configuration, paths, Java fallback, SDK validation, batch safety, decode UI, signing order, verified publication and cleanup.'
} finally {
    $env:ANDROID_HOME = $oldHome
    $env:ANDROID_SDK_ROOT = $oldSdk
    $env:JAVA_HOME = $oldJava
    $env:PATH = $oldPath
    $tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
    if (-not ([IO.Path]::GetFullPath($scratch)).StartsWith($tempRoot, [StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe test cleanup path' }
    Remove-Item -LiteralPath $scratch -Recurse -Force
}
