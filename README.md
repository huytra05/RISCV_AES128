# SoC RISC-V RV32I tích hợp bộ tăng tốc AES-128

SoC dùng xung 100 MHz trên hai cấu hình Digilent Arty A7-35T và Arty A7-100T. Bộ xử lý RV32I dùng pipeline năm tầng, bộ nhớ lệnh và dữ liệu riêng. CPU điều khiển bộ tăng tốc AES-128 qua MMIO. Cổng USB–UART dùng chung cho nạp chương trình và trao đổi dữ liệu khi CPU chạy.

[Bắt đầu](#bắt-đầu) · [Kiến trúc](#kiến-trúc) · [Mô phỏng](#mô-phỏng) · [Kết quả XSim](#kết-quả-xsim) · [Chạy trên FPGA](#chạy-trên-fpga) · [Biên dịch C](#biên-dịch-c) · [MMIO](#mmio) · [Hiệu năng](#hiệu-năng) · [Sơ đồ](#sơ-đồ)

## Bắt đầu

- **Mô phỏng bằng Icarus Verilog.** Chạy `sh run_sim.sh --quick` từ thư mục gốc. Các ảnh chương trình và véc-tơ kiểm thử đã có trong [tb/data/](tb/data/).
- **Mở bằng Vivado 2022.2 trên Windows.** Chạy [open_vivado_35t.bat](open_vivado_35t.bat) hoặc [open_vivado_100t.bat](open_vivado_100t.bat) theo loại FPGA. Nếu chưa có tệp `.xpr`, chương trình gọi [create_vivado_proj.tcl](create_vivado_proj.tcl) để tạo dự án.
- **Chạy trên bo mạch.** Chọn [bitstream](bitstream/) đúng loại FPGA, sau đó [nạp chương trình qua UART](#nạp-chương-trình-qua-uart).

Có thể tạo dự án bằng dòng lệnh trong môi trường Vivado. Thay `35t` bằng `100t` hoặc `all` nếu cần. Lệnh này tạo lại dự án trong `vivado/` với tùy chọn `-force`. Hãy lưu các chỉnh sửa trong dự án cục bộ trước khi chạy lại.

```sh
vivado -mode batch -source create_vivado_proj.tcl -tclargs 35t
```

## Kiến trúc

[Xem hai sơ đồ chi tiết SoC và AES (PDF, A3 ngang)](docs/so_do/So_do_RISCV_AES.pdf) · [Bản in đen trắng](docs/so_do/So_do_RISCV_AES-bw.pdf)

![Kiến trúc tổng thể](docs/diagrams/01_soc_tong_the.png)

- **CPU** đi qua IF, ID, EX, MEM và WB. Tầng ID chọn trước toán hạng và tính tín hiệu chuyển tiếp. Tầng EX tách ngõ vào ALU khỏi dữ liệu dùng cho so sánh nhánh, JALR và Store. Phụ thuộc ngay sau Load có thể làm pipeline dừng một chu kỳ. Lõi mô phỏng độc lập ([RISCV_PIPELINE.v](tb/core/RISCV_PIPELINE.v)) dùng chung mã nguồn [RISCV_PIPELINE_SOC.v](rtl/RISCV_PIPELINE_SOC.v) qua tham số `ENABLE_MMIO = 0`.
- **Điều khiển** dự đoán nhánh lùi được lấy và nhánh tiến đi tiếp. Tầng MEM đổi hướng khi dự đoán sai. Loader nhận tín hiệu dừng khi CPU thực hiện `jal x0, 0` hoặc lệnh có opcode SYSTEM, gồm ECALL và EBREAK. Thiết kế chưa hỗ trợ CSR và cơ chế trap đầy đủ.
- **AES-128** có hai lõi lặp, hỗ trợ ECB, CBC và CTR. CTR dùng lõi mã hóa cho cả hai chiều. Mỗi lần xử lý một khối 16 byte. Phần mềm quản lý độ dài và phần đệm nếu cần. Toàn bộ CPU, UART và các lõi AES dùng reset đồng bộ.

| Thành phần | Nội dung |
|---|---|
| [rtl/](rtl/) | RTL Verilog, mô-đun cấp cao nhất [RISCV_ArtyA7_uart.v](rtl/RISCV_ArtyA7_uart.v) |
| [tb/](tb/) | Kiểm thử đơn vị, CPU, hệ thống, bộ vector AES và ảnh bộ nhớ |
| [sw/](sw/) | Chương trình C, trình điều khiển, mã khởi động, linker script và công cụ UART |
| [constraints/](constraints/) · [build_soc.tcl](build_soc.tcl) | Gán chân, ràng buộc thời gian và luồng tạo bitstream |
| [results/xsim/](results/xsim/) | Nhật ký mô phỏng CPU, AES, UART, nạp chương trình và đo chu kỳ |
| [bitstream/](bitstream/) | Tệp cấu hình và báo cáo Vivado cho từng FPGA |
| [docs/diagrams/](docs/diagrams/) | Bảy sơ đồ tổng quan, luồng giao tiếp và giản đồ thời gian |
| [docs/so_do/](docs/so_do/) | Hai sơ đồ chi tiết SoC và AES, bản màu và đen trắng |

## Mô phỏng

Cần Icarus Verilog (`iverilog`, `vvp`) và shell POSIX, chẳng hạn MSYS2. Dùng đường dẫn dự án không có khoảng trắng. Chạy tại thư mục gốc. Dữ liệu trong [tb/data/](tb/data/) đã có sẵn nên có thể mô phỏng ngay mà chưa cần GCC hay Vivado.

```sh
sh run_sim.sh --quick
```

Nếu `iverilog` và `vvp` chưa có trong `PATH`, đặt `IV` bằng đường dẫn đến thư mục chứa hai chương trình. Ví dụ trong Git Bash, chạy `IV="C:/Program Files/iverilog/bin" sh run_sim.sh --quick`. Script biên dịch với `-g2012`.

Nếu một bài kiểm thử báo FAIL, mở log tương ứng trong `sim_out/`. Cảnh báo `$readmemh: Not enough words` có thể xuất hiện khi ảnh HEX ngắn hơn vùng nhớ. Kiểm tra đúng tệp đầu vào và kết quả cuối của testbench.

Chế độ mặc định chạy 13 bài kiểm thử đơn vị, 10 lượt kiểm thử hệ thống và 1 bài kiểm thử CPU. Kết quả tổng hợp từ các lần chạy trực tiếp bằng Icarus Verilog theo danh sách `--quick` là **24 PASS, 0 FAIL**. Nhóm hệ thống gồm kiểm tra UART, AES, nạp chương trình qua top board, chặn tràn IMEM 1.024 từ (`tb_imem_overflow`), trường hợp biên MMIO/reset AES (`tb_aes_edge`), NIST KAT (1.136 khối), OpenSSL (6.716 khối) và benchmark.

```sh
sh run_sim.sh --full
```

Chế độ đầy đủ bổ sung NIST Monte Carlo (400 chuỗi × 1.000 khối) và UART với 868 chu kỳ/bit. Mỗi lần gọi [run_sim.sh](run_sim.sh) xóa rồi tạo lại `sim_out/`. Sao lưu log cần giữ trước lần chạy tiếp theo.

| Phép thử | Phạm vi kết quả tham chiếu |
|---|---|
| UART với 16 chu kỳ/bit | PASS. Dùng ảnh `uart_demo.c` đầy đủ cho bài echo và ESC. Kiểm tra thêm dừng bằng BTN1, nạp lại và khung TX khi đổi quyền UART. |
| UART với 868 chu kỳ/bit | Có trong `--full`. Kết quả 24 bài ở trên chỉ bao gồm cấu hình 16 chu kỳ/bit. Bài echo và ESC dùng chương trình 23 lệnh đặt sẵn giá trị x10. |
| NIST Monte Carlo | Bộ vector đã được đối chiếu bằng AES phần mềm. Chưa có kết quả xác nhận toàn bộ 400.000 khối qua RTL. |

Hai testbench `tb_archtest.v` và `tb_cosim.v` trong [tb/core/](tb/core/) phục vụ các luồng dùng ảnh chương trình bên ngoài và không nằm trong hai chế độ trên.

## Kết quả XSim

Năm nhật ký dưới đây lấy từ dự án Vivado cho Arty A7-35T. Đường dẫn tới tệp testbench đã được chuyển thành đường dẫn tương đối. Các kết quả này độc lập với danh sách bài kiểm thử Icarus Verilog.

| Nhật ký | Kết quả mô phỏng |
|---|---|
| [CPU RV32I](results/xsim/tb_RISCV_pipeline.txt) | Kiểm tra quá trình ghi thanh ghi và trạng thái kết thúc của CPU. |
| [AES qua MMIO](results/xsim/tb_aes_pipeline.txt) | 8 khối cho ECB, CBC và CTR đều khớp dữ liệu tham chiếu. |
| [Nạp qua UART](results/xsim/tb_board_flow.txt) | Nạp 866 lệnh rồi chạy chương trình kiểm thử AES qua mô-đun cấp cao nhất. |
| [UART và CPU](results/xsim/tb_uart_pipeline.txt) | Chương trình echo kết thúc với giá trị trả về 5050. |
| [Đo số chu kỳ](results/xsim/tb_aes_bench.txt) | Mã hóa 64 khối ECB qua MMIO cần 4.295 chu kỳ, so với 411.592 chu kỳ khi chạy bằng C trên cùng CPU. |

## Chạy trên FPGA

Trong Vivado Hardware Manager, chọn **Open Target → Auto Connect → Program Device**. Chọn tệp `.bit` đúng loại FPGA rồi nhấn BTN0 để reset. Mỗi thư mục có `result.txt`, `timing.rpt` và `util.rpt`. Các báo cáo đã ẩn tên máy và dùng đường dẫn tương đối cho tệp đầu ra.

| Board và bitstream | Part | LUT | FF | BRAM tile | WNS (ns) | WHS (ns) |
|---|---|---:|---:|---:|---:|---:|
| [Arty A7-35T](bitstream/ArtyA7_35T/RISCV_ArtyA7_uart.bit) | `xc7a35ticsg324-1L` | 5.382 | 3.677 | 12 | +0,346 | +0,028 |
| [Arty A7-100T](bitstream/ArtyA7_100T/RISCV_ArtyA7_uart.bit) | `xc7a100tcsg324-1` | 5.379 | 3.677 | 12 | +0,175 | +0,039 |

Vivado 2022.2 báo đạt ràng buộc 10 ns trên cả hai part sau định tuyến với 0 latch và 3.677 FF dùng set/reset đồng bộ. Mỗi FPGA dùng 1 RAMB36E1 và 22 RAMB18E1. Không còn cảnh báo `no_output_delay` mức HIGH. Tám cổng có ngoại lệ `false_path` ở mức MEDIUM. Đây là kết quả tại 100 MHz. Chưa đo Fmax. Để tạo lại bitstream, chạy lệnh tương ứng tại thư mục gốc trong môi trường Vivado.

```sh
vivado -mode batch -source build_soc.tcl -tclargs xc7a35ticsg324-1L out/ArtyA7_35T
vivado -mode batch -source build_soc.tcl -tclargs xc7a100tcsg324-1 out/ArtyA7_100T
```

### Nạp chương trình qua UART

Kết nối USB–UART ở 115200 baud, 8N1. BTN0 đặt lại hệ thống, BTN1 dừng thủ công. Thay `COM5` bằng cổng của board. Mỗi lần chỉ mở cổng bằng một chương trình.

Để liệt kê các cổng COM, chạy `.\send_hex.ps1` không kèm tham số từ thư mục `sw/` trong Windows PowerShell 5.1. Nếu có nhiều cổng, kiểm tra cổng của bộ chuyển đổi USB–UART trong Device Manager.

Từ thư mục gốc, mở PowerShell và chạy bài kiểm tra AES.

```powershell
cd sw
.\send_hex.ps1 -Port COM5 -File ..\tb\data\prog_aes_hw_test\imem_board.hex
```

Kết quả mong đợi gồm tám dòng `OK`, thông báo `TAT CA DUNG`, `HALT` và `x10=00000001`. Để thử UART tương tác, chạy tiếp trong `sw/`.

```powershell
.\send_hex.ps1 -Port COM5 -File ..\tb\data\prog_uart_demo\imem_board.hex -NoRun
.\uart_term.ps1 -Port COM5
```

Tại dấu nhắc, gõ `G` rồi chờ lời chào. Gõ `ab1` để nhận `AB1`. Nhấn ESC để chương trình in `Bye!` và kết thúc với `x10=000013ba` (5050). Dùng Ctrl+Q để đóng terminal.

Giao thức nạp nhận `R` để đưa con trỏ ghi về 0, mỗi từ lệnh gồm tám chữ số hex. Script gửi ký tự CR sau mỗi từ để chờ dấu nhắc. Khi đủ 1.024 từ (`1000> `), phần cứng từ chối ghi thêm và báo `?? FULL (IMEM 1024 tu)` để tránh ghi đè địa chỉ 0; cả `send_hex.ps1` và `uart_term.ps1` (phím F2) đều kiểm tra giới hạn 1.024 từ trước khi gửi. Lệnh `G` khởi chạy từ địa chỉ 0. Khi dừng, loader chờ UART phát xong rồi in `HALT` hoặc `STOP` cùng giá trị x0…x31.

## Biên dịch C

Cần PowerShell, Python 3 và GCC bare-metal RISC-V có hỗ trợ `rv32i/ilp32`. Đưa bộ công cụ vào `PATH` hoặc đặt `RISCV_GCC_BIN` trỏ đến thư mục chứa GCC, objcopy, objdump và size. Script nhận các tiền tố `riscv-none-elf`, `riscv64-unknown-elf` và `riscv32-unknown-elf`.

Chạy một trong các lệnh sau tại `sw/`. Mỗi lần biên dịch dùng `-O1` và ghi đè đầu ra trong `sw/build/`.

```powershell
.\run_c.ps1 aes_hw_test.c
.\run_c.ps1 uart_demo.c
.\run_c.ps1 aes_bench.c
```

- `imem.hex` và `dmem.hex` dùng cho mô phỏng với hai bộ nhớ riêng.
- `imem_board.hex` có mã khởi tạo DMEM, dùng để nạp qua UART. Toàn bộ ảnh phải vừa 1.024 từ IMEM.
- [run_c.ps1](sw/run_c.ps1) không tự cập nhật ảnh có sẵn trong `tb/data/prog_*/`. Khi thay firmware kiểm thử, cập nhật đồng bộ các ảnh tương ứng trước khi chạy hồi quy.

### Khởi tạo DMEM khi nạp qua UART

Loader chỉ ghi IMEM. [elf2hex.py](sw/elf2hex.py) thay lệnh ở địa chỉ 0 bằng lệnh nhảy đến đoạn khởi tạo ở cuối ảnh. Đoạn này ghi từng từ của `dmem.hex` vào DMEM, kể cả các từ bằng 0, thực hiện lệnh đầu đã được điều chỉnh nếu cần rồi nhảy về địa chỉ 4. Nhờ đó chương trình có sẵn chuỗi và hằng số khi bắt đầu chạy. [tb_board_flow.v](tb/system/tb_board_flow.v) kiểm tra quy trình này bằng cách điền `0xDEADBEEF` vào DMEM trước khi nạp.

## MMIO

IMEM chiếm `0x0000–0x0FFF` và DMEM dùng vùng `0x1000–0x1FFF` theo [link.ld](sw/link.ld). CPU chọn MMIO khi `addr[31:28] = 0x1`. [io_bus.v](rtl/io_bus.v) chọn thiết bị theo `io_addr[19:16]`. Bảng dùng địa chỉ chuẩn của [uart.h](sw/uart.h) và [aes_hw.h](sw/aes_hw.h).

| Địa chỉ | Thanh ghi | Chức năng |
|---|---|---|
| `0x1000_0000` | UART_TX | Ghi byte thấp để phát |
| `0x1000_0004` | UART_STATUS | Bit 0 báo TX bận, bit 1 báo RX có dữ liệu |
| `0x1000_0008` | UART_RX | Đọc byte nhận và xác nhận đã đọc |
| `0x1001_0000–000C` | KEY0…3 | Khóa AES-128 |
| `0x1001_0010–001C` | IV0…3 | IV hoặc bộ đếm ban đầu |
| `0x1001_0020–002C` | DIN0…3 | Khối đầu vào |
| `0x1001_0030–003C` | DOUT0…3 | Kết quả gần nhất |
| `0x1001_0040` | CTRL | [0] KEY_LOAD, [1] IV_LOAD, [2] START, [6:4] MODE |
| `0x1001_0044` | STATUS | [0] BUSY, [1] KEY_READY, [2] DONE |

Trong mỗi nhóm 128 bit, từ số 0 ứng với các bit 127…96. MODE 0/1 chọn mã hóa/giải mã ECB, 2/3 chọn mã hóa/giải mã CBC và 4 chọn CTR. Gọi `aes_hw_init` khi bắt đầu luồng, sau đó gọi `aes_hw_block` cho từng khối. Khi đọc STATUS, `KEY_READY = key_ready & ~key_load` hạ ngay trong chu kỳ nạp khóa mới. `BUSY = busy | in_valid` phản ánh trạng thái xử lý khối. START xóa DONE. DOUT giữ nguyên cho tới khi có kết quả mới hoặc reset.

## Hiệu năng

[aes_bench.c](sw/aes_bench.c) so sánh mã hóa AES-128 ECB bằng C và qua MMIO trên cùng CPU. [tb_aes_bench.v](tb/system/tb_aes_bench.v) đếm chu kỳ giữa các lần ghi mốc tại `0x1008`. Vùng đo không có UART. Chi phí khởi tạo khóa được đo riêng.

| Phép đo | C (chu kỳ) | MMIO (chu kỳ) | Tăng tốc |
|---|---:|---:|---:|
| Khởi tạo khóa | 1.509 | 57 | 26,47× |
| 1 khối | 6.431 | 66 | 97,44× |
| 16 khối | 102.904 | 1.079 | 95,37× |
| 64 khối | 411.592 | 4.295 | 95,83× |

Các vòng lặp mã hóa tại chỗ, dùng kết quả trước làm đầu vào tiếp theo. Với 64 lượt, tổng lượng xử lý tương đương 1.024 byte. Quy đổi ở 100 MHz, thông lượng lần lượt là 248,79 kB/s và 23.841,68 kB/s (1 kB = 1.000 byte). Kết quả phần mềm và phần cứng khớp, `main()` trả về 1.

Khi khóa đã sẵn sàng, từ cạnh START (T0) đến cạnh cập nhật DONE (T13) là **13 chu kỳ**. Testbench đếm cả hai đầu mút nên in 14 mốc và ước lượng `66 − 14 = 52`. Phần thời gian ngoài khoảng T0–T13 là 53 chu kỳ, gồm cả lệnh CPU, đọc ghi thanh ghi và vòng chờ. Phép đo này chưa tách riêng độ trễ của bus.

## Sơ đồ

### Đường dữ liệu và tín hiệu điều khiển

[PDF màu hai trang](docs/so_do/So_do_RISCV_AES.pdf) · [PDF đen trắng hai trang](docs/so_do/So_do_RISCV_AES-bw.pdf). Khổ A3 ngang. Các mũi tên nét đứt biểu diễn tín hiệu điều khiển. Đọc các cổng có cùng tên như một đường tín hiệu liên tục.

| Hình | Màu | Đen trắng |
|---|---|---|
| D1 · SoC, pipeline, UART và bus MMIO | [Draw.io](docs/so_do/riscv-soc-pipeline.drawio) · [PDF](docs/so_do/riscv-soc-pipeline.pdf) · [PNG](docs/so_do/riscv-soc-pipeline.png) | [Draw.io](docs/so_do/riscv-soc-pipeline-bw.drawio) · [PDF](docs/so_do/riscv-soc-pipeline-bw.pdf) · [PNG](docs/so_do/riscv-soc-pipeline-bw.png) |
| D2 · AES-128, chế độ, FSM và khóa vòng | [Draw.io](docs/so_do/aes-128-accelerator.drawio) · [PDF](docs/so_do/aes-128-accelerator.pdf) · [PNG](docs/so_do/aes-128-accelerator.png) | [Draw.io](docs/so_do/aes-128-accelerator-bw.drawio) · [PDF](docs/so_do/aes-128-accelerator-bw.pdf) · [PNG](docs/so_do/aes-128-accelerator-bw.png) |

### Tổng quan và thời gian

Các giản đồ thời gian minh họa hoạt động theo RTL. Mở PDF để phóng to, PNG để chèn vào tài liệu hoặc Draw.io để thay đổi bố cục.

| Sơ đồ | Tệp |
|---|---|
| 01 · Kiến trúc tổng thể SoC | [PDF](docs/diagrams/01_soc_tong_the.pdf) · [PNG](docs/diagrams/01_soc_tong_the.png) · [Draw.io](docs/diagrams/01_soc_tong_the.drawio) |
| 02 · Pipeline RV32I năm tầng | [PDF](docs/diagrams/02_cpu_pipeline_rv32i.pdf) · [PNG](docs/diagrams/02_cpu_pipeline_rv32i.png) · [Draw.io](docs/diagrams/02_cpu_pipeline_rv32i.drawio) |
| 03 · AES qua MMIO và máy trạng thái | [PDF](docs/diagrams/03_aes_mmio_mode.pdf) · [PNG](docs/diagrams/03_aes_mmio_mode.png) · [Draw.io](docs/diagrams/03_aes_mmio_mode.drawio) |
| 04 · Lõi mã hóa và giải mã AES | [PDF](docs/diagrams/04_aes_enc_dec_cores.pdf) · [PNG](docs/diagrams/04_aes_enc_dec_cores.png) · [Draw.io](docs/diagrams/04_aes_enc_dec_cores.drawio) |
| 05 · Tám bước giao tiếp CPU–AES | [PDF](docs/diagrams/05_luong_giao_tiep_cpu_aes.pdf) · [PNG](docs/diagrams/05_luong_giao_tiep_cpu_aes.png) · [Draw.io](docs/diagrams/05_luong_giao_tiep_cpu_aes.drawio) |
| 06 · Chuyển tiếp, dừng và xóa pipeline | [PDF](docs/diagrams/06_pipeline_timing.pdf) · [PNG](docs/diagrams/06_pipeline_timing.png) · [Draw.io](docs/diagrams/06_pipeline_timing.drawio) |
| 07 · Nạp khóa và xử lý khối AES | [PDF](docs/diagrams/07_aes_timing.pdf) · [PNG](docs/diagrams/07_aes_timing.png) · [Draw.io](docs/diagrams/07_aes_timing.drawio) |
