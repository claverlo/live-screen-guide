# Move the live arrow. X/Y are pixel coordinates in screen.png. Returns instantly.
#   point.ps1 -X 640 -Y 120 -Label "Click File" -Speak
#   point.ps1 -Clear
param([int]$X, [int]$Y, [string]$Label = 'Click here', [switch]$Speak, [switch]$Clear)
$dir = $PSScriptRoot
$f = "$dir\target.json"
if ($Clear) { Remove-Item $f -ErrorAction SilentlyContinue; 'arrow cleared'; return }
$info = Get-Content "$dir\screen.json" -Raw | ConvertFrom-Json
@{
    x = [int]($X / $info.scale); y = [int]($Y / $info.scale)
    label = $Label; speak = [bool]$Speak
} | ConvertTo-Json -Compress | Set-Content $f -Encoding UTF8
"arrow -> ($X, $Y) '$Label'"
