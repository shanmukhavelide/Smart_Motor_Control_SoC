/* =============================================================================
 * Smart Motor Control SoC - RISC-V VeeR EL2 Bare-Metal Startup (crt0.S)
 * ============================================================================= */
.section .text.init
.align 4
.global _start

_start:
    /* Set trap handler */
    la   t0, _trap
    csrw mtvec, t0

    /* Configure VeeR EL2 MRAC CSR (0x7C0):
     * Region 0x0 (0x0000_0000 IMEM): 2'b01 (I-cacheable, non-side-effect)
     * Region 0x1 (0x1000_0000 DMEM): 2'b00 (non-cacheable, non-side-effect)
     * Region 0x4 (0x4000_0000 MMIO): 2'b10 (non-cacheable, strict side-effect)
     */
    li   t0, 0x00000201
    csrw 0x7c0, t0

    /* Initialize stack pointer to top of DMEM */
    la   sp, _stack_top

    /* Copy .data section from IMEM (_sidata) to DMEM (_sdata.._edata) */
    la   t0, _sidata
    la   t1, _sdata
    la   t2, _edata
1:
    bgeu t1, t2, 2f
    lw   t3, 0(t0)
    sw   t3, 0(t1)
    addi t0, t0, 4
    addi t1, t1, 4
    j    1b
2:

    /* Zero .bss section in DMEM (_sbss.._ebss) */
    la   t1, _sbss
    la   t2, _ebss
3:
    bgeu t1, t2, 4f
    sw   zero, 0(t1)
    addi t1, t1, 4
    j    3b
4:

    /* Jump to C main() */
    call main

_halt:
    wfi
    j    _halt

.align 4
_trap:
    /* On unexpected trap, drive 0xDEAD on GPIO_OUT (0x4000_2180) and halt */
    li   t0, 0x40002008
    li   t1, 0x55555555
    sw   t1, 0(t0)
    li   t0, 0x40002180
    li   t1, 0x0000DEAD
    sw   t1, 0(t0)
    j    _halt
