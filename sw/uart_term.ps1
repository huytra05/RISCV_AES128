# Terminal UART don gian (thay PuTTY / Tera Term) de go chuong trinh hex xuong kit
# Arty A7 (top RISCV_ArtyA7_uart), 115200 8N1.
#
# Cach dung:
#   .\uart_term.ps1                 # liet ke cong COM
#   .\uart_term.ps1 -Port COM5      # mo terminal
#
# Trong terminal:
#   go 8 ky tu hex + Enter = 1 lenh, G = chay, R = nap lai tu 0
#   F2     = gui ca file hex (giong send_hex.ps1)
#   ESC    = gui ma ESC (0x1B) toi chuong trinh tren CPU (vd. uart_demo.c)
#   BTN1   = dung CPU thu cong tren kit
#   Ctrl+Q = thoat terminal
param(
    [string]$Port,
    [int]$Baud = 115200
)

$ErrorActionPreference = 'Stop'

if (-not $Port) {
    $ports = [System.IO.Ports.SerialPort]::GetPortNames()
    if ($ports.Count -eq 0) { Write-Host "Khong co cong COM nao. Da cam kit vao USB chua?" }
    else { Write-Host "Cac cong COM: $($ports -join ', ')  (Arty A7: cong UART thuong la so LON hon)" }
    Write-Host "Dung: .\uart_term.ps1 -Port COMx"
    exit 1
}

$sp = New-Object System.IO.Ports.SerialPort $Port, $Baud, 'None', 8, 'One'
$sp.ReadTimeout = 100
try {
    $sp.Open()
} catch {
    Write-Host "[LOI] Khong mo duoc $Port : $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "Kiem tra ten cong, va dong PuTTY/Tera Term/send_hex.ps1 neu dang mo cong nay."
    exit 1
}

# Doc tu kit (vua doc vua in) cho toi khi gap $pattern hoac het $sec giay
function Read-Until([string]$pattern, [double]$sec) {
    $buf = ''
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt $sec) {
        $s = $sp.ReadExisting()
        if ($s) { Write-Host -NoNewline $s; $buf += $s }
        if ($buf -match $pattern) { return $buf }
        Start-Sleep -Milliseconds 5
    }
    return $null
}

# Gui ca file hex: moi token 8 ky tu hex = 1 lenh, bo chu thich // va #
function Send-HexFile([string]$path) {
    if (-not (Test-Path $path)) { Write-Host "`n[LOI] Khong thay file $path" -ForegroundColor Red; return }
    $words = @()
    foreach ($line in Get-Content $path) {
        $code = ($line -replace '//.*$', '') -replace '#.*$', ''
        foreach ($tok in ($code -split '\s+' | Where-Object { $_ -ne '' })) {
            $tok = $tok -replace '^0x', ''
            if ($tok -notmatch '^[0-9a-fA-F]{8}$') {
                Write-Host "`n[LOI] '$tok' khong phai 8 ky tu hex" -ForegroundColor Red
                return
            }
            $words += $tok.ToLower()
        }
    }
    if ($words.Count -eq 0) {
        Write-Host "`n[LOI] File khong co lenh nao" -ForegroundColor Red
        return
    }
    if ($words.Count -gt 1024) {
        Write-Host "`n[LOI] File co $($words.Count) lenh > 1024 lenh (vuot dung luong IMEM)" -ForegroundColor Red
        return
    }
    foreach ($w in $words) {
        $sp.Write($w + "`r")
        $resp = Read-Until '> $' 2
        if ($null -eq $resp -or $resp -match '\?\?') {
            Write-Host "`n[LOI] Kit khong nhan lenh $w" -ForegroundColor Red
            return
        }
    }
    Write-Host -NoNewline "`n[Da gui $($words.Count) lenh. Go G de chay]`n" -ForegroundColor Green
    $sp.Write("`r")
}

Write-Host "=== Terminal $Port $Baud 8N1 ===" -ForegroundColor Cyan
Write-Host "Go 8 ky tu hex + Enter = 1 lenh | G = chay | R = nap lai | F2 = gui file hex | ESC -> CPU | Ctrl+Q = thoat"
Write-Host "(Bam BTN0 tren kit de reset/hien loi chao, BTN1 de dung CPU thu cong)`n"

[Console]::TreatControlCAsInput = $true
try {
    $sp.DiscardInBuffer()
    $sp.Write("`r")                          # cho kit in dau nhac
    while ($true) {
        $s = $sp.ReadExisting()
        if ($s) { Write-Host -NoNewline $s }

        while ([Console]::KeyAvailable) {
            $k = [Console]::ReadKey($true)
            $ctrl = ($k.Modifiers -band [ConsoleModifiers]::Control) -ne 0
            if ($ctrl -and ($k.Key -eq 'Q' -or $k.Key -eq 'C')) { return }
            if ($k.Key -eq 'F2') {
                [Console]::TreatControlCAsInput = $false
                $path = Read-Host "`nFile hex"
                [Console]::TreatControlCAsInput = $true
                Send-HexFile $path.Trim('"')
            }
            elseif ($k.Key -eq 'Enter')     { $sp.Write("`r") }
            elseif ($k.Key -eq 'Escape')    { $sp.Write([char]27) }
            elseif ($k.Key -eq 'Backspace') { }   # kit khong ho tro xoa; go Enter de bo lenh do
            elseif ([int]$k.KeyChar -ge 32 -and [int]$k.KeyChar -lt 127) { $sp.Write([string]$k.KeyChar) }
        }
        Start-Sleep -Milliseconds 5
    }
}
finally {
    [Console]::TreatControlCAsInput = $false
    $sp.Close()
    Write-Host "`n[Da dong $Port]"
}
