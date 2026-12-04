#include <firmware_apis.h>
#include "../../../../fw/cf_pll_demo.h"

void main(void)
{
	cf_pll_boot();
	ManagmentGpio_write(1);
	print("ID ");
	cf_pll_print_hex32(cf_pll_read(PLL_ID));
	print("\nCTRL ");
	cf_pll_print_hex32(cf_pll_read(PLL_CTRL));
	print("\nDIV ");
	cf_pll_print_hex32(cf_pll_read(PLL_DIV));
	print("\n");
}
