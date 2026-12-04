/* Wishbone driver for the CF_PLL_100M reference controller.
 * Include firmware_apis.h first so print() and the GPIO helpers exist.
 * caravel-cocotb compiles one C file, so the driver is header-only.
 */
#ifndef CF_PLL_DEMO_H
#define CF_PLL_DEMO_H

#include <stdint.h>
#include "pll_points.h"

/* Set to 1 if ChipFoundry confirms the PSoC Q-1 register encoding. */
#ifndef CF_PLL_Q_MINUS_ONE
#define CF_PLL_Q_MINUS_ONE 0
#endif

#define PLL_BASE 0x30000000u

#define PLL_ID     0u
#define PLL_CTRL   1u
#define PLL_DIV    2u
#define PLL_ANA    3u
#define PLL_ACTIVE 4u
#define PLL_STATUS 5u
#define PLL_IRQ    6u
#define PLL_FILT   7u
#define PLL_TMO    8u
#define PLL_TIME   9u
#define PLL_FM     10u
#define PLL_WIN    11u
#define PLL_MIN    12u
#define PLL_MAX    13u
#define PLL_CPLL   14u
#define PLL_CREF   15u
#define PLL_CP     16u
#define PLL_CQ     17u
#define PLL_CDIV   18u

#define PLL_CTRL_RESET 0x00010007u
#define PLL_DIV_RESET  0x00000E23u
#define PLL_ANA_RESET  0x00100001u

#define PLL_PD       (1u << 0)
#define PLL_PD_VDD   (1u << 1)
#define PLL_RESET    (1u << 2)
#define PLL_CLKOUT   (1u << 8)
#define PLL_MON_EN   (1u << 9)
#define PLL_READY_PIN (1u << 16)
#define PLL_READY_FRQ (1u << 17)

#define PLL_STAT_LOCK   (1u << 0)
#define PLL_STAT_LOCKQ  (1u << 1)
#define PLL_STAT_READY  (1u << 2)
#define PLL_STAT_SETB   (1u << 3)
#define PLL_STAT_HELD   (1u << 4)
#define PLL_STAT_PEND   (1u << 5)
#define PLL_STAT_BUSY   (1u << 6)
#define PLL_STAT_FOK    (1u << 7)
#define PLL_STAT_LOST   (1u << 16)
#define PLL_STAT_TMO    (1u << 17)
#define PLL_STAT_FDONE  (1u << 18)
#define PLL_STAT_FERR   (1u << 19)
#define PLL_STAT_ACQ    (1u << 20)
#define PLL_STAT_STICKY (PLL_STAT_LOST | PLL_STAT_TMO | PLL_STAT_FDONE | PLL_STAT_FERR | PLL_STAT_ACQ)

#define PLL_REF_WB   0u
#define PLL_REF_UCLK 1u
#define PLL_REF_GPIO 2u
#define PLL_REF_OFF  3u

static inline uint32_t cf_pll_read(uint32_t index)
{
	return *(volatile uint32_t *)(PLL_BASE + (index << 2));
}

static inline void cf_pll_write(uint32_t index, uint32_t value)
{
	*(volatile uint32_t *)(PLL_BASE + (index << 2)) = value;
}

static inline uint32_t cf_pll_q_code(uint32_t qdiv)
{
	if (CF_PLL_Q_MINUS_ONE)
		return qdiv - 1u;
	return qdiv;
}

static inline void cf_pll_print_hex32(uint32_t value)
{
	static const char hex[] = "0123456789ABCDEF";
	char buf[9];
	int i;

	for (i = 0; i < 8; i++)
		buf[i] = hex[(value >> (28 - 4 * i)) & 0xF];
	buf[8] = 0;
	print(buf);
}

static inline void cf_pll_configure_pins(void)
{
	int pin;

	GPIOs_configure(6, GPIO_MODE_MGMT_STD_OUTPUT);
	for (pin = 8; pin <= 30; pin++)
		GPIOs_configure(pin, GPIO_MODE_USER_STD_INPUT_NOPULL);
	GPIOs_configure(31, GPIO_MODE_USER_STD_OUTPUT);
	GPIOs_configure(32, GPIO_MODE_USER_STD_OUTPUT);
	GPIOs_configure(33, GPIO_MODE_USER_STD_ANALOG);
	GPIOs_configure(34, GPIO_MODE_USER_STD_ANALOG);
	GPIOs_configure(35, GPIO_MODE_USER_STD_ANALOG);
	GPIOs_configure(36, GPIO_MODE_USER_STD_INPUT_NOPULL);
	GPIOs_configure(37, GPIO_MODE_USER_STD_OUTPUT);
	GPIOs_loadConfigs();
}

