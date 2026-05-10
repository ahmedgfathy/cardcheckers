# ============================================================
#  CARD CHECKER TERMINAL  -  PowerShell Edition
#  Run: powershell -ExecutionPolicy Bypass -File cardchecker.ps1
# ============================================================

# ── Console setup ────────────────────────────────────────────
$host.UI.RawUI.BackgroundColor = 'Black'
$host.UI.RawUI.ForegroundColor = 'Green'
Clear-Host
$host.UI.RawUI.WindowTitle = "[ CARD CHECKER TERMINAL v2.0 ]"

try { $host.UI.RawUI.WindowSize    = New-Object System.Management.Automation.Host.Size(160,45) } catch {}
try { $host.UI.RawUI.BufferSize    = New-Object System.Management.Automation.Host.Size(160,9999) } catch {}

Add-Type -AssemblyName System.Console

# ── Color helpers ────────────────────────────────────────────
function Write-At {
    param($x, $y, $text, $fg='Green', $bg='Black')
    [Console]::SetCursorPosition($x, $y)
    [Console]::ForegroundColor = $fg
    [Console]::BackgroundColor = $bg
    [Console]::Write($text)
}

function Fill-Rect {
    param($x, $y, $w, $h, $char=' ', $fg='Green', $bg='Black')
    $line = $char * $w
    for ($r = $y; $r -lt $y + $h; $r++) {
        Write-At $x $r $line $fg $bg
    }
}

# ── Luhn check ───────────────────────────────────────────────
function Test-Luhn($number) {
    $digits = ($number.ToCharArray() | ForEach-Object { [int]::Parse($_) })
    [array]::Reverse($digits)
    $sum = 0
    for ($i = 0; $i -lt $digits.Count; $i++) {
        $d = $digits[$i]
        if ($i % 2 -eq 1) {
            $d *= 2
            if ($d -gt 9) { $d -= 9 }
        }
        $sum += $d
    }
    return ($sum % 10) -eq 0
}

function New-Card {
    $brands = @{
        VISA       = @('4')
        MASTERCARD = @('51','52','53','54','55')
        AMEX       = @('34','37')
        DISCOVER   = @('6011','65')
    }
    $brandKeys = @('VISA','MASTERCARD','AMEX','DISCOVER')
    $brand  = $brandKeys[(Get-Random -Maximum $brandKeys.Count)]
    $prefixList = $brands[$brand]
    $prefix = $prefixList[(Get-Random -Maximum $prefixList.Count)]
    $length = if ($brand -eq 'AMEX') { 15 } else { 16 }

    do {
        $num = $prefix
        while ($num.Length -lt $length) { $num += (Get-Random -Maximum 10).ToString() }
    } until (Test-Luhn $num)

    $month  = (Get-Random -Minimum 1 -Maximum 13).ToString('D2')
    $year   = (Get-Random -Minimum 26 -Maximum 31).ToString('D2')
    $cvvLen = if ($brand -eq 'AMEX') { 4 } else { 3 }
    $cvv    = -join (1..$cvvLen | ForEach-Object { Get-Random -Maximum 10 })

    $roll = Get-Random -Maximum 100
    $status = if ($roll -lt 30) { 'LIVE' } elseif ($roll -lt 80) { 'DEAD' } else { 'CHECKING' }

    return [PSCustomObject]@{
        Brand  = $brand
        Number = $num
        Exp    = "$month/$year"
        CVV    = $cvv
        Status = $status
    }
}

# ── Draw a server cube ────────────────────────────────────────
function Draw-Cube($cx, $cy, $id, $online) {
    $fg = if ($online) { 'Green' } else { 'Red' }
    $lines = @(
        "  +-------+  ",
        " /|       |\ ",
        "+-+-------+-+",
        "| |  SRV  | |",
        ("| | #{0,-4}  | |" -f $id),
        "+-+-------+-+",
        " \|       |/ ",
        "  +-------+  "
    )
    for ($i = 0; $i -lt $lines.Count; $i++) {
        Write-At $cx ($cy + $i) $lines[$i] $fg 'Black'
    }
    $led = if ($online) { " [ONLINE ] " } else { " [OFFLINE] " }
    Write-At $cx ($cy + 8) $led $fg 'Black'
}

# ── Layout constants ──────────────────────────────────────────
$LEFT_W  = 26
$RIGHT_W = 30
$startTime = Get-Date

