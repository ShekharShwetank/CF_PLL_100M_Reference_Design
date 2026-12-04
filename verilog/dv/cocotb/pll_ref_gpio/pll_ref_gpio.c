#include <firmware_apis.h>
#include "../../../../fw/cf_pll_demo.h"

static void report(const char *tag, uint32_t p, uint32_t q)
{
	uint32_t counts[4];

	cf_pll_config(PLL_REF_GPIO, p, q, PLL_ANA_RESET);
	if (!cf_pll_start(200000) || !cf_pll_measure(2000, counts)) {
		print("FAIL ");
		print(tag);
		print("\n");
		return;
	}
	print(tag);
	print(" PLL ");
	cf_pll_print_hex32(counts[0]);
	print(" REF ");
	cf_pll_print_hex32(counts[1]);
	print("\n");
}

void main(void)
{
	cf_pll_boot();
	ManagmentGpio_write(1);
	report("R10", 40, 4);
	report("R62", 25, 4);
}
