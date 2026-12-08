/**
 * =============================================================================
 * Smart ControlSoC - GPIO External Roll-Number Polling C Test
 * =============================================================================
 * Description : Bare-metal C test compiled/preloaded for the RISC-V processor.
 *               1. Configures GPIO Pins [31:0] as Inputs and enables input
 *                  sampling (GPIO_MODE_0 = 0, GPIO_MODE_1 = 0, GPIO_EN = 0xFFFFFFFF).
 *               2. Continuously polls GPIO_IN (0x4000_2100) across AXI Port M02
 *                  until external GPIO VIP writes roll-number data 0x00735179
 *                  (representing 735_179).
 *               3. Verifies the polled register data matches 0x00735179.
 * =============================================================================
 */

#include <stdio.h>
#include <stdint.h>
#include <stdbool.h>
#include "soc_memory_map.h"

#define ROLL_NUMBER_DATA   0x00735179U
#define MAX_POLL_ITERS     500U

#ifdef SIMULATION_HOST
#define MOCK_MEM_SIZE 0x10000U
static uint8_t mock_mem[MOCK_MEM_SIZE];
static uint32_t host_poll_cnt = 0;

static inline uint32_t *get_mock_ptr(uint32_t addr) {
    uint32_t offset = (addr - UART_BASE) % MOCK_MEM_SIZE;
    return (uint32_t *)&mock_mem[offset];
}

uint32_t host_mmio_read(uint32_t addr) {
    if (addr == GPIO_REG_IN) {
        host_poll_cnt++;
        if (host_poll_cnt >= 3U) {
            *get_mock_ptr(GPIO_REG_IN) = ROLL_NUMBER_DATA;
        }
    }
    return *get_mock_ptr(addr);
}

void host_mmio_write(uint32_t addr, uint32_t data) {
    *get_mock_ptr(addr) = data;
}
#endif

#ifdef DUMP_HEX
static FILE *hex_fp = NULL;

static void hex_emit(const char *op, uint32_t addr, uint32_t data) {
    if (hex_fp != NULL) {
        fprintf(hex_fp, "%s %08X %08X\n", op, addr, data);
    }
}
#else
#define hex_emit(op, addr, data) ((void)0)
#endif

int main(void) {
    uint32_t polled_val = 0U;
    uint32_t iter = 0U;
    bool matched = false;

#ifdef DUMP_HEX
    hex_fp = fopen("gpio_rollnum_poll.hex", "w");
    if (hex_fp != NULL) {
        fprintf(hex_fp, "# Smart ControlSoC C Test Preloaded MMIO Trace (from sw/gpio_rollnum_poll.c)\n");
        fprintf(hex_fp, "# Target Roll Number: 735_179 -> 0x00735179\n");
        fprintf(hex_fp, "# Format: <OP: W=Write, R=Read, P=PollUntilMatch> <ADDR_HEX> <DATA_HEX>\n");
    }
#endif

    // 1. Configure all 32 GPIO pins as Input (MODE = 2'b00)
    mmio_write32(GPIO_REG_MODE_0, 0x00000000U);
    hex_emit("W", GPIO_REG_MODE_0, 0x00000000U);

    mmio_write32(GPIO_REG_MODE_1, 0x00000000U);
    hex_emit("W", GPIO_REG_MODE_1, 0x00000000U);

    // 2. Enable input sampling on all 32 GPIO pins
    mmio_write32(GPIO_REG_EN, 0xFFFFFFFFU);
    hex_emit("W", GPIO_REG_EN, 0xFFFFFFFFU);

    // 3. Poll GPIO_IN (0x4000_2100) until external VIP drives 0x00735179 (735_179)
    hex_emit("P", GPIO_REG_IN, ROLL_NUMBER_DATA);
    for (iter = 0U; iter < MAX_POLL_ITERS; iter++) {
        polled_val = mmio_read32(GPIO_REG_IN);
        if (polled_val == ROLL_NUMBER_DATA) {
            matched = true;
            break;
        }
    }

    // 4. Final readback & verification
    polled_val = mmio_read32(GPIO_REG_IN);
    hex_emit("R", GPIO_REG_IN, ROLL_NUMBER_DATA);

#ifdef DUMP_HEX
    if (hex_fp != NULL) {
        fclose(hex_fp);
        hex_fp = NULL;
    }
#endif

    if (matched && (polled_val == ROLL_NUMBER_DATA)) {
        printf("[C TEST PASS] GPIO_IN (0x%08X) polled 0x%08X == 0x%08X (Roll No: 735_179) in %u polls.\n",
               GPIO_REG_IN, polled_val, ROLL_NUMBER_DATA, iter + 1U);
        return 0;
    } else {
        printf("[C TEST FAIL] GPIO_IN (0x%08X) read 0x%08X != expected 0x%08X.\n",
               GPIO_REG_IN, polled_val, ROLL_NUMBER_DATA);
        return 1;
    }
}
