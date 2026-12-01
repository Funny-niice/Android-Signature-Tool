param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Arguments)
$ErrorActionPreference = 'Stop'
$script:Root = $PSScriptRoot
$script:Config = @{}
$script:Secrets = @()
$script:LogFile = $null

function Write-Log([string]$Text) {
    foreach ($secret in $script:Secrets) { if ($secret) { $Text = $Text.Replace($secret, '[REDACTED]') } }
    if ($script:LogFile) { Add-Content -LiteralPath $script:LogFile -Value ("[{0:yyyy-MM-dd HH:mm:ss}] {1}" -f (Get-Date), $Text) -Encoding UTF8 }
}
function Read-Configuration {
    $script:Config = @{}
    $path = Join-Path $script:Root 'config.ini'
    if (Test-Path -LiteralPath $path -PathType Leaf) {
        foreach ($line in [IO.File]::ReadAllLines($path)) {
            if ($line -match '^\s*[#;]' -or $line -notmatch '^([^=]+)=(.*)$') { continue }
            $script:Config[$Matches[1].Trim()] = $Matches[2]
        }
    }
    $script:Secrets = @($script:Config.Keys | Where-Object { $_ -match 'PASSWORD$' } | ForEach-Object { $script:Config[$_] } | Where-Object { $_ } | Sort-Object Length -Descending)
}
function Local-Path([string]$Path) {
    if (-not $Path) { return $null }
    if (-not [IO.Path]::IsPathRooted($Path)) { $Path = Join-Path $script:Root $Path }
    return [IO.Path]::GetFullPath($Path)
}
function Require-File([string]$Path, [string]$Name) {
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Missing $Name : $Path" }
    return $Path
}
function Find-Program([string]$Name) {
    $command = Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command) { return $command.Source }
}
function Resolve-Jarsigner {
    if ($script:Config.V1_JARSIGNER_PATH) { return Require-File (Local-Path $script:Config.V1_JARSIGNER_PATH) 'configured jarsigner' }
    $path = Find-Program 'jarsigner.exe'
    if (-not $path -and $env:JAVA_HOME) { $path = Join-Path $env:JAVA_HOME 'bin\jarsigner.exe' }
    return Require-File $path 'jarsigner.exe (PATH or JAVA_HOME)'
}
function Resolve-BuildTools([int]$Mode) {
    $zip = Local-Path $script:Config.ZIPALIGN_PATH
    $signer = Local-Path $script:Config["V${Mode}_APKSIGNER_PATH"]
    # An explicit invalid path must fail rather than silently select another tool.
    if ($zip) { $zip = Require-File $zip 'configured zipalign' }
    if ($signer) { $signer = Require-File $signer 'configured apksigner' }
    $sdkRoots = @(if ($script:Config.SDK_DIR) { Local-Path $script:Config.SDK_DIR } else { @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT) | Where-Object { $_ } })
    $needsBuildTools = -not $zip -or ($Mode -ge 2 -and -not $signer)
    if ($needsBuildTools -and $script:Config.SDK_DIR -and -not (Test-Path -LiteralPath $sdkRoots[0] -PathType Container)) {
        throw "Missing configured SDK_DIR: $($sdkRoots[0])"
    }
    $versionFound = $false
    foreach ($sdk in $sdkRoots) {
        if (-not $needsBuildTools) { break }
        $buildRoot = Join-Path $sdk 'build-tools'
        $versions = if ($script:Config.BUILD_TOOLS_VERSION) {
            @(Join-Path $buildRoot $script:Config.BUILD_TOOLS_VERSION)
        } elseif (Test-Path -LiteralPath $buildRoot -PathType Container) {
            @(Get-ChildItem -LiteralPath $buildRoot -Directory |
                Where-Object { $_.Name -match '^\d+\.\d+\.\d+(?:[- ].*)?$' } |
                Sort-Object @{Expression = { $_.Name -notmatch '[- ]' }; Descending = $true},
                    @{Expression = { [version](($_.Name -split '[- ]')[0]) }; Descending = $true}, Name |
                ForEach-Object FullName)
        } else { @() }
        foreach ($version in $versions) {
            if (Test-Path -LiteralPath $version -PathType Container) { $versionFound = $true }
            if (-not $zip -and (Test-Path -LiteralPath "$version\zipalign.exe" -PathType Leaf)) { $zip = "$version\zipalign.exe" }
            if (-not $signer -and (Test-Path -LiteralPath "$version\apksigner.bat" -PathType Leaf)) { $signer = "$version\apksigner.bat" }
            if ($zip -and $signer) { break }
        }
    }
    if ($needsBuildTools -and $script:Config.BUILD_TOOLS_VERSION -and -not $versionFound) {
        throw "Missing configured BUILD_TOOLS_VERSION: $($script:Config.BUILD_TOOLS_VERSION)"
    }
    if (-not $zip) { $zip = Find-Program 'zipalign.exe' }
    if (-not $signer) { $signer = Find-Program 'apksigner.bat' }
    if (-not $signer) { $signer = Find-Program 'apksigner.exe' }
    if (-not $zip) { $zip = Local-Path 'tools\zipalign.exe' }
    $zip = Require-File $zip 'zipalign (config, SDK, PATH, tools)'
    if ($Mode -ge 2) { $signer = Require-File $signer 'apksigner (config, SDK, PATH)' }
    return @{ Zipalign = $zip; Apksigner = $signer }
}
function Invoke-Tool([string]$Tool, [string[]]$ToolArguments) {
    Write-Log "Running: $([IO.Path]::GetFileName($Tool))"
    if ([IO.Path]::GetFileName($Tool) -ieq 'apksigner.bat') {
        # SDK launchers use CALL, which expands percent signs in paths a second time.
        $folder = Split-Path $Tool -Parent
        $jar = @("$folder\apksigner.jar", "$folder\lib\apksigner.jar", "$folder\..\framework\apksigner.jar") |
            Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
        if ($jar) {
            $Tool = Require-Java
            $ToolArguments = @('-Xmx1024M', '-Xss1m', '-jar', $jar) + $ToolArguments
        }
    }
    $oldPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $global:LASTEXITCODE = $null
    try {
        if ([IO.Path]::GetExtension($Tool) -in @('.bat', '.cmd')) {
            foreach ($value in (@($Tool) + @($ToolArguments))) {
                if ($value -match '["\r\n]') { throw 'Batch tool paths and arguments cannot contain double quotes or newlines.' }
            }
            # Expand environment placeholders once, with delayed expansion off; never CALL user data.
            $saved = @{ APK_TOOL_EXEC = $env:APK_TOOL_EXEC }
            $env:APK_TOOL_EXEC = $Tool
            $command = '""%APK_TOOL_EXEC%"'
            try {
                for ($i = 0; $i -lt $ToolArguments.Count; $i++) {
                    $key = "APK_TOOL_ARG_$i"
                    $saved[$key] = [Environment]::GetEnvironmentVariable($key)
                    [Environment]::SetEnvironmentVariable($key, $ToolArguments[$i])
                    $command += ' "%' + $key + '%"'
                }
                $command += '"'
                $lines = & $env:ComSpec /d /v:off /s /c $command 2>&1
                $rc = $global:LASTEXITCODE
            } finally {
                foreach ($key in $saved.Keys) { [Environment]::SetEnvironmentVariable($key, $saved[$key]) }
            }
        } else {
            $lines = & $Tool @ToolArguments 2>&1
            $rc = $global:LASTEXITCODE
        }
    } finally { $ErrorActionPreference = $oldPreference }
    if ($null -eq $rc) { $rc = 1 }
    foreach ($line in $lines) { Write-Log ([string]$line) }
    Write-Log "Exit code: $rc"
    if ($rc -ne 0) { throw "Tool failed: $([IO.Path]::GetFileName($Tool)) (exit $rc). See $script:LogFile" }
}
function Base-Name([string]$Name) {
    $base = $Name -replace '(?:_(?:decoded|rebuilt|signed_v[123])(?:_(?:\d{8}_\d{6}_\d{3}|\d+_\d+))?(?:_\d+)?)+$', ''
    if (-not $base) { return $Name }
    return $base
}
function Unique-Output([string]$Name, [bool]$Directory = $false) {
    $path = Join-Path $script:Root "output\$Name"
    $base = if ($Directory) { $path } else { Join-Path (Split-Path $path) ([IO.Path]::GetFileNameWithoutExtension($path)) }
    $extension = if ($Directory) { '' } else { [IO.Path]::GetExtension($path) }
    for ($i = 1; Test-Path -LiteralPath $path; $i++) { $path = "${base}_$i$extension" }
    return $path
}
function Apktool-Path {
    $path = if ($script:Config.APKTOOL_JAR) { Local-Path $script:Config.APKTOOL_JAR } else { Local-Path 'tools\apktool.jar' }
    if (-not (Test-Path -LiteralPath "$script:Root\framework" -PathType Container)) { throw 'Missing local framework directory.' }
    return Require-File $path 'Apktool JAR'
}
function Require-Java {
    $path = Find-Program 'java.exe'
    if (-not $path -and $env:JAVA_HOME) { $path = Join-Path $env:JAVA_HOME 'bin\java.exe' }
    return Require-File $path 'java.exe (PATH or JAVA_HOME)'
}
function Normalize-InputPath([string]$Path) {
    return [IO.Path]::GetFullPath($Path.Trim().Trim('"'))
}
function Require-Apk([string]$Path) {
    $null = Require-File $Path 'APK'
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead($Path)
    try {
        $manifest = $zip.GetEntry('AndroidManifest.xml')
        if (-not $manifest) { throw 'APK has no AndroidManifest.xml.' }
        $stream = $manifest.Open()
        try {
            $header = New-Object byte[] 4
            if ($stream.Read($header, 0, 4) -ne 4 -or [BitConverter]::ToUInt32($header, 0) -ne 0x00080003) {
                throw 'APK has an invalid binary AndroidManifest.xml. Check the Apktool build log.'
            }
        } finally { $stream.Dispose() }
    } finally { $zip.Dispose() }
}
function Decode-Apk([string]$InputPath, [switch]$OpenOutput) {
    $inputFile = Require-File (Normalize-InputPath $InputPath) 'input APK'
    $jar = Apktool-Path
    $output = Unique-Output ((Base-Name ([IO.Path]::GetFileNameWithoutExtension($inputFile))) + '_decoded') $true
    Invoke-Tool (Require-Java) @('-jar', $jar, 'd', '-p', "$script:Root\framework", '-o', $output, $inputFile)
    if (-not (Test-Path -LiteralPath $output -PathType Container)) { throw 'Apktool returned success without a decoded directory.' }
    Write-Host "Decoded: $output"
    if ($OpenOutput) { Start-Process explorer.exe -ArgumentList ('"' + $output + '"') }
    return $output
}
function Build-Apk([string]$InputPath) {
    $directory = Normalize-InputPath $InputPath
    $root = [IO.Path]::GetPathRoot($directory)
    if ($directory.Length -gt $root.Length) { $directory = $directory.TrimEnd('\') }
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { throw "Missing input directory: $directory" }
    $jar = Apktool-Path
    $name = if ($directory -eq $root) { 'root' } else { Split-Path $directory -Leaf }
    $output = Unique-Output ((Base-Name $name) + '_rebuilt.apk')
    $stage = $null
    try {
        $buildDirectory = $directory
        $framework = "$script:Root\framework"
        $buildOutput = $output
        if (($directory + $framework + $output) -match '[^\x00-\x7f]') {
            # Apktool 2.7's bundled Windows aapt cannot open some Unicode paths.
            $stageRoot = [IO.Path]::GetTempPath()
            if ($stageRoot -match '[^\x00-\x7f]') { $stageRoot = $env:PUBLIC }
            if (-not $stageRoot -or $stageRoot -match '[^\x00-\x7f]') { throw 'Apktool requires an ASCII temporary directory for this build.' }
            $stage = Join-Path $stageRoot ('apk-build-' + [guid]::NewGuid().ToString('N'))
            New-Item -ItemType Directory -Path $stage -ErrorAction Stop | Out-Null
            $buildDirectory = Join-Path $stage 'project'
            $framework = Join-Path $stage 'framework'
            $buildOutput = Join-Path $stage 'built.apk'
            Copy-Item -LiteralPath $directory -Destination $buildDirectory -Recurse
            Copy-Item -LiteralPath "$script:Root\framework" -Destination $framework -Recurse
        }
        Invoke-Tool (Require-Java) @('-jar', $jar, 'b', '-p', $framework, '-o', $buildOutput, $buildDirectory)
        Require-Apk $buildOutput
        if ($stage) { Move-Item -LiteralPath $buildOutput -Destination $output }
    } finally {
        if ($stage) {
            if ([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($stage)) -ne [IO.Path]::GetFullPath($stageRoot).TrimEnd('\')) { throw 'Unsafe build temporary path.' }
            if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
        }
    }
    Write-Host "Built: $output"
    return $output
}
function Sign-Apk([string]$InputPath, [int]$Mode) {
    $inputFile = Require-File (Normalize-InputPath $InputPath) 'input APK'
    Require-Apk $inputFile
    $tools = Resolve-BuildTools $Mode
    $prefix = "V${Mode}_"
    $keystore = Require-File (Local-Path $script:Config["${prefix}KEYSTORE_PATH"]) 'keystore'
    $alias = $script:Config["${prefix}KEYSTORE_ALIAS"]
    $storePassword = $script:Config["${prefix}KEYSTORE_PASSWORD"]
    $keyPassword = $script:Config["${prefix}KEY_PASSWORD"]
    if (-not $alias -or -not $storePassword) { throw "Missing ${prefix}KEYSTORE_ALIAS or ${prefix}KEYSTORE_PASSWORD." }
    if (-not $keyPassword) { $keyPassword = $storePassword }
    if ($Mode -eq 1) { $jarsigner = Resolve-Jarsigner }
    $output = Unique-Output ((Base-Name ([IO.Path]::GetFileNameWithoutExtension($inputFile))) + "_signed_v$Mode.apk")
    $temp = Join-Path $script:Root ('temp\sign_' + [guid]::NewGuid().ToString('N'))
    $oldStore = $env:APK_TOOL_STORE_PASSWORD
    $oldKey = $env:APK_TOOL_KEY_PASSWORD
    try {
        New-Item -ItemType Directory -Path $temp -ErrorAction Stop | Out-Null
        $aligned = Join-Path $temp 'aligned.apk'
        $signed = Join-Path $temp 'signed.apk'
        $verified = Join-Path $temp 'verified.apk'
        $env:APK_TOOL_STORE_PASSWORD = $storePassword
        $env:APK_TOOL_KEY_PASSWORD = $keyPassword
        if ($Mode -eq 1) {
            Invoke-Tool $jarsigner @('-sigalg', 'SHA256withRSA', '-digestalg', 'SHA-256', '-keystore', $keystore, '-storepass:env', 'APK_TOOL_STORE_PASSWORD', '-keypass:env', 'APK_TOOL_KEY_PASSWORD', '-signedjar', $signed, $inputFile, $alias)
            Invoke-Tool $tools.Zipalign @('-v', '-p', '4', $signed, $verified)
            Invoke-Tool $jarsigner @('-verify', $verified)
        } else {
            Invoke-Tool $tools.Zipalign @('-v', '-p', '4', $inputFile, $aligned)
            $v3 = if ($Mode -eq 3) { 'true' } else { 'false' }
            Invoke-Tool $tools.Apksigner @('sign', '--ks', $keystore, '--ks-key-alias', $alias, '--ks-pass', 'env:APK_TOOL_STORE_PASSWORD', '--key-pass', 'env:APK_TOOL_KEY_PASSWORD', '--v1-signing-enabled', 'true', '--v2-signing-enabled', 'true', '--v3-signing-enabled', $v3, '--out', $verified, $aligned)
            Invoke-Tool $tools.Apksigner @('verify', '--verbose', '--print-certs', $verified)
        }
        $null = Require-File $verified 'signed APK'
        Move-Item -LiteralPath $verified -Destination $output
        Write-Host "Signed: $output"
        return $output
    } finally {
        $env:APK_TOOL_STORE_PASSWORD = $oldStore
        $env:APK_TOOL_KEY_PASSWORD = $oldKey
        # Only remove this invocation's GUID directory after checking the resolved parent.
        $parent = [IO.Path]::GetFullPath((Join-Path $script:Root 'temp')).TrimEnd('\')
        if ([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($temp)) -ne $parent) { throw 'Unsafe signing temporary path.' }
        if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
    }
}
function Check-Dependencies {
    $failed = $false
    $checks = [ordered]@{
        'Decode / build' = { $null = Require-Java; $null = Apktool-Path }
        'V1' = { $null = Resolve-BuildTools 1; $null = Resolve-Jarsigner }
        'V1 + V2' = { $null = Require-Java; $null = Resolve-BuildTools 2 }
        'V1 + V2 + V3' = { $null = Require-Java; $null = Resolve-BuildTools 3 }
    }
    foreach ($name in $checks.Keys) {
        try { & $checks[$name]; Write-Host "[OK] $name" } catch {
            $failed = $true
            Write-Host "[MISSING] $name : $($_.Exception.Message)"
            Write-Log "$name : $($_.Exception.Message)"
        }
    }
    if ($failed) { return 1 }
    return 0
}
function UI([string]$Key, [string]$Value = '') { & "$script:Root\ui_zh.ps1" $Key $Value }
function Read-Choice([string]$Choices) {
    while ($true) {
        if ([Console]::IsInputRedirected) {
            $character = [Console]::Read()
            if ($character -lt 0) { throw [IO.EndOfStreamException]::new('Menu input ended.') }
            $key = ([string][char]$character).ToUpperInvariant()
        } else {
            $key = ([string][Console]::ReadKey($true).KeyChar).ToUpperInvariant()
        }
        if ($Choices.Contains($key)) { Write-Host $key; return $key }
    }
}
function Show-Menu {
    while ($true) {
        UI main_menu
        UI log_file $script:LogFile
        UI menu_prompt
        try {
            switch (Read-Choice '12345') {
                '1' { UI decode_intro; $path = Read-Host; if ($path) {
                    $decoded = Decode-Apk $path -OpenOutput
                    UI build_now_prompt
                    if ((Read-Choice 'YN') -eq 'Y') { $null = Build-Apk $decoded }
                } }
                '2' { UI build_intro; $path = Read-Host; if ($path) { $null = Build-Apk $path } }
                '3' { UI sign_intro; $path = Read-Host; if ($path) {
                    UI sign_menu; UI sign_prompt; $mode = Read-Choice '1234'
                    if ($mode -in @('1', '2', '3')) { $null = Sign-Apk $path ([int]$mode) }
                } }
                '4' { $null = Check-Dependencies }
                '5' { return }
            }
        } catch {
            if ($_.Exception -is [IO.EndOfStreamException]) { throw }
            Write-Host "[ERROR] $($_.Exception.Message)"; Write-Log $_.Exception.Message
        }
    }
}
if ($MyInvocation.InvocationName -eq '.') { return }
try {
    foreach ($directory in @('output', 'logs', 'temp')) { [IO.Directory]::CreateDirectory((Join-Path $script:Root $directory)) | Out-Null }
    $script:LogFile = Join-Path $script:Root ('logs\' + (Get-Date -Format 'yyyyMMdd_HHmmss_fff') + '_' + [guid]::NewGuid().ToString('N').Substring(0, 6) + '.log')
    Read-Configuration
    Write-Log 'Session started'
    if (-not $Arguments.Count) { Show-Menu; exit 0 }
    $action = $Arguments[0]
    if ($action -eq '--check') { exit (Check-Dependencies) }
    if ($action -in @('--help', '-h')) { & "$script:Root\ui_zh.ps1" help 'apk_tool.bat' "$script:Root\output" $script:LogFile; exit 0 }
    if ($Arguments.Count -ne 2) { throw 'Expected an operation and one input path. Use --help.' }
    switch ($action) {
        '--decode' { $null = Decode-Apk $Arguments[1] }
        '--build' { $null = Build-Apk $Arguments[1] }
        '--sign-v1' { $null = Sign-Apk $Arguments[1] 1 }
        '--sign-v2' { $null = Sign-Apk $Arguments[1] 2 }
        '--sign-v3' { $null = Sign-Apk $Arguments[1] 3 }
        default { throw "Unknown operation: $action" }
    }
    Write-Log 'Session completed'
    exit 0
} catch {
    Write-Log $_.Exception.Message
    Write-Host "[ERROR] $($_.Exception.Message)"
    exit 1
}
