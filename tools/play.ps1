[CmdletBinding()]
param(
    [string]$Godot = $env:GODOT,
    [string]$Level = 'scenes/levels/demo/demo_level'
)

if (-not $Godot) {
    $Godot = Get-Process -Name 'Godot_v*' -ErrorAction SilentlyContinue |
        Select-Object -First 1 -ExpandProperty Path
}
if (-not $Godot) {
    $Godot = 'godot'
}

$command = Get-Command -Name $Godot -CommandType Application -ErrorAction SilentlyContinue |
    Select-Object -First 1
if (-not $command) {
    Write-Error 'Godot executable not found. Pass its full path with -Godot or set GODOT.'
    exit 1
}

$projectPath = Split-Path -Parent $PSScriptRoot
$gameArgs = @('--path', '.', '--', ('"--level={0}"' -f $Level))
Start-Process -FilePath $command.Source -WorkingDirectory $projectPath -ArgumentList $gameArgs -ErrorAction Stop
