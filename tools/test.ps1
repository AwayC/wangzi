[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Filter,

    [string]$Godot = $env:GODOT
)

if (-not $Godot) {
    $Godot = 'godot'
}

$godotCommand = Get-Command -Name $Godot -CommandType Application -ErrorAction SilentlyContinue |
    Select-Object -First 1
if (-not $godotCommand) {
    Write-Error 'Godot executable not found. Use -Godot with its full path, set GODOT, or add godot to PATH.'
    exit 1
}

$godotExe = $godotCommand.Source
# Godot's Windows console launcher waits for the process and forwards its output.
if ($godotExe.EndsWith('.exe', [StringComparison]::OrdinalIgnoreCase)) {
    $consoleExe = $godotExe.Substring(0, $godotExe.Length - 4) + '_console.exe'
    if (Test-Path -LiteralPath $consoleExe -PathType Leaf) {
        $godotExe = $consoleExe
    }
}

$projectPath = Split-Path -Parent $PSScriptRoot
$commonArgs = @('--headless', '--path', $projectPath)
$scriptErrors = 'SCRIPT ERROR|Parse Error'
# Capture native stderr as output on both Windows PowerShell and PowerShell 7.
$ErrorActionPreference = 'Continue'
$PSNativeCommandUseErrorActionPreference = $false

$importOutput = & $godotExe @commonArgs --import 2>&1
$importExit = $LASTEXITCODE
if ($importExit -ne 0 -or ($importOutput -match $scriptErrors)) {
    $importOutput | ForEach-Object { [string]$_ }
    Write-Error 'Godot import failed.'
    exit 1
}

$testArgs = @('--script', 'res://tools/run_tests.gd')
if ($Filter) {
    $testArgs += @('--', "--filter=$Filter")
}
$testOutput = & $godotExe @commonArgs @testArgs 2>&1
$testExit = $LASTEXITCODE
if ($testExit -ne 0 -or ($testOutput -match $scriptErrors)) {
    $testOutput | ForEach-Object { [string]$_ }
    Write-Error 'Tests failed.'
    exit 1
}
$testOutput | ForEach-Object { [string]$_ } | Select-String -Pattern '^(PASS|FAIL|RESULT|     - )' |
    ForEach-Object { $_.Line }

if (-not $Filter -and (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'validate_assets.gd') -PathType Leaf)) {
    $validationOutput = & $godotExe @commonArgs --script res://tools/validate_assets.gd 2>&1
    $validationExit = $LASTEXITCODE
    if ($validationExit -ne 0 -or ($validationOutput -match $scriptErrors)) {
        $validationOutput | ForEach-Object { [string]$_ }
        Write-Error 'Asset validation failed.'
        exit 1
    }
    $validationOutput | ForEach-Object { [string]$_ } | Select-String -Pattern '^(OK|ERR|RESULT)' |
        ForEach-Object { $_.Line }
}

Write-Output 'All checks passed.'
