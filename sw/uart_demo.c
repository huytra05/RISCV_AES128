// uart_demo.c - Demo UART tren CPU RISC-V pipeline (board Arty A7)
//   1. Gui loi chao va ket qua tinh toan len may tinh
//   2. Nhan ky tu tu may tinh, doi chu thuong -> chu hoa roi gui lai (echo)
//   3. Nhan ESC de ket thuc, main() tra ve tong 1..100 = 5050 (in ra x10 khi HALT)
#include "uart.h"

int main(void)
{
    uart_puts("\r\n=== RISC-V RV32I pipeline 5 tang ===\r\n");

    unsigned int s = 0;
    for (int i = 1; i <= 100; i++)
        s += i;
    uart_puts("Tong 1..100 = ");
    uart_putu(s);
    uart_puts(" (");
    uart_puthex(s);
    uart_puts(")\r\n");

    uart_puts("Go phim bat ky, CPU gui lai chu hoa. ESC de thoat.\r\n");
    for (;;) {
        int c = uart_getc();
        if (c == 27)                    // ESC
            break;
        if (c == '\r') {
            uart_puts("\r\n");
            continue;
        }
        if (c >= 'a' && c <= 'z')
            c -= 'a' - 'A';
        uart_putc((char)c);
    }

    uart_puts("\r\nBye!\r\n");
    uart_flush();
    return (int)s;
}
