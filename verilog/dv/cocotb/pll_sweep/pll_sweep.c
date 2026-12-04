#include <firmware_apis.h>
#include "../../../../fw/cf_pll_demo.h"

void main(void)
{
	uint32_t i;
	uint32_t counts[4];

	cf_pll_boot();
	ManagmentGpio_write(1);
	for (i = 0; i < PLL_POINT_COUNT; i++) {
		if (pll_points[i][0] != PLL_REF_WB) {
			print("SKIP ");
			cf_pll_print_hex32(i);
			print("\n");
			continue;
		}
		cf_pll_config(PLL_REF_WB, pll_points[i][1], pll_points[i][2], PLL_ANA_RESET);
		if (!cf_pll_start(200000) || !cf_pll_measure(4000, counts)) {
			print("FAIL ");
			cf_pll_print_hex32(i);
			print("\n");
			continue;
		}
		print("PT ");
		cf_pll_print_hex32(i);
		print(" ");
		cf_pll_print_hex32(counts[0]);
		print("\n");
	}
}
