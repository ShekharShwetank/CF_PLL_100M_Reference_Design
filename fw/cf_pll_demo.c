/* Host-side companion. The Caravel tests include cf_pll_demo.h directly.
 * This file is the same ratio check, for a build that is not the management
 * firmware.
 */
#include <stdint.h>

int cf_pll_check_ratio_host(uint32_t pll_count, uint32_t ref_count,
			    uint32_t p_count, uint32_t q_count,
			    uint32_t p, uint32_t qdiv)
{
	uint32_t pll_term;
	uint32_t ref_term;
	uint32_t slack;
	uint32_t diff;

	if (qdiv == 0u || ref_count == 0u)
		return 0;
	pll_term = pll_count * qdiv;
	ref_term = ref_count * p;
	slack = ref_term / 20u + 50u;
	diff = (pll_term > ref_term) ? (pll_term - ref_term) : (ref_term - pll_term);
	if (diff > slack)
		return 0;
	diff = (p_count > q_count) ? (p_count - q_count) : (q_count - p_count);
	return diff <= 8u;
}
