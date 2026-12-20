# One-off look at the screen (the live guide does this automatically). Saves screen.png + screen.json.
param([int]$MaxWidth = 1400, [switch]$NoGrid)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\common.ps1"
$full = [Guide]::Capture()
try { $scale = [Guide]::SaveShot($full, "$PSScriptRoot\screen.png", $MaxWidth, -not $NoGrid, -1, -1) } finally { $full.Dispose() }
Save-GuideInfo $PSScriptRoot $scale
"Saved $PSScriptRoot\screen.png (scale $([Math]::Round($scale, 4)))"
