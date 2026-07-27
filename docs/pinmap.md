# Tang Nano 9K pin map — tang_fm_transmitter

Audited against the Sipeed schematic `Tang_Nano_9K_3672` rev 6201 (2022-06-11).
Net names below are quoted from the schematic. `constraints/tang_nano9k.cst`
cites this file.

## Onboard peripherals used

| Signal (cst)   | FPGA pin | Schematic net                  | Notes |
|----------------|----------|--------------------------------|-------|
| `clk`          | 52       | `PIN52_XTAL_IN`                | 27 MHz oscillator U16 |
| `uart_txd`     | 17       | `PIN17_IOB2A_FPGA_TX`          | to BL702 USB-C bridge, 115200 8N1 |
| `uart_rxd`     | 18       | `PIN18_IOB2B_FPGA_RX`          | from BL702 |
| `led[0]`..`led[5]` | 10,11,13,14,15,16 | `PIN10_IOL15A_LED1` .. `PIN16_IOL26B_LED6` | active **low**, 1.8 V bank |
| `btn_s1`       | 3        | `PIN3_IOT2A_BUTTON_S1_1V8`     | active low, 10K pull-up to 1.8 V |
| `btn_s2`       | 4        | `PIN4_IOL5A_JTAG_SEL_S2_1V8`   | active low, 10K pull-up to 1.8 V |
| `lcd_clk`      | 76       | `PIN76_IOT37B_SPILCD_MCLK`     | ST7789 1.14" SPI LCD |
| `lcd_data`     | 77       | `PIN77_IOT37A_SPILCD_MO`       | |
| `lcd_rs`       | 49       | `PIN49_IOR24A_SPILCD_RS`       | |
| `lcd_cs`       | 48       | `PIN48_IOR24B_SPILCD_CS`       | |
| `lcd_resetn`   | 47       | `PIN47_IOB43B_SPILCD_EN`       | |
| `sd_sclk`      | 36       | `PIN36_IOB29B_TF_SCLK`         | TF slot J3, CLK |
| `sd_mosi`      | 37       | `PIN37_IOB31A_TF_MOSI`         | TF slot J3, CMD/MOSI (10K pull-up on board) |
| `sd_cs_n`      | 38       | `PIN38_IOB31B_TF_CS`           | TF slot J3, DAT3/CS (10K pull-up on board) |
| `sd_miso`      | 39       | `PIN39_IOB33A_TF_MISO`         | TF slot J3, DAT0/MISO |

## FM antenna output

| Signal (cst) | FPGA pin | Header position | Notes |
|--------------|----------|-----------------|-------|
| `fm_out`     | 29       | J5 position 9   | `PIN29_IOB13A`, free GPIO, Bank 2 (3.3 V) |

Chosen over pins 25/26 because header J5 positions 1–4 carry the TF-card
nets (`TF_CS`, `TF_MOSI`, `TF_SCLK`, `TF_MISO`); pin 29 sits four positions
away, which limits RF coupling from the antenna into the SD bus.

**Wiring:** solder/plug a ~75 cm wire (≈ λ/4 at 100 MHz) to J5 position 9
through a ~100 Ω series resistor. The series resistor limits drive current
and dampens harmonics a little. Keep the wire vertical for best results.

## Header J5 (right, 2.54 mm) — for reference

| Pos | Net | Pos | Net |
|-----|-----|-----|-----|
| 1 | 38 `TF_CS` | 13 | 40 `RGB_HS` |
| 2 | 37 `TF_MOSI` | 14 | 35 `RGB_CK` |
| 3 | 36 `TF_SCLK` | 15 | 41 `RGB_B7` |
| 4 | 39 `TF_MISO` | 16 | 42 `RGB_B6` |
| 5 | 25 `IOB8A` | 17 | 51 `RGB_B5` |
| 6 | 26 `IOB8B` | 18 | 53 `RGB_B4` |
| 7 | 27 `IOB11A` | 19 | 54 `RGB_B3` |
| 8 | 28 `IOB11B` | 20 | 55 `RGB_G7` |
| 9 | **29 `IOB13A` = fm_out** | 21 | 56 `RGB_G6` |
| 10 | 30 `IOB13B` | 22 | 57 `RGB_G5` |
| 11 | 33 `RGB_DE` | 23 | `HDMI_CK_N` |
| 12 | 34 `RGB_VS` | 24 | `HDMI_CK_P` |
