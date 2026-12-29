// aes_hw.h - Driver bo tang toc phan cung AES-128 (aes_mmio, dia chi goc 0x1001_0000)
//
//   Khoi 128 bit = 4 word, word 0 = byte 0..3 cua khoi (byte 0 o bit [31:24]).
//   Vi du khoa 000102030405060708090a0b0c0d0e0f -> {0x00010203, 0x04050607, ...}
//
//   Dung:
//     aes_hw_init(AES_CBC_ENC, key, iv);         // nap khoa + IV, cho khoa san sang
//     aes_hw_block(AES_CBC_ENC, in, out);         // 1 khoi; goi lien tiep cho cac khoi sau
#ifndef AES_HW_H
#define AES_HW_H

#define AES_BASE        0x10010000u
#define AES_REG(off)    (*(volatile unsigned int *)(AES_BASE + (off)))
#define AES_KEY(i)      AES_REG(0x00 + 4 * (i))
#define AES_IV(i)       AES_REG(0x10 + 4 * (i))
#define AES_DIN(i)      AES_REG(0x20 + 4 * (i))
#define AES_DOUT(i)     AES_REG(0x30 + 4 * (i))
#define AES_CTRL        AES_REG(0x40)
#define AES_STATUS      AES_REG(0x44)

// CTRL
#define AES_KEY_LOAD    0x1u
#define AES_IV_LOAD     0x2u
#define AES_START       0x4u
#define AES_MODE(m)     ((unsigned int)(m) << 4)

// STATUS
#define AES_BUSY        0x1u
#define AES_KEY_READY   0x2u
#define AES_DONE        0x4u

// Che do
#define AES_ECB_ENC     0
#define AES_ECB_DEC     1
#define AES_CBC_ENC     2
#define AES_CBC_DEC     3
#define AES_CTR         4

// Nap khoa va IV (bo dem cho CTR), cho den khi khoa san sang.
// Goi lai khi doi khoa / doi IV / bat dau mot luong du lieu moi.
static inline void aes_hw_init(int mode, const unsigned int key[4], const unsigned int iv[4])
{
    while (AES_STATUS & AES_BUSY)
        ;
    for (int i = 0; i < 4; i++) {
        AES_KEY(i) = key[i];
        AES_IV(i)  = iv ? iv[i] : 0;
    }
    AES_CTRL = AES_MODE(mode) | AES_KEY_LOAD | AES_IV_LOAD;
    while (!(AES_STATUS & AES_KEY_READY))
        ;
}

// Xu ly 1 khoi 16 byte (in, out co the trung nhau)
static inline void aes_hw_block(int mode, const unsigned int in[4], unsigned int out[4])
{
    for (int i = 0; i < 4; i++)
        AES_DIN(i) = in[i];
    AES_CTRL = AES_MODE(mode) | AES_START;
    while (!(AES_STATUS & AES_DONE))
        ;
    for (int i = 0; i < 4; i++)
        out[i] = AES_DOUT(i);
}

#endif
