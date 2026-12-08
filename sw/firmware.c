/**
 * =============================================================================
 * Smart Motor Control SoC - Bare-Metal RISC-V Firmware Self-Test
 * =============================================================================
 * Runs on the VeeR EL2 RISC-V CPU out of IMEM (0x0000_0000) and DMEM
 * (0x1000_0000), exercising all mandatory and motor-control peripherals:
 *   1. DMEM (.data initialized globals, .bss arrays, stack)
 *   2. 64-bit Timer (CFG0, monotonic mtime, compare match IRQ, W1C)
 *   3. UART (40-cycle baud div for fast sim, 8N1, TX 'M')
 *   4. SPI Master (RCLK=2, Master mode, TX 0xA5 / RX)
 *   5. PWM Generator (50% duty = 128/256)
 *   6. 7-Segment Display (0x1234 with DP=0x2, hex decode, refresh_div=4)
 *   7. GPIO (Outputs 0x0000900D on pass, 0x0000DEAD on failure)
 * =============================================================================
 */

#include "soc_memory_map.h"

static volatile uint32_t dmem_init_data[4] = {
    0x11223344U, 0x55667788U, 0xA5A55A5AU, 0x12345678U
};

static volatile uint32_t dmem_bss_buf[4];

int main(void) {
    uint32_t ok = 1U;

    // Configure GPIO[15:0] as Push-Pull Outputs (2'b01 per pin)
    mmio_write32(GPIO_REG_MODE_0, 0x55555555U);
    mmio_write32(GPIO_REG_OUT,    0x00000001U); // Boot heartbeat

    // 1. Verify DMEM (.data copy, .bss zero-init, and R/W)
    if (dmem_init_data[0] != 0x11223344U || dmem_init_data[3] != 0x12345678U) {
        ok = 0U;
    }
    if (dmem_bss_buf[0] != 0U || dmem_bss_buf[3] != 0U) {
        ok = 0U;
    }
    dmem_bss_buf[1] = 0xCAFE1234U;
    if (dmem_bss_buf[1] != 0xCAFE1234U) {
        ok = 0U;
    }

    // 2. Verify 64-bit Hardware Timer (Port M04)
    mmio_write32(TIMER_REG_CFG0, 0x00010000U); // Prescaler=0, Step=1
    mmio_write32(TIMER_REG_CTRL, 0x00000001U); // Active=1
    uint32_t t0 = mmio_read32(TIMER_REG_V_LOWER0);
    mmio_write32(TIMER_REG_COMPARE_U0, 0U);
    mmio_write32(TIMER_REG_COMPARE_L0, t0 + 40U);
    mmio_write32(TIMER_REG_INTR_ENABLE0, 1U);
    for (uint32_t i = 0U; i < 200U; i++) {
        if (mmio_read32(TIMER_REG_INTR_STATE0) & 1U) {
            break;
        }
    }
    if ((mmio_read32(TIMER_REG_INTR_STATE0) & 1U) == 0U) {
        ok = 0U;
    }
    mmio_write32(TIMER_REG_COMPARE_L0, 0xFFFFFFFFU);
    mmio_write32(TIMER_REG_INTR_STATE0, 1U); // W1C
    if ((mmio_read32(TIMER_REG_INTR_STATE0) & 1U) != 0U) {
        ok = 0U;
    }

    // 3. Configure & Transmit on UART (Port M02)
    mmio_write32(UART_REG_LCR,      0x80U); // DLAB=1
    mmio_write32(UART_REG_BAUD_DIV, 40U);   // 40 cycles/bit for fast sim
    mmio_write32(UART_REG_LCR,      0x03U); // 8N1
    mmio_write32(UART_REG_RBR_THR,  (uint32_t)'M');

    // 4. Configure & Transmit on SPI Master (Port M05)
    mmio_write32(SPI_REG_RCLK, 2U);
    mmio_write32(SPI_REG_CR,   0x00000086U); // Manual SS, Master, SPE
    mmio_write32(SPI_REG_SSR,  0xFFFFFFFEU); // Assert CS0 LOW
    mmio_write32(SPI_REG_DTR,  0x000000A5U);
    for (uint32_t i = 0U; i < 500U; i++) {
        if ((mmio_read32(SPI_REG_SR) & 0x1U) == 0U) { // RX not empty
            break;
        }
    }
    (void)mmio_read32(SPI_REG_DRR);
    mmio_write32(SPI_REG_SSR, 0xFFFFFFFFU); // Deassert CS0 HIGH

    // 5. Configure PWM Duty Cycle = 50% (128 / 256) (Port M07)
    mmio_write32(PWM_REG_DUTY, 128U);
    if (mmio_read32(PWM_REG_DUTY) != 128U) {
        ok = 0U;
    }

    // 6. Configure 7-Segment Display = 0x1234, DP=0x2, Enable=1, Decode=1, Div=4 (Port M06)
    mmio_write32(SEVEN_SEG_REG_DATA, 0x00001234U);
    mmio_write32(SEVEN_SEG_REG_DP,   0x00000002U);
    mmio_write32(SEVEN_SEG_REG_CTRL, 0x00000043U);
    if ((mmio_read32(SEVEN_SEG_REG_DATA) & 0xFFFFU) != 0x1234U) {
        ok = 0U;
    }

    // 7. Signal Pass / Fail on GPIO_OUT
    if (ok) {
        mmio_write32(GPIO_REG_OUT, 0x0000900DU);
    } else {
        mmio_write32(GPIO_REG_OUT, 0x0000DEADU);
    }

    return ok ? 0 : 1;
}
