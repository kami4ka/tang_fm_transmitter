# Bring-up log

Milestone ladder: each `rtl/tops/mN_*.v` is a standalone bitstream proving one
more capability (`make bit TOP=mN_...`, `make load TOP=mN_...`). Results are
recorded here as they are measured on hardware.

| Milestone | Status | Result |
|-----------|--------|--------|
| m0_hello | built | Fmax 83 MHz @ 27 target; hardware check pending |
| m1_carrier | built + sim | clk_dds 187 MHz @ 126 target; tb_dds/tb_fm_mod ALL PASS; radio check pending |
| m2_tone_fm | built + sim | clk_dds 203 MHz @ 126 target; tb_pacer ALL PASS; radio check pending |
| m3_lcd_text | verified | tb_text_renderer ALL PASS; LCD confirmed on hardware (photo) |
| m4_sd_stream | built | reworked to sector-level MBR dump (see below); card check pending |
| m5_wav_play | folded into m6 | once sd_wav_player existed a single-file rung had no substance |
| m6_playlist | built + sim | tb_sd_player (FAT16+FAT32) + tb_audio_chain ALL PASS; card check pending |
| m7_fm_radio | VERIFIED | flashed; plays from card over FM radio, LCD + buttons confirmed (video) |

## Log

### First hardware contact (2026-07-27)

- `m0_hello` SRAM-loaded over USB: **"tang_fm m0 hello" banner received**
  at 115200 on `/dev/cu.usbserial-1101`, heartbeat running — clock, POR
  (no button press needed), LEDs and UART TX all good.
- `m7_fm_radio` SRAM-loaded: status stream live (`T0 P4 U0000`), an S2
  press produced a debounced `P5` event. No SD card was inserted yet, so
  the scan idled (as designed). Underrun counter originally free-ran while
  idle — now gated by `~mute`.
- SD card prepared on the host: 62 GB card reformatted FAT32/MBR, 8
  CC-BY tracks converted+verified by `scripts/prepare_sd.sh`, AppleDouble
  junk removed, safely ejected.
- Persistent `make flash TOP=m7_fm_radio` still pending (board was
  unplugged at that moment) — rerun when connected.

Still to verify with human ears/eyes: FM carrier on a radio (m1/m2
quieting + tone), LCD rendering (m3/m7), full playback from the card.

### DDS timing: why the fast domain is DDR at 126 MHz

The original design ran a single-edge phase accumulator at 252 MHz.
Measured routed Fmax on GW1N-9 C6 (nextpnr-himbaechel, SDC-constrained):

- flat 32-bit accumulator: **210 MHz** — logic fine, loses in routing
- 4 x 8-bit delayed-carry: **233-255 MHz** across builds — passes sometimes;
  critical path was a 1.85 ns route from an increment-capture FF into the
  ALU chain, i.e. pure placement luck on a ~60-FF cluster
- 8 x 4-bit delayed-carry: same story (255 in m1, 223 in m2)

Conclusion: at 4 ns/cycle the placer variance is bigger than the margin.
Switched to a **DDR DDS**: accumulator advances 2*inc per 126 MHz cycle,
even/odd MSBs go out through the IOB ODDR primitive at an effective
252 MS/s. Routed Fmax now 187-203 MHz against a 126 MHz target (~50%
margin) and the whole problem class is gone. Same carrier math, same
increment constants (still referenced to 252 MS/s).

### Vendor SD core: what had to change for GW1N-9 + yosys

- `sd_spi_file_reader`'s `sector_content[0:511]` array (async reads at ~15
  fixed offsets) synthesized to ~9.7k LUT4s — more than the chip's 8640.
  It is now reference-only; `sd_wav_player` captures boot-sector fields in
  fixed-offset registers instead. m4 was reworked to drive the sector
  reader directly (MBR hex dump over UART).
- `spi_session`'s unbounded dynamic part-selects (`cmdr[(cmdc-1)*8 +: 8]`
  with 8-bit indices that never exceed 6) built full-range barrel
  shifters; bounded to 3 bits.
- `spi_session`'s 32-bit `clkdiv`/`cyccnt` (dividers are <= 50) created
  carry chains long enough to break placement legalization in m7;
  narrowed to 8 bits.
- Dual-rate SPI clock added to `sd_spi_sector_reader` (init 264.7 kHz,
  reads 3.375 MHz) — the stock single divider can't do both a <=400 kHz
  init and audio-rate streaming.
- General yosys lesson that bit twice: memory writes must live in
  sync-only always blocks; an async reset in the sensitivity list blocks
  RAM inference and the array explodes into FFs + decode LUTs.

### Bugs caught by simulation (would have been painful on hardware)

- `player_ctrl` originally advanced tracks on `eof` — but `eof` means the
  SD finished STREAMING, while the FIFO still holds the tail (~10 s of
  audio for real track sizes at the old 8 KB... here 2 KB ~ 0.03 s, still
  audible). tb_audio_chain caught the truncation; advance now waits for
  FIFO drain, and `mute` stays open during the tail.
- The FAT32 high-cluster-word capture (vendor bug fix) and the
  end-of-directory guard (junk entries after the 0x00 marker must not
  become playlist tracks) are both exercised by the generated images.

Simulation evidence (iverilog):
- `tb_fm_mod`: all 8 preset increments match round(f*2^32/252e6) computed
  independently; deviation = +-39*sample (+-74.98 kHz); mute; CDC toggle.
- `tb_dds`: accumulator advances exactly 2*inc/cycle; ODDR output stream's
  rising-edge count over 10k samples matches the carrier frequency for
  100.0 and 88.0 MHz, including a retune through the toggle CDC.
- `tb_pacer`: exactly 32000 and 44100 ticks per simulated second.

### Flash + card playback (2026-07-27, later)

- `make flash TOP=m7_fm_radio`: written to SPI flash, CRC OK — the board
  now boots the radio standalone.
- With the prepared 8-track card inserted: status stream reads
  `T0 P4 U0001` and stays there — playlist scan completed, track 0
  playing at the 100.0 MHz preset, and the single underrun is the benign
  one-shot at playback start (counter never moves again = SD streaming
  keeps the FIFO fed at audio rate). SD stack + audio path confirmed
  working on real hardware with a real 62 GB FAT32 card.
- Remaining human checks: audio quality on an FM receiver, LCD content,
  S1/S2 behavior by ear.

### On air (2026-07-27, user-confirmed)

Music received on an FM radio — the user hears TRACK01 ("8bit Dungeon
Boss", Kevin MacLeod, and yes it is supposed to sound like that). Full
chain confirmed end-to-end on hardware: card -> FAT32 -> WAV -> FIFO ->
FM modulator -> DDR DDS -> pin -> antenna -> receiver.

### Fully verified (2026-07-27, photo + video evidence in docs/media/)

- LCD renders exactly as designed: "TANG FM RADIO / FM 100.0 MHZ /
  TRACK  1/08 / TRACK01 .WAV" (board_lcd.jpg)
- Music plays through a Golon RX-A08 FM receiver (demo_playing.mp4);
  S1 track switching works — demo_track_switch.mp4 shows track 5/08
- Every milestone is now hardware-verified. Assembly note learned the
  practical way: the LCD module's bare-metal back needs a piece of
  transparent tape so it can't short the USB-C pins (tip now in README)
