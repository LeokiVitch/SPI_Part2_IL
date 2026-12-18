#include <stdint.h>
#include <stdlib.h>
#include <ctype.h>

#include "platform.h"
#include "sleep.h"
#include "xil_io.h"
#include "xil_printf.h"

#define SPI_CTRL_BASE    0x43C00000U
#define FPGA_REV_REG     0x00U
#define SW_RST_REG       0x04U
#define SPI_CTRL_REG     0x08U
#define SPI_STATUS_REG   0x0CU
#define SPI_TX_REG       0x10U
#define SPI_RX_REG       0x14U
#define SPI_CLK_DIV_REG  0x18U

#define SPI_START        0x01U
#define SPI_EN           0x02U
#define SPI_BUSY         0x01U
#define SPI_DONE         0x02U
#define SPI_SW_RESET     0x01U

#define SYS_CLK_HZ       50000000U
#define DIV_MIN          0x06U
#define DIV_MAX          0x18U
#define POLL_LIMIT       1000U
#define POLL_DELAY_US    10U
#define SAMPLE_COUNT     16U
#define SAMPLE_DELAY_US  100000U
#define STUDENT_NAME     "Isaac E Lewis"

extern char inbyte(void);
extern void outbyte(char c);

static uint32_t read_reg(uint32_t offset)
{
    return Xil_In32(SPI_CTRL_BASE + offset);
}

static void write_reg(uint32_t offset, uint32_t value)
{
    Xil_Out32(SPI_CTRL_BASE + offset, value);
}

static unsigned int light_level(uint32_t frame)
{
    return (unsigned int)((frame >> 5) & 0xFFU);
}

static int read_spi_word(uint32_t *frame)
{
    unsigned int poll;
    uint32_t enable;

    // Wait for any previous transfer and consume its stale DONE status.
    for (poll = 0; poll < POLL_LIMIT; ++poll) {
        if ((read_reg(SPI_STATUS_REG) & SPI_BUSY) == 0U)
            break;
        usleep(POLL_DELAY_US);
    }
    if (poll == POLL_LIMIT) {
        xil_printf("Timeout waiting for SPI to become idle.\r\n");
        return 0;
    }

    enable = read_reg(SPI_CTRL_REG) & SPI_EN;
    write_reg(SPI_TX_REG, 0U);
    write_reg(SPI_CTRL_REG, enable | SPI_START);

    // DONE proves a new transfer completed, even if software missed BUSY.
    // The read clears DONE, so make the decision using this same read.
    for (poll = 0; poll < POLL_LIMIT; ++poll) {
        uint32_t status = read_reg(SPI_STATUS_REG);
        if ((status & (SPI_BUSY | SPI_DONE)) == SPI_DONE) {
            *frame = read_reg(SPI_RX_REG) & 0xFFFFU;
            return 1;
        }
        usleep(POLL_DELAY_US);
    }

    if (enable == 0U)
        xil_printf("SPI read timed out. SPI is disabled. Press 2 to enable.\r\n");
    else
        xil_printf("SPI read timed out waiting for DONE.\r\n");
    return 0;
}

static void print_one_sample(void)
{
    uint32_t frame;

    if (read_spi_word(&frame))
        xil_printf("RX_DATA = 0x%04x  Light level = %u\r\n",
                   (unsigned int)frame, light_level(frame));
}

static void print_registers(void)
{
    static const struct {
        const char *name;
        uint32_t offset;
    } registers[] = {
        {"FPGA_REV_REG", FPGA_REV_REG},
        {"SW_RST_REG", SW_RST_REG},
        {"SPI_CTRL_REG", SPI_CTRL_REG},
        {"SPI_STATUS_REG", SPI_STATUS_REG},
        {"SPI_TX_REG", SPI_TX_REG},
        {"SPI_RX_REG", SPI_RX_REG},
        {"SPI_CLK_DIV_REG", SPI_CLK_DIV_REG}
    };
    uint32_t rx = 0U;
    unsigned int i;

    for (i = 0; i < sizeof(registers) / sizeof(registers[0]); ++i) {
        uint32_t value = read_reg(registers[i].offset);
        xil_printf("%s  [0x%02x] = 0x%08x\r\n", registers[i].name,
                   (unsigned int)registers[i].offset, (unsigned int)value);
        if (registers[i].offset == SPI_RX_REG)
            rx = value;
    }
    xil_printf("Light level = %u\r\n", light_level(rx));
}

