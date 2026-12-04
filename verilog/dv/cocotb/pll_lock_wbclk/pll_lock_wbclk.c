#include <firmware_apis.h>
#include "../../../../fw/cf_pll_demo.h"

void main(void)
{
	cf_pll_boot();
	cf_pll_config(PLL_REF_WB, 35, 14, PLL_ANA_RESET);
	if (!cf_pll_start(200000)) {
		print("FAIL\n");
		return;
	}
	ManagmentGpio_write(1);
	print("TIME ");
	cf_pll_print_hex32(cf_pll_read(PLL_TIME));
	print("\nSTAT ");
	cf_pll_print_hex32(cf_pll_read(PLL_STATUS));
	print("\n");
	cf_pll_clkout(4);
	print("CLK\n");
}
