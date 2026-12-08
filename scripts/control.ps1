$ErrorActionPreference = 'Continue'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System;
using System.Runtime.InteropServices;
public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
public class W {
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int X, int Y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int n);
}
"@

git config user.name 'doubao-runner'
git config user.email 'doubao-runner@users.noreply.github.com'

function Shot([string]$tag) {
  New-Item -ItemType Directory -Force -Path shots | Out-Null
  $ts = Get-Date -Format 'MMdd-HHmmss'
  try {
    $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
    $bmp.Save((Join-Path (Get-Location) "shots/${ts}_${tag}_screen.png"), [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose(); $bmp.Dispose()
  } catch { Write-Host "screen shot err: $_" }
  $p = Get-Process Doubao -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
  if ($p) {
    try {
      $r = New-Object RECT
      [W]::GetWindowRect($p.MainWindowHandle, [ref]$r) | Out-Null
      $w = $r.Right - $r.Left; $h = $r.Bottom - $r.Top
      if ($w -gt 10 -and $h -gt 10) {
        $bmp2 = New-Object System.Drawing.Bitmap $w, $h
        $g2 = [System.Drawing.Graphics]::FromImage($bmp2)
        $dc = $g2.GetHdc()
        [W]::PrintWindow($p.MainWindowHandle, $dc, 2) | Out-Null
        $g2.ReleaseHdc($dc)
        $bmp2.Save((Join-Path (Get-Location) "shots/${ts}_${tag}_doubao.png"), [System.Drawing.Imaging.ImageFormat]::Png)
        $g2.Dispose(); $bmp2.Dispose()
      }
    } catch { Write-Host "doubao shot err: $_" }
  }
  git add shots 2>$null
  git commit -m "shot $ts $tag" --quiet 2>$null
  git push origin HEAD:main --quiet 2>$null
  Write-Host "SHOT $ts"
}

function ClickAt([int]$x, [int]$y, [int]$count) {
  [W]::SetCursorPos($x, $y) | Out-Null
  Start-Sleep -Milliseconds 300
  for ($i = 0; $i -lt $count; $i++) {
    [W]::mouse_event(0x02, 0, 0, 0, [UIntPtr]::Zero)
    [W]::mouse_event(0x04, 0, 0, 0, [UIntPtr]::Zero)
    Start-Sleep -Milliseconds 250
  }
}

Shot 'start'
$repo = $env:REPO
$issue = $env:ISSUE
$headers = @{ Authorization = "Bearer $env:GITHUB_TOKEN"; 'User-Agent' = 'doubao-runner'; Accept = 'application/vnd.github+json' }
$lastId = 0
try {
  $init = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/issues/$issue/comments?per_page=100" -Headers $headers -ErrorAction Stop
  if ($init) { $lastId = [int64](($init | Measure-Object -Property id -Maximum).Maximum) }
} catch { Write-Host "init comments err: $_" }
$deadline = (Get-Date).AddMinutes(320)
while ((Get-Date) -lt $deadline) {
  try {
    $cs = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/issues/$issue/comments?per_page=100" -Headers $headers -ErrorAction Stop
    $new = $cs | Where-Object { [int64]$_.id -gt $lastId } | Sort-Object id
    foreach ($c in $new) {
      $lastId = [int64]$c.id
      $body = ($c.body).Trim()
      Write-Host "CMD: $body"
      if ($body -match '^shot') { Shot 'cmd' }
      elseif ($body -match '^click\s+(\d+)\s+(\d+)') { ClickAt ([int]$Matches[1]) ([int]$Matches[2]) 1; Start-Sleep -Milliseconds 800; Shot 'click' }
      elseif ($body -match '^dclick\s+(\d+)\s+(\d+)') { ClickAt ([int]$Matches[1]) ([int]$Matches[2]) 2; Start-Sleep -Milliseconds 800; Shot 'dclick' }
      elseif ($body -match '^type\s+(.*)$') { Set-Clipboard -Value $Matches[1]; [System.Windows.Forms.SendKeys]::SendWait('^v'); Start-Sleep -Milliseconds 800; Shot 'type' }
      elseif ($body -match '^key\s+(.*)$') { [System.Windows.Forms.SendKeys]::SendWait($Matches[1]); Start-Sleep -Milliseconds 800; Shot 'key' }
      elseif ($body -match '^run\s+(.*)$') {
        $raw = $Matches[1]
        $parts = $raw -split ' ', 2
        if ($parts.Count -gt 1) { Start-Process -FilePath $parts[0] -ArgumentList $parts[1] } else { Start-Process -FilePath $parts[0] }
        Start-Sleep -Seconds 2; Shot 'run'
      }
      elseif ($body -match '^kill\s+(.*)$') { Get-Process $Matches[1] -ErrorAction SilentlyContinue | Stop-Process -Force; Start-Sleep -Seconds 1; Shot 'kill' }
      elseif ($body -match '^sleep\s+(\d+)') { Start-Sleep -Seconds ([int]$Matches[1]); Shot 'sleep' }
      elseif ($body -match '^stop') { Shot 'stop'; exit 0 }
    }
  } catch { Write-Host "poll err: $_" }
  Start-Sleep -Seconds 6
}
Shot 'timeout'
