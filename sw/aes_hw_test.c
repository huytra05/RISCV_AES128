// aes_hw_test.c - Kiem tra bo tang toc phan cung AES-128 (aes_mmio) tu CPU RISC-V
//   Vector chuan: FIPS-197 C.1 (ECB), NIST SP 800-38A F.2.1/F.2.2 (CBC), F.5.1 (CTR)
//   In ket qua qua UART; main() tra ve 1 = tat ca dung, 10+n = loi o phep thu n.
//   Vector duoc gan bang lenh (khong dung .rodata) de chay duoc ca khi DMEM khong nap san.
// EXPECT: 1
#include "uart.h"
#include "aes_hw.h"

typedef unsigned int u32;

static void set4(u32 *d, u32 a, u32 b, u32 c, u32 e) { d[0] = a; d[1] = b; d[2] = c; d[3] = e; }

static int eq4(const u32 *a, const u32 *b)
{
    return a[0] == b[0] && a[1] == b[1] && a[2] == b[2] && a[3] == b[3];
}

static void put_blk(const u32 *b)
{
    for (int i = 0; i < 4; i++)
        for (int s = 28; s >= 0; s -= 4)
            uart_putc("0123456789abcdef"[(b[i] >> s) & 0xF]);
}

static int report(int n, const char *name, const u32 *got, const u32 *exp)
{
    int ok = eq4(got, exp);
    uart_puts(name);
    put_blk(got);
    uart_puts(ok ? "  OK\r\n" : "  SAI\r\n");
    return ok ? 0 : 10 + n;
}

int main(void)
{
    u32 key[4], iv[4], p1[4], p2[4], c1[4], c2[4], out[4];
    int err = 0, e;

    uart_puts("\r\n=== AES-128 phan cung tren RISC-V ===\r\n");

    // ---- 1, 2. FIPS-197 C.1: ECB ma hoa / giai ma ----
    set4(key, 0x00010203, 0x04050607, 0x08090a0b, 0x0c0d0e0f);
    set4(p1,  0x00112233, 0x44556677, 0x8899aabb, 0xccddeeff);
    set4(c1,  0x69c4e0d8, 0x6a7b0430, 0xd8cdb780, 0x70b4c55a);
    aes_hw_init(AES_ECB_ENC, key, 0);
    aes_hw_block(AES_ECB_ENC, p1, out);
    if ((e = report(1, "ECB enc : ", out, c1))) err = e;
    aes_hw_block(AES_ECB_DEC, c1, out);
    if ((e = report(2, "ECB dec : ", out, p1)) && !err) err = e;

    // ---- 3, 4. SP 800-38A F.2.1: CBC ma hoa 2 khoi ----
    set4(key, 0x2b7e1516, 0x28aed2a6, 0xabf71588, 0x09cf4f3c);
    set4(iv,  0x00010203, 0x04050607, 0x08090a0b, 0x0c0d0e0f);
    set4(p1,  0x6bc1bee2, 0x2e409f96, 0xe93d7e11, 0x7393172a);
    set4(p2,  0xae2d8a57, 0x1e03ac9c, 0x9eb76fac, 0x45af8e51);
    set4(c1,  0x7649abac, 0x8119b246, 0xcee98e9b, 0x12e9197d);
    set4(c2,  0x5086cb9b, 0x507219ee, 0x95db113a, 0x917678b2);
    aes_hw_init(AES_CBC_ENC, key, iv);
    aes_hw_block(AES_CBC_ENC, p1, out);
    if ((e = report(3, "CBC enc1: ", out, c1)) && !err) err = e;
    aes_hw_block(AES_CBC_ENC, p2, out);
    if ((e = report(4, "CBC enc2: ", out, c2)) && !err) err = e;

    // ---- 5, 6. SP 800-38A F.2.2: CBC giai ma ----
    aes_hw_init(AES_CBC_DEC, key, iv);
    aes_hw_block(AES_CBC_DEC, c1, out);
    if ((e = report(5, "CBC dec1: ", out, p1)) && !err) err = e;
    aes_hw_block(AES_CBC_DEC, c2, out);
    if ((e = report(6, "CBC dec2: ", out, p2)) && !err) err = e;

    // ---- 7, 8. SP 800-38A F.5.1: CTR ----
    set4(iv,  0xf0f1f2f3, 0xf4f5f6f7, 0xf8f9fafb, 0xfcfdfeff);
    set4(c1,  0x874d6191, 0xb620e326, 0x1bef6864, 0x990db6ce);
    set4(c2,  0x9806f66b, 0x7970fdff, 0x8617187b, 0xb9fffdff);
    aes_hw_init(AES_CTR, key, iv);
    aes_hw_block(AES_CTR, p1, out);
    if ((e = report(7, "CTR 1   : ", out, c1)) && !err) err = e;
    aes_hw_block(AES_CTR, p2, out);
    if ((e = report(8, "CTR 2   : ", out, c2)) && !err) err = e;

    uart_puts(err ? "=== CO LOI ===\r\n" : "=== TAT CA DUNG ===\r\n");
    uart_flush();
    return err ? err : 1;
}
