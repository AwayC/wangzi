[CmdletBinding()]
param(
    [string]$Godot = $env:GODOT,
    [ValidatePattern('^scenes/[A-Za-z0-9_/-]+$')]
    [string]$Level = 'scenes/levels/demo/demo_level',

    [ValidateRange(1, 65535)]
    [int]$Port = 7777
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
$commonArgs = @('--path', '.', '--resolution', '960x540')
$gameArgs = @('--', "--level=$Level", "--port=$Port")
if ($Level -eq 'scenes/levels/demo/demo_level') {
    $commonArgs += "res://$Level.tscn"
    $gameArgs += '--direct-level'
}

$hostGame = $null
$joinGame = $null
try {
    $hostArgs = $commonArgs + @('--position', '40,80') + $gameArgs + '--host'
    $hostGame = Start-Process -FilePath $command.Source -WorkingDirectory $projectPath -ArgumentList $hostArgs -PassThru -ErrorAction Stop
    Start-Sleep -Milliseconds 1500
    if ($hostGame.HasExited) {
        throw "The host game exited before the client started (exit code $($hostGame.ExitCode))."
    }

    $joinArgs = $commonArgs + @('--position', '1020,80') + $gameArgs + '--join=127.0.0.1'
    $joinGame = Start-Process -FilePath $command.Source -WorkingDirectory $projectPath -ArgumentList $joinArgs -PassThru -ErrorAction Stop
    while (-not $hostGame.HasExited -and -not $joinGame.HasExited) {
        Start-Sleep -Milliseconds 500
    }
    foreach ($game in @($hostGame, $joinGame)) {
        if ($game.HasExited -and $game.ExitCode -ne 0) {
            throw "A game process exited with code $($game.ExitCode)."
        }
    }
}
finally {
    foreach ($game in @($hostGame, $joinGame)) {
        if ($game -and -not $game.HasExited) {
            Stop-Process -InputObject $game -ErrorAction SilentlyContinue
        }
    }
}
