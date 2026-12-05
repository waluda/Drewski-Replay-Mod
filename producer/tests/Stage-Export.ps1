# Runs only the converter stages that need no Arma 3 install: decode the RPT, then build the
# mission stage. Prints the stage folder so a test can inspect the files it produced.
param([Parameter(Mandatory)][string]$Recording,[Parameter(Mandatory)][string]$Work,[int]$Session = 1)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\rpt\Load-Converter.ps1')
function Wait-Task($task) {
    while (!$task.Work.IsCompleted) { Start-Sleep -Milliseconds 100 }
    $task.Finish()
}
$decoded = Join-Path $Work 'decoded'
$decoder = New-Object Bellum.ReplayConverter
$decoder.RequestedSession = $Session
$decoder.Start($Recording,$decoded)
Wait-Task $decoder
$round = Get-ChildItem -LiteralPath $decoded -Filter '*.aar.gz' -File | Select-Object -First 1
if (!$round) { throw 'The decoder produced no round.' }
$exporter = New-Object Bellum.MissionExporter
$exporter.Start($round.FullName,(Join-Path $Work 'stage'),'')
Wait-Task $exporter
Write-Output ('STAGE=' + $exporter.Result)
