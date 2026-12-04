#include <firmware_apis.h>
#include "../../../../fw/cf_pll_demo.h"

void main(void)
{
	uint32_t ctrl;

	cf_pll_boot();
	cf_pll_config(PLL_REF_WB, 35, 14, PLL_ANA_RESET);
	if (!cf_pll_start(200000)) {
		print("FAIL\n");
		return;
	}
	/* Leave IRQ_EN clear. Raising user_irq[0] with no management handler
	 * sends the CPU into the default interrupt path and the UART framing breaks. */
	cf_pll_write(PLL_MIN, 0);
	cf_pll_write(PLL_MAX, 10);
	cf_pll_write(PLL_WIN, 400);
	cf_pll_write(PLL_STATUS, PLL_STAT_FDONE | PLL_STAT_FERR);
	cf_pll_write(PLL_FM, 1u | 4u);
	while ((cf_pll_read(PLL_STATUS) & PLL_STAT_FDONE) == 0)
		;
	ManagmentGpio_write(1);
	print("FERR ");
	cf_pll_print_hex32(cf_pll_read(PLL_STATUS));
	print("\n");
	/* An intentional reset is a lock loss. The model keeps lock_out high
	 * if the reference merely stops, so the reset pin is the demonstration. */
	ctrl = cf_pll_read(PLL_CTRL) | PLL_RESET;
	cf_pll_write(PLL_CTRL, ctrl);
	print("LOST ");
	cf_pll_print_hex32(cf_pll_read(PLL_STATUS));
	print("\n");
}
