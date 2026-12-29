@echo off
setlocal
set "ROOT=%~dp0"
set "PROJ=%ROOT%vivado\arty_a7_100t\riscv_aes_100t.xpr"
set "TCL=%ROOT%create_vivado_proj.tcl"

set "VIVADO=C:\Xilinx\Vivado\2022.2\bin\vivado.bat"
if not exist "%VIVADO%" (
    for /f "delims=" %%I in ('where vivado 2^>nul') do (
        set "VIVADO=%%I"
        goto :found_vivado
    )
    echo [LOI] Khong tim thay Vivado 2022.2 tai C:\Xilinx\Vivado\2022.2\bin\vivado.bat hoac trong PATH.
    pause
    exit /b 1
)
:found_vivado

if not exist "%PROJ%" (
    echo Dang tao project Vivado 2022.2 cho Arty A7-100T...
    call "%VIVADO%" -mode batch -nojournal -nolog -source "%TCL%" -tclargs 100t
    if errorlevel 1 (
        echo [LOI] Tao project that bai!
        pause
        exit /b 1
    )
)

echo Dang mo %PROJ% ...
start "" "%VIVADO%" "%PROJ%"
endlocal
