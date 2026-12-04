#include <firmware_apis.h>
#include "../../../../fw/cf_pll_demo.h"

void main(void)
{
	uint32_t counts[4];

	cf_pll_boot();
	/* user_clock2 defaults to the same external clock as wb_clk_i. */
	cf_pll_config(PLL_REF_UCLK, 35, 14, PLL_ANA_RESET);
	if (!cf_pll_start(200000) || !cf_pll_measure(2000, counts)) {
		print("FAIL\n");
		return;
	}
	ManagmentGpio_write(1);
	print("PLL ");
	cf_pll_print_hex32(counts[0]);
	print("\n");
}
