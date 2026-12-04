#include <firmware_apis.h>
#include "../../../../fw/cf_pll_demo.h"

void main(void)
{
	uint32_t counts[4];
	uint32_t ctrl;

	cf_pll_boot();
	cf_pll_config(PLL_REF_WB, 35, 14, PLL_ANA_RESET);
	if (!cf_pll_start(200000) || !cf_pll_measure(4000, counts)) {
		print("FAIL\n");
		return;
	}
	ctrl = cf_pll_read(PLL_CTRL);
	ctrl &= ~(7u << 12);
	ctrl |= PLL_MON_EN | (2u << 12);
	cf_pll_write(PLL_CTRL, ctrl);
	ManagmentGpio_write(1);
	print("PCTR ");
	cf_pll_print_hex32(counts[2]);
	print("\nQCTR ");
	cf_pll_print_hex32(counts[3]);
	print("\n");
}
