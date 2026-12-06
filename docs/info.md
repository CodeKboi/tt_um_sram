<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

A first-in, first-out queue of 16-bit words. The words are stored in IHP's on-chip SRAM macro (`RM_IHPSG13_1P_512x16_c2_bm_bist`, 512 words of 16 bits), and a 4-word buffer in flip-flops holds the next words to come out. In total the FIFO holds 516 words.

The SRAM has a single port, so each clock does either one write or one read that refills the output buffer. When both are needed they take turns.

The host talks to the FIFO one byte at a time:

| Pin | Use |
| --- | --- |
| `ui[7:0]` | data byte |
| `uio[0]` | STB: a rising edge runs the command on CMD |
| `uio[2:1]` | CMD: 0 = LO (latch low byte), 1 = PUSH ({data, low byte}), 2 = POP (remove head word), 3 = CLR (clear ERR) |
| `uio[4:3]` | SEL: what `uo` shows. 0 = head word low byte, 1 = head word high byte, 2 = SRAM level [7:0], 3 = SRAM level [9:8] |
| `uo[7:0]` | the byte selected by SEL (head word reads as 0 when the FIFO is empty) |
| `uio[5]` | FULL: the SRAM holds 512 words, and a PUSH would be dropped |
| `uio[6]` | EMPTY: the FIFO holds no words |
| `uio[7]` | ERR: a PUSH was dropped or a POP found the FIFO empty (stays set until CLR or reset) |

STB passes through a two-flop synchroniser, so a command takes effect about three clocks after STB rises. Keep data and CMD steady from before STB rises until after it falls.

## How to test

1. Reset the design. EMPTY should be 1, FULL and ERR 0.
2. To push a word: put its low byte on `ui`, set CMD = 0 and pulse STB. Then put its high byte on `ui`, set CMD = 1 and pulse STB.
3. To read the head word: set SEL = 0 and read `uo` (low byte), then SEL = 1 (high byte).
4. To remove it: set CMD = 2 and pulse STB. The next word appears at the head about 4 clocks later.
5. Words come out in the order they went in. After 516 pushes FULL goes high, and a further PUSH sets ERR.

The cocotb test in `test/test.py` does all of this, including filling and draining the whole FIFO.

## External hardware

None. Any microcontroller with 13 GPIOs (or the Tiny Tapeout demo board's RP2040) can drive it.