$cards       = [System.Collections.Generic.List[object]]::new()
$liveCount   = 0
$deadCount   = 0
$checkedCount= 0
$serverOnline = @($true,$true,$false,$true,$false,$true)
$serverTimer  = @(0,0,0,0,0,0)
$srvFlip      = @(3,5,2,4,6,7)   # seconds before each server re-evaluates

[Console]::CursorVisible = $false
Clear-Host

# ── Main loop ────────────────────────────────────────────────
$cardTimer  = 0
$frameTimer = 0
$loopDelay  = 80   # ms

while ($true) {

    $W = $host.UI.RawUI.WindowSize.Width
    $H = $host.UI.RawUI.WindowSize.Height
    $midX  = $LEFT_W
    $midW  = $W - $LEFT_W - $RIGHT_W
    $rightX= $W - $RIGHT_W
    $elapsed = (Get-Date) - $startTime
    $uptime  = "{0:D2}:{1:D2}:{2:D2}" -f [int]$elapsed.TotalHours, $elapsed.Minutes, $elapsed.Seconds

    # ── Borders ──────────────────────────────────────────────
    for ($r = 0; $r -lt $H-1; $r++) {
        Write-At ($midX-1)  $r '|' 'Cyan' 'Black'
        Write-At ($rightX-1) $r '|' 'Cyan' 'Black'
    }

    # ── LEFT PANEL ───────────────────────────────────────────
    $lp = @(
        @{ t="╔══ CARD CHECKER ══╗";  fg='Cyan'    }
        @{ t="║  TERMINAL v2.0   ║";  fg='Yellow'  }
        @{ t="╚══════════════════╝";  fg='Cyan'    }
        @{ t="";                       fg='White'   }
        @{ t=" UPTIME   $uptime";      fg='Green'   }
        @{ t=(" CHECKED  {0,6}" -f $checkedCount); fg='White'   }
        @{ t=(" LIVE     {0,6}" -f $liveCount);    fg='Green'   }
        @{ t=(" DEAD     {0,6}" -f $deadCount);    fg='Red'     }
        @{ t="";                       fg='White'   }
        @{ t=" ──────────────────";   fg='DarkCyan'}
        @{ t=" KEYBINDS";             fg='Cyan'    }
        @{ t=" ──────────────────";   fg='DarkCyan'}
        @{ t=" [Q]  Quit";            fg='Red'     }
        @{ t=" [C]  Clear list";      fg='Yellow'  }
        @{ t=" [R]  Refresh servers"; fg='Yellow'  }
        @{ t="";                       fg='White'   }
        @{ t=" ──────────────────";   fg='DarkCyan'}
        @{ t=" CONFIG";               fg='Cyan'    }
        @{ t=" ──────────────────";   fg='DarkCyan'}
        @{ t=" LUHN   : ENABLED";     fg='Green'   }
        @{ t=" GATE   : STRIPE";      fg='Magenta' }
        @{ t=" PROXY  : ROTATING";    fg='Yellow'  }
        @{ t=" THREADS: 16";          fg='White'   }
        @{ t="";                       fg='White'   }
        @{ t=" ──────────────────";   fg='DarkCyan'}
        @{ t=" LEGEND";               fg='Cyan'    }
        @{ t=" ──────────────────";   fg='DarkCyan'}
        @{ t=" [*] LIVE";             fg='Green'   }
        @{ t=" [x] DEAD";             fg='Red'     }
        @{ t=" [~] CHECKING";         fg='Yellow'  }
    )
    for ($i = 0; $i -lt $lp.Count -and $i -lt $H-2; $i++) {
        $text = $lp[$i].t.PadRight($LEFT_W - 1).Substring(0, [Math]::Min($lp[$i].t.Length + 1, $LEFT_W - 1)).PadRight($LEFT_W - 1)
        Write-At 0 $i $text.Substring(0,[Math]::Min($text.Length,$LEFT_W-1)) $lp[$i].fg 'Black'
    }

    # ── MIDDLE PANEL ─────────────────────────────────────────
    $hdr = (" {0,-19} {1,-7} {2,-4} {1,-11} {2}" -f "CARD NUMBER","EXP/CVV","TYPE","","STATUS")
    $hdr2 = " Card Number         Exp    CVV  Brand       Status"
    Write-At $midX 0 $hdr2.PadRight($midW).Substring(0,[Math]::Min($hdr2.Length+4,$midW)) 'Cyan' 'Black'
    Write-At $midX 1 ("─" * ($midW-1)) 'DarkCyan' 'Black'

    $visibleRows = $H - 4
    $startIdx    = [Math]::Max(0, $cards.Count - $visibleRows)
    $displayCards = $cards | Select-Object -Skip $startIdx

    $row = 2
    foreach ($card in $displayCards) {
        if ($row -ge $H - 1) { break }
        $fg = switch ($card.Status) {
            'LIVE'     { 'Green'  }
            'DEAD'     { 'Red'    }
            'CHECKING' { 'Yellow' }
        }
        $dot = switch ($card.Status) {
            'LIVE'     { '[*]' }
            'DEAD'     { '[x]' }
            'CHECKING' { '[~]' }
        }
        # Format number with spaces every 4
        $n = $card.Number
        $fmt = "$($n.Substring(0,4)) $($n.Substring(4,4)) "
        if ($n.Length -ge 12) { $fmt += "$($n.Substring(8,4)) " }
        if ($n.Length -ge 16) { $fmt += $n.Substring(12) }
        $line = " {0,-20} {1,-6} {2,-4} {3,-11} {4} {5}" -f $fmt.Trim(), $card.Exp, $card.CVV, $card.Brand, $dot, $card.Status
        $line = $line.PadRight($midW - 1).Substring(0, [Math]::Min($line.Length + 4, $midW - 1))
        Write-At $midX $row $line $fg 'Black'
        $row++
    }
    # blank remaining rows
    for ($r = $row; $r -lt $H - 1; $r++) {
        Write-At $midX $r (" " * ($midW - 1)) 'Black' 'Black'
    }

    # ── RIGHT PANEL: Servers ──────────────────────────────────
    Write-At $rightX 0 "  +-- SERVERS --+  " 'Cyan' 'Black'
    $cubeW = 15
    $cubeH = 10
    for ($si = 0; $si -lt 6; $si++) {
        $col   = $si % 2
        $rowI  = [int]($si / 2)
        $cx    = $rightX + $col * $cubeW
        $cy    = 1 + $rowI * $cubeH
        if ($cy + $cubeH -lt $H) {
            Draw-Cube $cx $cy ($si+1) $serverOnline[$si]
        }
    }

    # ── STATUS BAR ───────────────────────────────────────────
    $now     = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $barText = "  CARD CHECKER TERMINAL  |  $now  |  LIVE: $liveCount   DEAD: $deadCount   CHECKED: $checkedCount  "
    $barText = $barText.PadRight($W-1).Substring(0,[Math]::Min($barText.Length+10,$W-1))
    Write-At 0 ($H-1) $barText 'Black' 'Green'

    # ── Update servers ────────────────────────────────────────
    for ($si = 0; $si -lt 6; $si++) {
        $serverTimer[$si]++
        if ($serverTimer[$si] -ge $srvFlip[$si] * (1000/$loopDelay)) {
            $serverOnline[$si] = (Get-Random -Maximum 10) -lt 8
            $serverTimer[$si]  = 0
            $srvFlip[$si]      = Get-Random -Minimum 2 -Maximum 8
        }
    }

    # ── Add new card ──────────────────────────────────────────
    $cardTimer++
    if ($cardTimer -ge 4) {
        $cardTimer = 0
        $c = New-Card
        $cards.Add($c)
        $checkedCount++
        if ($c.Status -eq 'LIVE') { $liveCount++ }
        elseif ($c.Status -eq 'DEAD') { $deadCount++ }
        if ($cards.Count -gt 2000) { $cards.RemoveRange(0, 1000) }
    }

    # ── Key input ─────────────────────────────────────────────
    if ([Console]::KeyAvailable) {
        $key = [Console]::ReadKey($true)
        switch ($key.Key) {
            'Q' {
                [Console]::CursorVisible = $true
                Clear-Host
                Write-Host "Exited Card Checker Terminal." -ForegroundColor Green
                exit
            }
            'C' {
                $cards.Clear()
                $liveCount = $deadCount = $checkedCount = 0
            }
            'R' {
                for ($si = 0; $si -lt 6; $si++) {
                    $serverOnline[$si] = (Get-Random -Maximum 10) -lt 8
                }
            }
        }
    }

    Start-Sleep -Milliseconds $loopDelay
}