static inline void cf_pll_boot(void)
{
	ManagmentGpio_write(0);
	ManagmentGpio_outputEnable();
	enableHkSpi(0);
	cf_pll_configure_pins();
	UART_enableTX(1);
	User_enableIF();
}

static inline void cf_pll_hold(void)
{
	cf_pll_write(PLL_CTRL, cf_pll_read(PLL_CTRL) | PLL_PD | PLL_PD_VDD | PLL_RESET);
}

/* ref is PLL_REF_*. qdiv is the divider (1..15), before the encoding switch. */
static inline void cf_pll_config(uint32_t ref, uint32_t p, uint32_t qdiv, uint32_t ana)
{
	uint32_t ctrl;
	uint32_t qcode;

	cf_pll_hold();
	qcode = cf_pll_q_code(qdiv) & 0xFu;
	ctrl = cf_pll_read(PLL_CTRL);
	ctrl &= ~(3u << 4);
	ctrl |= (ref & 3u) << 4;
	ctrl |= PLL_PD | PLL_PD_VDD | PLL_RESET;
	cf_pll_write(PLL_CTRL, ctrl);
	cf_pll_write(PLL_DIV, ((qcode & 0xFu) << 8) | (p & 0xFFu));
	cf_pll_write(PLL_ANA, ana);
	cf_pll_write(PLL_STATUS, PLL_STAT_STICKY);
}

/* Release pd, then reset, and wait until READY or the spin count runs out. */
static inline int cf_pll_start(uint32_t spins)
{
	uint32_t ctrl;

	ctrl = cf_pll_read(PLL_CTRL);
	cf_pll_write(PLL_CTRL, (ctrl | PLL_RESET) & ~(PLL_PD | PLL_PD_VDD));
	ctrl = cf_pll_read(PLL_CTRL);
	cf_pll_write(PLL_CTRL, ctrl & ~(PLL_PD | PLL_PD_VDD | PLL_RESET));
	while (spins--) {
		if (cf_pll_read(PLL_STATUS) & PLL_STAT_READY)
			return 1;
	}
	return 0;
}

static inline int cf_pll_measure(uint32_t win, uint32_t *counts)
{
	uint32_t guard;

	cf_pll_write(PLL_WIN, win);
	cf_pll_write(PLL_STATUS, PLL_STAT_FDONE | PLL_STAT_FERR);
	cf_pll_write(PLL_FM, 1u);
	guard = win + 8000u;
	while (guard--) {
		if (cf_pll_read(PLL_STATUS) & PLL_STAT_FDONE) {
			counts[0] = cf_pll_read(PLL_CPLL);
			counts[1] = cf_pll_read(PLL_CREF);
			counts[2] = cf_pll_read(PLL_CP);
			counts[3] = cf_pll_read(PLL_CQ);
			return 1;
		}
	}
	return 0;
}

static inline uint32_t cf_pll_hz(uint32_t count, uint32_t win)
{
	if (win == 0u)
		return 0u;
	return (uint32_t)(((uint64_t)count * PLL_WB_HZ) / win);
}

/* 1 when pll/ref is within about 5 percent of p/q, and the two monitors agree. */
static inline int cf_pll_check_ratio(const uint32_t *counts, uint32_t p, uint32_t qdiv)
{
	uint32_t pll_term;
	uint32_t ref_term;
	uint32_t slack;
	uint32_t diff;

	if (qdiv == 0u || counts[1] == 0u)
		return 0;
	pll_term = counts[0] * qdiv;
	ref_term = counts[1] * p;
	slack = ref_term / 20u + 50u;
	diff = (pll_term > ref_term) ? (pll_term - ref_term) : (ref_term - pll_term);
	if (diff > slack)
		return 0;
	diff = (counts[2] > counts[3]) ? (counts[2] - counts[3]) : (counts[3] - counts[2]);
	return diff <= 8u;
}

/* Program the divider while the output is off, then enable it. */
static inline void cf_pll_clkout(uint32_t div)
{
	uint32_t ctrl;

	ctrl = cf_pll_read(PLL_CTRL) & ~PLL_CLKOUT;
	cf_pll_write(PLL_CTRL, ctrl);
	cf_pll_write(PLL_CDIV, div & 0xFFu);
	cf_pll_write(PLL_CTRL, ctrl | PLL_CLKOUT);
}

#endif
