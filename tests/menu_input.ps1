$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$scratch = Join-Path ([IO.Path]::GetTempPath()) ('apk-menu-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $scratch | Out-Null
$oldEngine = $env:APK_MENU_TEST_ENGINE
try {
    $env:APK_MENU_TEST_ENGINE = Join-Path $root 'apk_tool.ps1'
    $child = @'
. $env:APK_MENU_TEST_ENGINE
function UI { param($Key, $Value) }
function Read-Host { return 'fake.apk' }
function Decode-Apk { param($Path, [switch]$OpenOutput) if (-not $OpenOutput) { throw 'Menu must open decoded output' }; Write-Host 'DECODE'; return 'decoded' }
function Build-Apk { param($Path) Write-Host 'BUILD' }
function Sign-Apk { param($Path, $Mode) Write-Host "SIGN:$Mode" }
function Check-Dependencies { Write-Host 'CHECK'; return 0 }
Show-Menu
'@
    $childPath = Join-Path $scratch 'child.ps1'
    [IO.File]::WriteAllText($childPath, $child)
    $cases = @(
        @('5', ''), @('x25', 'BUILD'), @('1y5', 'DECODE', 'BUILD'),
        @('1n5', 'DECODE'), @('315', 'SIGN:1'), @('325', 'SIGN:2'),
        @('335', 'SIGN:3'), @('345', ''), @('45', 'CHECK')
    )
    foreach ($case in $cases) {
        $start = New-Object Diagnostics.ProcessStartInfo
        $start.FileName = (Get-Command powershell.exe).Source
        $start.Arguments = '-NoProfile -ExecutionPolicy Bypass -File "' + $childPath + '"'
        $start.UseShellExecute = $false
        $start.CreateNoWindow = $true
        $start.RedirectStandardInput = $true
        $start.RedirectStandardOutput = $true
        $start.RedirectStandardError = $true
        $process = [Diagnostics.Process]::Start($start)
        try {
            # Keep stdin open and send no newline: Read-Host would block here.
            $process.StandardInput.Write($case[0])
            $process.StandardInput.Flush()
            if (-not $process.WaitForExit(10000)) { $process.Kill(); throw "Menu waited for Enter: $($case[0])" }
            $output = $process.StandardOutput.ReadToEnd()
            if ($process.ExitCode -ne 0) { throw $process.StandardError.ReadToEnd() }
            foreach ($expected in $case[1..($case.Count - 1)]) {
                if (-not $output.Contains($expected)) { throw "Missing $expected for $($case[0])" }
            }
            if ($case[0] -eq '1n5' -and $output.Contains('BUILD')) { throw 'N triggered a build' }
            if ($case[0] -eq '345' -and $output.Contains('SIGN:')) { throw 'Return triggered signing' }
        } finally { $process.Dispose() }
    }
    Write-Output 'PASS: 9 menu cases without Enter, including main menu, signing, return, Y/N and invalid keys.'
} finally {
    $env:APK_MENU_TEST_ENGINE = $oldEngine
    $tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
    if (-not ([IO.Path]::GetFullPath($scratch)).StartsWith($tempRoot, [StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe test cleanup path' }
    Remove-Item -LiteralPath $scratch -Recurse -Force
}
