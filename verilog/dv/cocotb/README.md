# Chip tests

`cf verify --all` runs every test in `all_tests.yaml`.

Firmware links `fw/cf_pll_demo.h` and talks on the management UART. GPIO 36 is the reference input. GPIO 31, 32, and 37 are the monitor, the ready flag, and the divided PLL clock. Python drives GPIO 36 through `caravelEnv.drive_gpio_in` and reads the outputs with `monitor_gpio`.

Gate-level is `cf verify --all --sim gl`. Harden `pll_ctrl` first. The PLL simulator is still `ip/CF_PLL_100M/verify/beh_model/CF_PLL_100M_core.v`.
