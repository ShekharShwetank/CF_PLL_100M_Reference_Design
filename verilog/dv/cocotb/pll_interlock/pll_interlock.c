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
	cf_pll_write(PLL_DIV, (4u << 8) | 40u);
	ManagmentGpio_write(1);
	print("RUN ");
	cf_pll_print_hex32(cf_pll_read(PLL_ACTIVE));
	print(" ");
	cf_pll_print_hex32(cf_pll_read(PLL_STATUS));
	print("\n");
	cf_pll_hold();
	print("HOLD ");
	cf_pll_print_hex32(cf_pll_read(PLL_ACTIVE));
	print("\n");
}
