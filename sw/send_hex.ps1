# Gui chuong trinh hex xuong kit Arty A7 (top RISCV_ArtyA7_uart) qua UART,
# cho CPU chay va in ket qua (32 thanh ghi) kit gui ve.
#
# Cach dung:
#   .\send_hex.ps1 -Port COM5 -File prog.hex
#   .\send_hex.ps1 -Port COM5 -File build\imem_board.hex
#   .\send_hex.ps1 -Port COM5 -File prog.hex -NoRun     # chi nap, khong chay
#   .\send_hex.ps1                                      # liet ke cong COM
#
# File hex: moi lenh 8 ky tu hex (cach nhau boi xuong dong hoac khoang trang).
# Chu thich sau "//" hoac "#" bi bo qua. Ket thuc chuong trinh bang 0000006f (jal x0,0), 00000073 (ecall) hoac 00100073 (ebreak).
param(
    [string]$Port,
    [string]$File,
    [int]$Baud = 115200,
    [int]$Timeout = 10,          # giay cho CPU chay; het gio thi nhan BTN1 tren board
    [switch]$NoRun
)

$ErrorActionPreference = 'Stop'

if (-not $Port) {
    $ports = [System.IO.Ports.SerialPort]::GetPortNames()
    Write-Host "Cac cong COM: $($ports -join ', ')"
    Write-Host "Arty A7 tao 2 cong COM; cong UART thuong la so LON hon."
    Write-Host "Dung: .\send_hex.ps1 -Port COMx -File <file.hex>"
    exit 1
}
if (-not $File) { Write-Host "[LOI] Thieu -File" -ForegroundColor Red; exit 1 }

# ---------- Doc file hex ----------
$words = @()
$lineNo = 0
foreach ($line in Get-Content $File) {
    $lineNo++
    $code = ($line -replace '//.*$', '') -replace '#.*$', ''
    foreach ($tok in ($code -split '\s+' | Where-Object { $_ -ne '' })) {
        $tok = $tok -replace '^0x', ''
        if ($tok -notmatch '^[0-9a-fA-F]{8}$') {
            Write-Host "[LOI] Dong ${lineNo}: '$tok' khong phai 8 ky tu hex" -ForegroundColor Red
            exit 1
        }
        $words += $tok.ToLower()
    }
}
if ($words.Count -eq 0)    { Write-Host "[LOI] File khong co lenh nao" -ForegroundColor Red; exit 1 }
if ($words.Count -gt 1024) { Write-Host "[LOI] Qua 1024 lenh" -ForegroundColor Red; exit 1 }
if (-not ($words | Where-Object { $_ -in '0000006f', '00000073', '00100073' })) {
    Write-Host "[CANH BAO] Khong co lenh dung (0000006f / ecall / ebreak) -> CPU se chay toi khi het $Timeout giay" -ForegroundColor Yellow
}

# ---------- Mo cong ----------
$sp = New-Object System.IO.Ports.SerialPort $Port, $Baud, 'None', 8, 'One'
$sp.ReadTimeout = 100
$sp.Open()

# Doc cho toi khi gap chuoi $pattern (regex) hoac het $sec giay. Tra ve phan da doc.
function Read-Until([string]$pattern, [double]$sec) {
    $buf = ''
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt $sec) {
        $buf += $sp.ReadExisting()
        if ($buf -match $pattern) { return $buf }
        Start-Sleep -Milliseconds 5
    }
    return $null
}

try {
    $sp.DiscardInBuffer()

    # Gui Enter de lay dau nhac neu dang o che do nap (neu CPU dang chay, nhan BTN1 hoac BTN0 truoc)
    $sp.Write("`r")
    if ($null -eq (Read-Until '> $' 3)) {
        Write-Host "[LOI] Kit khong tra loi. Neu CPU dang chay hay nhan BTN1 (dung) hoac BTN0 (reset), roi thu lai." -ForegroundColor Red
        exit 1
    }
    $sp.Write("R")
    if ($null -eq (Read-Until '> $' 2)) { Write-Host "[LOI] Khong nhan duoc dau nhac sau R" -ForegroundColor Red; exit 1 }

    # ---------- Nap ----------
    Write-Host "Nap $($words.Count) lenh qua $Port ..." -ForegroundColor Cyan
    for ($i = 0; $i -lt $words.Count; $i++) {
        $sp.Write($words[$i] + "`r")
        $resp = Read-Until '> $' 2
        if ($null -eq $resp -or $resp -match '\?\?') {
            Write-Host "[LOI] Lenh $i ($($words[$i])) khong duoc nhan" -ForegroundColor Red
            exit 1
        }
        Write-Progress -Activity "Nap chuong trinh" -Status "$($i+1)/$($words.Count)" -PercentComplete (100 * ($i + 1) / $words.Count)
    }
    Write-Progress -Activity "Nap chuong trinh" -Completed
    Write-Host "Da nap xong." -ForegroundColor Green

    if ($NoRun) { Write-Host "Go G tren terminal de chay."; exit 0 }

    # ---------- Chay ----------
    $sp.Write("G")
    $out = Read-Until 'x31=[0-9a-f]{8}[\s\S]*> $' $Timeout
    if ($null -eq $out) {
        Write-Host "Het $Timeout giay ma CPU chua toi lenh dung. Nhan BTN1 tren kit de dung CPU (doi them 5 giay)..." -ForegroundColor Yellow
        $out = Read-Until 'x31=[0-9a-f]{8}[\s\S]*> $' 5
    }
    if ($null -eq $out) { Write-Host "[LOI] Khong nhan duoc ket qua (hay bam BTN1 hoac BTN0 tren kit)" -ForegroundColor Red; exit 1 }

    # Bo dau nhac cuoi, in ket qua
    $out = ($out -replace '\r?\n[0-9a-f]{4}> $', '').TrimStart('G')
    Write-Host $out
}
finally {
    $sp.Close()
}
