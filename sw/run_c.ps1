# Bien dich 1 file C cho CPU RISC-V cua RISCV_AES128_FPGA
# Cach dung:  .\run_c.ps1 <file.c>
#   Ket qua trong sw\build\:
#     imem.hex, dmem.hex  : cho mo phong (tb_aes_pipeline / tb_uart_pipeline, +IMEM= +DMEM=)
#     imem_board.hex      : nap len board bang .\send_hex.ps1 -Port COMx -File build\imem_board.hex
#     prog.elf, prog.dis  : file ELF va ma may (de doc)
#
# Trinh bien dich: bat ky GCC RISC-V co multilib rv32i/ilp32, tim theo thu tu:
#   1. bien moi truong RISCV_GCC_BIN (thu muc chua *-gcc.exe)
#   2. trong PATH: riscv-none-elf-gcc, riscv64-unknown-elf-gcc, riscv32-unknown-elf-gcc
#   3. C:\riscv\xpack-riscv-none-elf-gcc-15.2.0-1\bin
param([Parameter(Mandatory = $true)][string]$CFile, [switch]$NoSim)   # -NoSim giu de tuong thich

$ErrorActionPreference = 'Stop'
$prefixes = 'riscv-none-elf', 'riscv64-unknown-elf', 'riscv32-unknown-elf'
$gcc = $null

$dirs = @()
if ($env:RISCV_GCC_BIN) { $dirs += $env:RISCV_GCC_BIN }
$dirs += 'C:\riscv\xpack-riscv-none-elf-gcc-15.2.0-1\bin'
foreach ($p in $prefixes) {
    $c = Get-Command "$p-gcc" -ErrorAction SilentlyContinue
    if ($c) { $gcc = $c.Source; $prefix = $p; break }
}
if (-not $gcc) {
    foreach ($d in $dirs) { foreach ($p in $prefixes) {
        $f = Join-Path $d "$p-gcc.exe"
        if (-not $gcc -and (Test-Path $f)) { $gcc = $f; $prefix = $p }
    } }
}
if (-not $gcc) {
    Write-Host "[LOI] Khong tim thay GCC RISC-V. Cai xPack riscv-none-elf-gcc hoac dat `$env:RISCV_GCC_BIN" -ForegroundColor Red
    exit 1
}
$bin  = Split-Path -Parent $gcc
$ext  = [IO.Path]::GetExtension($gcc)
$tool = { param($t) Join-Path $bin "$prefix-$t$ext" }

$sw    = $PSScriptRoot
$build = Join-Path $sw 'build'
$CFile = (Resolve-Path $CFile).Path
$elf   = Join-Path $build 'prog.elf'
New-Item -ItemType Directory -Force $build | Out-Null

Write-Host "=== Bien dich $(Split-Path -Leaf $CFile) bang $(& $gcc --version | Select-Object -First 1) ===" -ForegroundColor Cyan
& $gcc -march=rv32i -mabi=ilp32 -O1 -ffreestanding -nostdlib -mno-relax `
    -T (Join-Path $sw 'link.ld') (Join-Path $sw 'crt0.S') $CFile -lgcc -o $elf
if ($LASTEXITCODE -ne 0) { Write-Host "[LOI] Bien dich C that bai" -ForegroundColor Red; exit 1 }

& (& $tool 'objdump') -d $elf | Out-File -Encoding ascii (Join-Path $build 'prog.dis')
& (& $tool 'size') $elf

$py = if (Get-Command python -ErrorAction SilentlyContinue) { 'python' } else { 'py' }
& $py -I (Join-Path $sw 'elf2hex.py') (& $tool 'objcopy') $elf $build
if ($LASTEXITCODE -ne 0) { Write-Host "[LOI] elf2hex that bai" -ForegroundColor Red; exit 1 }

Write-Host "=== Xong: $build ===" -ForegroundColor Green
Write-Host "    Nap board: .\send_hex.ps1 -Port COMx -File build\imem_board.hex" -ForegroundColor Green
