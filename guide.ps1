# LIVE GUIDE: long-running. Shows the arrow overlay (driven by target.json, written by point.ps1)
# and watches the screen. Prints one line per event (Claude's Monitor turns each into a wake-up):
#   WATCHING  - the app you're working in changed
#   CLICK     - you clicked (fresh screen.png saved ~1.2s later)
#   CHANGED   - the watched app's window changed and settled (fresh screen.png saved)
# Clicks in / changes to VS Code (this chat) are ignored so Claude doesn't wake itself up.
param([int]$MaxWidth = 1400)
$ErrorActionPreference = 'Stop'

# Only one live guide at a time: the newest chat takes over from any older one.
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -like '*guide.ps1*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

. "$PSScriptRoot\common.ps1"

$dir        = $PSScriptRoot
$targetFile = "$dir\target.json"
$ignored    = @('Code', 'powershell', 'pwsh', 'WindowsTerminal', 'Claude', 'bash', 'conhost')

function Emit([string]$s) {
    [Console]::Out.WriteLine(("[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $s))
    [Console]::Out.Flush()
}

$form = New-Object GuideOverlay

$script:tMtime       = $null
$script:wasDown      = [Guide]::LeftDown()
$script:pendingAt    = $null
$script:pendingWhy   = ''
$script:lastPoll     = Get-Date
$script:lastReport   = (Get-Date).AddSeconds(-10)
$script:watchHwnd    = [IntPtr]::Zero
$script:prevThumb    = $null
$script:reportedThumb = $null
$script:lastActive   = [datetime]::MinValue

# Only report clicks/changes while guiding: an arrow is up, or one was shown/clicked in the last 2 minutes.
function Is-Active { $form.HasTarget -or (((Get-Date) - $script:lastActive).TotalSeconds -lt 120) }

function Save-Now([System.Drawing.Bitmap]$full) {
    $mx = -1; $my = -1
    if ($form.HasTarget) { $mx = $form.TX; $my = $form.TY }
    $scale = [Guide]::SaveShot($full, "$dir\screen.png", $MaxWidth, $true, $mx, $my)
    Save-GuideInfo $dir $scale
    $script:reportedThumb = [Guide]::Thumb($full, [Guide]::WinRect($script:watchHwnd))
    $script:prevThumb = $script:reportedThumb
    $script:lastReport = Get-Date
}

function Load-Target {
    if (-not (Test-Path $targetFile)) {
        if ($form.HasTarget) { $form.HasTarget = $false; $form.Invalidate() }
        $script:tMtime = $null
        return
    }
    $m = (Get-Item $targetFile).LastWriteTimeUtc
    if ($m -eq $script:tMtime) { return }
    try { $t = Get-Content $targetFile -Raw -Encoding UTF8 | ConvertFrom-Json } catch { return }
    $script:tMtime = $m
    if ($null -ne $t.ix) {
        # coordinates given in screen.png pixels (fast path: Claude writes target.json directly)
        $sc = (Get-Content "$dir\screen.json" -Raw | ConvertFrom-Json).scale
        $form.TX = [int]($t.ix / $sc); $form.TY = [int]($t.iy / $sc)
    } else { $form.TX = [int]$t.x; $form.TY = [int]$t.y }
    $form.Label = [string]$t.label
    $form.HasTarget = $true
    $script:lastActive = Get-Date
    $script:targetThumb = $script:reportedThumb   # the screen Claude last looked at when choosing this spot
    $form.Invalidate()
    if ($t.speak -and $t.label) {
        try {
            if (-not $script:speaker) {
                Add-Type -AssemblyName System.Speech
                $script:speaker = New-Object System.Speech.Synthesis.SpeechSynthesizer
            }
            $script:speaker.SpeakAsyncCancelAll()
            $script:speaker.SpeakAsync(($t.label -replace '^\W+', '')) | Out-Null
        } catch {}
    }
}

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 50
$timer.Add_Tick({
    try {
        Load-Target

        # --- clicks ---
        $down = [Guide]::LeftDown()
        if ($down -and -not $script:wasDown) {
            $p = [System.Windows.Forms.Cursor]::Position
            $root = [Guide]::RootAt($p.X, $p.Y)
            $proc = [Guide]::ProcName($root)
            $vs0 = [System.Windows.Forms.SystemInformation]::VirtualScreen
            if ($ignored -contains $proc -and $form.HasTarget) {
                # clicking the arrow inside VS Code still dismisses it (quietly)
                $ddx = $p.X - $vs0.Left - $form.TX; $ddy = $p.Y - $vs0.Top - $form.TY
                if ([Math]::Sqrt($ddx * $ddx + $ddy * $ddy) -lt 80) {
                    $form.HasTarget = $false; $form.Invalidate()
                    Remove-Item $targetFile -ErrorAction SilentlyContinue
                    Emit "CLICK on the arrow (inside $proc)"
                }
            }
            if ($ignored -notcontains $proc -and (Is-Active)) {
                $info = Get-Content "$dir\screen.json" -Raw | ConvertFrom-Json
                $vs = [System.Windows.Forms.SystemInformation]::VirtualScreen
                $fx = $p.X - $vs.Left; $fy = $p.Y - $vs.Top
                $ix = [int]($fx * $info.scale); $iy = [int]($fy * $info.scale)
                $msg = "CLICK at ($ix, $iy) in $proc"
                if ($form.HasTarget) {
                    $d = [Math]::Sqrt(($fx - $form.TX) * ($fx - $form.TX) + ($fy - $form.TY) * ($fy - $form.TY))
                    if ($d -lt 80) {
                        $msg += ' - ON the arrow'
                        $script:lastActive = Get-Date
                        $form.HasTarget = $false; $form.Invalidate()
                        Remove-Item $targetFile -ErrorAction SilentlyContinue
                    } else { $msg += " - NOT on the arrow ($([int]($d * $info.scale)) px away)" }
                }
                $script:watchHwnd = $root
                $script:pendingAt = (Get-Date).AddMilliseconds(700)
                $script:pendingWhy = $msg
            }
        }
        $script:wasDown = $down

        if ($form.HasTarget) { $form.Phase++; $form.Invalidate() }

        # --- screenshot after a click ---
        if ($script:pendingAt -and (Get-Date) -ge $script:pendingAt) {
            $full = [Guide]::Capture()
            try { Save-Now $full } finally { $full.Dispose() }
            Emit "$($script:pendingWhy) | screen.png updated"
            $script:pendingAt = $null
        }

        # --- once a second: which app are we watching, and did it change? ---
        if (((Get-Date) - $script:lastPoll).TotalMilliseconds -ge 400) {
            $script:lastPoll = Get-Date
            $fg = [Guide]::GetForegroundWindow()
            $fgProc = [Guide]::ProcName($fg)
            if ($fg -ne $script:watchHwnd -and $fgProc -and ($ignored -notcontains $fgProc)) {
                $script:watchHwnd = $fg
                $script:prevThumb = $null; $script:reportedThumb = $null
                if (Is-Active) { Emit "WATCHING $fgProc - $([Guide]::Title($fg))" }
            }
            $rect = [Guide]::WinRect($script:watchHwnd)
            if (-not $rect.IsEmpty -and -not $script:pendingAt) {
                $full = [Guide]::Capture()
                try {
                    $thumb = [Guide]::Thumb($full, $rect)
                    if ($null -ne $thumb) {
                        $settled = ($null -ne $script:prevThumb) -and ([Guide]::Diff($thumb, $script:prevThumb) -lt 0.01)
                        $changed = [Guide]::Diff($thumb, $script:reportedThumb) -gt 0.03
                        $script:prevThumb = $thumb
                        # never leave the arrow pointing at something that is gone
                        if ($form.HasTarget) {
                            if ($null -eq $script:targetThumb) { $script:targetThumb = $thumb }
                            elseif ([Guide]::Diff($thumb, $script:targetThumb) -gt 0.05) {
                                $form.HasTarget = $false; $form.Invalidate()
                                Remove-Item $targetFile -ErrorAction SilentlyContinue
                                $script:pendingAt = (Get-Date).AddMilliseconds(300)
                                $script:pendingWhy = 'ARROW CLEARED - the screen changed under it, take a new look'
                            }
                        }
                        if ($settled -and $changed -and (Is-Active) -and ((Get-Date) - $script:lastReport).TotalSeconds -ge 1.5) {
                            Save-Now $full
                            Emit "CHANGED $([Guide]::ProcName($script:watchHwnd)) - $([Guide]::Title($script:watchHwnd)) | screen.png updated"
                        }
                    }
                } finally { $full.Dispose() }
            }
        }
    } catch {
        Emit "ERROR $($_.Exception.Message)"
    }
})

# first look so screen.png / screen.json exist right away
$full = [Guide]::Capture(); try { Save-Now $full } finally { $full.Dispose() }
Emit 'LIVE GUIDE STARTED | screen.png updated'
$timer.Start()
[System.Windows.Forms.Application]::Run($form)
