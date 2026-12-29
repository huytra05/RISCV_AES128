"""Chuyen file ELF thanh 2 file hex cho $readmemh (moi dong 1 word 32-bit).

  imem.hex : dia chi 0x0000 - 0x0FFF  (dong 0 = dia chi 0x0000)
  dmem.hex : dia chi 0x1000 - 0x1FFF  (dong 0 = dia chi 0x1000)

Cach dung: python elf2hex.py <objcopy.exe> <prog.elf> <thu_muc_ra> [dmem_base] [mem_size]
  dmem_base, mem_size (hex hoac thap phan) de dung ban do bo nho lon hon,
  vd. riscv-arch-test: 0x10000 0x10000 (IMEM 0x0-0xFFFF, DMEM 0x10000-0x1FFFF)
"""
import subprocess
import sys
from pathlib import Path

IMEM_BASE, DMEM_BASE, MEM_SIZE = 0x0000, 0x1000, 0x1000


def read_bytes(objcopy, elf, out):
    """Doc tung byte theo dia chi tu dinh dang 'verilog' cua objcopy."""
    tmp = out / "prog.vh"           # objcopy tren Windows khong ghi ra stdout duoc
    subprocess.run([objcopy, "-O", "verilog", elf, str(tmp)], check=True)
    text = tmp.read_text()
    mem, addr = {}, 0
    for tok in text.split():
        if tok.startswith("@"):
            addr = int(tok[1:], 16)
        else:
            mem[addr] = int(tok, 16)
            addr += 1
    return mem


def write_hex(mem, base, path, name):
    used = [a for a in mem if base <= a < base + MEM_SIZE]
    n_words = (max(used) - base) // 4 + 1 if used else 1
    with open(path, "w") as f:
        f.write(f"// {name}: dong 0 = dia chi 0x{base:04X}, {n_words} word\n")
        for i in range(n_words):
            a = base + 4 * i
            word = sum(mem.get(a + b, 0) << (8 * b) for b in range(4))  # little-endian
            f.write(f"{word:08x}\n")
    return n_words


def mem_words(mem, base):
    used = [a for a in mem if base <= a < base + MEM_SIZE]
    n = (max(used) - base) // 4 + 1 if used else 0
    return [sum(mem.get(base + 4 * i + b, 0) << (8 * b) for b in range(4)) for i in range(n)]


# ---- Ma hoa lenh RV32I (cho doan khoi tao DMEM) ----
T0, T1 = 5, 6
def _lui(rd, imm20):      return ((imm20 & 0xFFFFF) << 12) | (rd << 7) | 0x37
def _addi(rd, rs, imm):   return ((imm & 0xFFF) << 20) | (rs << 15) | (rd << 7) | 0x13
def _sw(rs2, base, off):
    i = off & 0xFFF
    return ((i >> 5) << 25) | (rs2 << 20) | (base << 15) | (2 << 12) | ((i & 0x1F) << 7) | 0x23
def _jal0(off):           # jal x0, off
    o = off & 0x1FFFFF
    return (((o >> 20) & 1) << 31) | (((o >> 1) & 0x3FF) << 21) | (((o >> 11) & 1) << 20) | \
           (((o >> 12) & 0xFF) << 12) | 0x6F
def _li(rd, v):
    v &= 0xFFFFFFFF
    hi = ((v + 0x800) >> 12) & 0xFFFFF
    lo = v - ((hi << 12) & 0xFFFFFFFF)
    lo = ((lo + 0x800) & 0xFFF) - 0x800
    if hi == 0:
        return [_addi(rd, 0, lo)]
    return [_lui(rd, hi)] + ([_addi(rd, rd, lo)] if lo else [])


def board_image(imem, dmem):
    """IMEM tu khoi tao DMEM - de nap len board qua uart_loader (chi ghi duoc IMEM).

    imem_board[0]  = jal x0, INIT
    INIT (sau chuong trinh): ghi tung word cua dmem.hex vao DMEM (ca word 0, de xoa du
    lieu cu cua lan chay truoc), tra t0/t1 ve 0, chay lenh goc o dia chi 0 roi nhay ve 4.
    """
    w0 = imem[0]
    op = w0 & 0x7F
    if op == 0x17:                      # auipc rd, imm o PC = 0  ==  lui rd, imm
        w0 = (w0 & ~0x7F) | 0x37
    elif op in (0x6F, 0x67, 0x63):
        sys.exit("[LOI] Lenh dau chuong trinh la lenh nhay, khong tao duoc imem_board.hex")
    base = DMEM_BASE + 0x800            # sw co offset 12 bit co dau: -2048..2047
    init = _li(T0, base)
    for i, v in enumerate(dmem):
        off = DMEM_BASE + 4 * i - base
        if v == 0:
            init.append(_sw(0, T0, off))
        else:
            init += _li(T1, v) + [_sw(T1, T0, off)]
    init += [_addi(T0, 0, 0), _addi(T1, 0, 0), w0]
    start = len(imem)
    init.append(_jal0(4 - 4 * (start + len(init))))
    img = [_jal0(4 * start)] + imem[1:] + init
    if len(img) > MEM_SIZE // 4:
        sys.exit(f"[LOI] imem_board.hex {len(img)} lenh > {MEM_SIZE // 4}")
    return img


def main():
    global DMEM_BASE, MEM_SIZE
    objcopy, elf, out = sys.argv[1], sys.argv[2], Path(sys.argv[3])
    if len(sys.argv) > 4:
        DMEM_BASE = int(sys.argv[4], 0)
    if len(sys.argv) > 5:
        MEM_SIZE = int(sys.argv[5], 0)
    out.mkdir(parents=True, exist_ok=True)
    mem = read_bytes(objcopy, elf, out)
    bad = [a for a in mem if a >= DMEM_BASE + MEM_SIZE]
    if bad:
        sys.exit(f"[LOI] Co du lieu ngoai DMEM tai 0x{min(bad):X}")
    ni = write_hex(mem, IMEM_BASE, out / "imem.hex", "IMEM")
    nd = write_hex(mem, DMEM_BASE, out / "dmem.hex", "DMEM")
    print(f"imem.hex: {ni} lenh ({ni * 4} byte / {MEM_SIZE})")
    print(f"dmem.hex: {nd} word du lieu ban dau")
    if DMEM_BASE == 0x1000 and MEM_SIZE == 0x1000:      # ban do bo nho cua board
        img = board_image(mem_words(mem, IMEM_BASE), mem_words(mem, DMEM_BASE))
        with open(out / "imem_board.hex", "w") as f:
            f.write(f"// IMEM cho board (tu khoi tao DMEM): {len(img)} lenh\n")
            f.writelines(f"{w:08x}\n" for w in img)
        print(f"imem_board.hex: {len(img)} lenh (nap len board bang send_hex.ps1)")


if __name__ == "__main__":
    main()
