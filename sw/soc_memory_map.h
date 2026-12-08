#ifndef SOC_MEMORY_MAP_H
#define SOC_MEMORY_MAP_H

#include <stdint.h>
#include <stdbool.h>

// =============================================================================
// Smart Motor Control SoC Memory Map (2x8 AXI4 Crossbar Interconnect)
// =============================================================================
#define IMEM_BASE               0x00000000U // Port M00 / IFU: Instruction Memory (64KB)
#define DMEM_BASE               0x10000000U // Port M01: Data Memory (64KB)
#define UART_BASE               0x40000000U // Port M02: AXI UART (4KB)
#define GPIO_BASE               0x40002000U // Port M03: 32-bit GPIO Controller (4KB)
#define TIMER_BASE              0x40004000U // Port M04: Hardware 64-bit Timer (4KB)
#define SPI_BASE                0x40006000U // Port M05: SPI Master Controller (4KB)
#define SEVEN_SEG_BASE          0x40008000U // Port M06: 4-Digit 7-Segment Display (4KB)
#define PWM_BASE                0x4000A000U // Port M07: PWM Generator (4KB)

// =============================================================================
// 1. UART Peripheral Register Offsets (Port M02)
// =============================================================================
#define UART_REG_RBR_THR        (UART_BASE + 0x00U)
#define UART_REG_IER            (UART_BASE + 0x04U)
#define UART_REG_BAUD_DIV       (UART_BASE + 0x08U)
#define UART_REG_LCR            (UART_BASE + 0x0CU)
#define UART_REG_LSR            (UART_BASE + 0x14U)

#define UART_LSR_DR             (1U << 0)
#define UART_LSR_THRE           (1U << 5)
#define UART_LSR_TEMT           (1U << 6)

// =============================================================================
// 2. GPIO Controller Register Offsets (Port M03)
// =============================================================================
#define GPIO_REG_INFO           (GPIO_BASE + 0x000U)
#define GPIO_REG_CFG            (GPIO_BASE + 0x004U)
#define GPIO_REG_MODE_0         (GPIO_BASE + 0x008U)
#define GPIO_REG_MODE_1         (GPIO_BASE + 0x00CU)
#define GPIO_REG_EN             (GPIO_BASE + 0x080U)
#define GPIO_REG_IN             (GPIO_BASE + 0x100U)
#define GPIO_REG_OUT            (GPIO_BASE + 0x180U)
#define GPIO_REG_SET            (GPIO_BASE + 0x200U)
#define GPIO_REG_CLEAR          (GPIO_BASE + 0x280U)
#define GPIO_REG_TOGGLE         (GPIO_BASE + 0x300U)
#define GPIO_REG_INTRPT_RISE_EN (GPIO_BASE + 0x380U)
#define GPIO_REG_INTRPT_FALL_EN (GPIO_BASE + 0x400U)
#define GPIO_REG_INTRPT_STATUS  (GPIO_BASE + 0x580U)

// =============================================================================
// 3. Hardware Timer Register Offsets (Port M04)
// =============================================================================
#define TIMER_REG_ALERT_TEST    (TIMER_BASE + 0x000U)
#define TIMER_REG_CTRL          (TIMER_BASE + 0x004U)
#define TIMER_REG_INTR_ENABLE0  (TIMER_BASE + 0x100U)
#define TIMER_REG_INTR_STATE0   (TIMER_BASE + 0x104U)
#define TIMER_REG_INTR_TEST0    (TIMER_BASE + 0x108U)
#define TIMER_REG_CFG0          (TIMER_BASE + 0x10CU)
#define TIMER_REG_V_LOWER0      (TIMER_BASE + 0x110U)
#define TIMER_REG_V_UPPER0      (TIMER_BASE + 0x114U)
#define TIMER_REG_COMPARE_L0    (TIMER_BASE + 0x118U)
#define TIMER_REG_COMPARE_U0    (TIMER_BASE + 0x11CU)

// =============================================================================
// 4. SPI Controller Register Offsets (Port M05)
// =============================================================================
#define SPI_REG_RCLK            (SPI_BASE + 0x30U)
#define SPI_REG_SRR             (SPI_BASE + 0x40U)
#define SPI_REG_CR              (SPI_BASE + 0x60U)
#define SPI_REG_SR              (SPI_BASE + 0x64U)
#define SPI_REG_DTR             (SPI_BASE + 0x68U)
#define SPI_REG_DRR             (SPI_BASE + 0x6CU)
#define SPI_REG_SSR             (SPI_BASE + 0x70U)

// =============================================================================
// 5. 7-Segment Display Controller Register Offsets (Port M06)
// =============================================================================
#define SEVEN_SEG_REG_DATA      (SEVEN_SEG_BASE + 0x00U)
#define SEVEN_SEG_REG_CTRL      (SEVEN_SEG_BASE + 0x04U)
#define SEVEN_SEG_REG_DP        (SEVEN_SEG_BASE + 0x08U)
#define SEVEN_SEG_REG_RAW       (SEVEN_SEG_BASE + 0x0CU)
#define SEVEN_SEG_REG_STAT      (SEVEN_SEG_BASE + 0x10U)

// =============================================================================
// 6. PWM Generator Register Offsets (Port M07)
// =============================================================================
#define PWM_REG_DUTY            (PWM_BASE + 0x00U)

// =============================================================================
// MMIO Low-Level Access Primitives
// =============================================================================
static inline uint32_t mmio_read32(uintptr_t addr) {
    return *(volatile uint32_t *)addr;
}

static inline void mmio_write32(uintptr_t addr, uint32_t val) {
    *(volatile uint32_t *)addr = val;
}

#endif // SOC_MEMORY_MAP_H