static void set_clock_divider(void)
{
    char line[24];
    const char *first;
    char *end;
    unsigned int length = 0;
    int overflow = 0;
    unsigned long value;
    uint32_t readback;

    xil_printf("Enter a hexadecimal divider (06 to 18), then Enter: ");
    for (;;) {
        char c = inbyte();

        if (c == '\r' || c == '\n') {
            if (length != 0 || overflow)
                break;
        } else if (c == '\b' || c == 127) {
            if (length != 0 && !overflow) {
                --length;
                xil_printf("\b \b");
            }
        } else if (c >= ' ' && c <= '~') {
            if (length < sizeof(line) - 1U && !overflow)
                line[length++] = c;
            else
                overflow = 1;
            outbyte(c);
        }
    }
    xil_printf("\r\n");
    line[length] = '\0';

    first = line;
    while (isspace((unsigned char)*first))
        ++first;
    value = strtoul(first, &end, 16);
    while (isspace((unsigned char)*end))
        ++end;
    if (overflow || !isxdigit((unsigned char)*first) || *end != '\0' ||
        value < DIV_MIN || value > DIV_MAX) {
        xil_printf("Invalid divider. Enter a hex value from 0x06 to 0x18.\r\n");
        return;
    }

    write_reg(SPI_CLK_DIV_REG, (uint32_t)value);
    readback = read_reg(SPI_CLK_DIV_REG);
    if (readback != (uint32_t)value) {
        xil_printf("Divider readback mismatch. Read 0x%08x.\r\n",
                   (unsigned int)readback);
        return;
    }
    xil_printf("CLK_DIV = 0x%02x  SCLK = %u Hz\r\n", (unsigned int)readback,
               (unsigned int)(SYS_CLK_HZ / (2U * (readback + 1U))));
}

static void print_sample_statistics(void)
{
    unsigned int minimum = 255U;
    unsigned int maximum = 0U;
    unsigned int total = 0U;
    unsigned int average_hundredths;
    unsigned int i;

    for (i = 0; i < SAMPLE_COUNT; ++i) {
        uint32_t frame;
        unsigned int sample;

        if (!read_spi_word(&frame)) {
            xil_printf("Stopped after %u of %u samples.\r\n", i, SAMPLE_COUNT);
            return;
        }
        sample = light_level(frame);
        if (sample < minimum)
            minimum = sample;
        if (sample > maximum)
            maximum = sample;
        total += sample;
        if (i + 1U < SAMPLE_COUNT)
            usleep(SAMPLE_DELAY_US);
    }

    average_hundredths = (100U * total + SAMPLE_COUNT / 2U) / SAMPLE_COUNT;
    xil_printf("%u samples  Min = %u  Average = %u.%02u  Max = %u\r\n",
               SAMPLE_COUNT, minimum, average_hundredths / 100U,
               average_hundredths % 100U, maximum);
}

static void print_menu(void)
{
    xil_printf("\r\nECE 520/L SPI Ambient Light Sensor - %s\r\n", STUDENT_NAME);
    xil_printf("1  Read one light sample\r\n");
    xil_printf("2  Enable the SPI controller\r\n");
    xil_printf("3  Disable the SPI controller\r\n");
    xil_printf("4  Print all registers and light level\r\n");
    xil_printf("5  Set the clock divider in hexadecimal\r\n");
    xil_printf("6  Read 16 light samples and print statistics\r\n");
    xil_printf("h  Show this menu\r\n");
    xil_printf("r  Reset the SPI transfer logic\r\n");
}

int main(void)
{
    init_platform();
    write_reg(SPI_CTRL_REG, 0U);
    write_reg(SW_RST_REG, SPI_SW_RESET);
    write_reg(SPI_CLK_DIV_REG, DIV_MAX);
    write_reg(SPI_TX_REG, 0U);

    xil_printf("\r\nFPGA revision = 0x%08x\r\n",
               (unsigned int)read_reg(FPGA_REV_REG));
    print_menu();

    while (1) {
        char command;

        xil_printf("\r\nCommand: ");
        do {
            command = inbyte();
        } while (command == '\r' || command == '\n');
        xil_printf("%c\r\n", command);

        switch (command) {
        case '1':
            print_one_sample();
            break;
        case '2':
            write_reg(SPI_CTRL_REG, SPI_EN);
            xil_printf("SPI enabled.\r\n");
            break;
        case '3':
            write_reg(SPI_CTRL_REG, 0U);
            xil_printf("SPI disabled.\r\n");
            break;
        case '4':
            print_registers();
            break;
        case '5':
            set_clock_divider();
            break;
        case '6':
            print_sample_statistics();
            break;
        case 'h':
            print_menu();
            break;
        case 'r':
            write_reg(SW_RST_REG, SPI_SW_RESET);
            xil_printf("SPI reset issued. Enable, divider, and TX settings retained.\r\n");
            break;
        default:
            xil_printf("Unknown command. Press h for help.\r\n");
            break;
        }
    }
}
