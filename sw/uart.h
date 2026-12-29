// uart.h - Ham UART cho CPU RISC-V (ngoai vi uart_mmio, 115200 baud 8N1)
//   0x1000_0000 UART_TX     : ghi 1 byte de gui
//   0x1000_0004 UART_STATUS : bit0 = TX ban, bit1 = RX co byte moi
//   0x1000_0008 UART_RX     : doc byte vua nhan
#ifndef UART_H
#define UART_H

#define UART_TX     (*(volatile unsigned int *)0x10000000)
#define UART_STATUS (*(volatile unsigned int *)0x10000004)
#define UART_RX     (*(volatile unsigned int *)0x10000008)

#define UART_TX_BUSY  1u
#define UART_RX_READY 2u

static inline void uart_putc(char c)
{
    while (UART_STATUS & UART_TX_BUSY)
        ;
    UART_TX = (unsigned char)c;
}

static inline void uart_flush(void)            // cho TX gui xong byte cuoi
{
    while (UART_STATUS & UART_TX_BUSY)
        ;
}

static inline int uart_getc(void)            // cho den khi co byte
{
    while (!(UART_STATUS & UART_RX_READY))
        ;
    return UART_RX & 0xFF;
}

static inline int uart_rx_ready(void)        // kiem tra, khong cho
{
    return (UART_STATUS & UART_RX_READY) != 0;
}

static void uart_puts(const char *s)
{
    while (*s)
        uart_putc(*s++);
}

static void uart_putu(unsigned int v)        // in so khong dau he 10
{
    char buf[10];
    int i = 0;
    do {
        buf[i++] = (char)('0' + v % 10);
        v /= 10;
    } while (v);
    while (i)
        uart_putc(buf[--i]);
}

static void uart_puti(int v)                 // in so co dau he 10
{
    if (v < 0) {
        uart_putc('-');
        uart_putu(0u - (unsigned int)v);
    } else {
        uart_putu((unsigned int)v);
    }
}

static void uart_puthex(unsigned int v)      // in 0xXXXXXXXX
{
    uart_puts("0x");
    for (int s = 28; s >= 0; s -= 4)
        uart_putc("0123456789ABCDEF"[(v >> s) & 0xF]);
}

#endif
