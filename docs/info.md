<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

This project is a hardware implementation of the **SIMON-32/64** lightweight block cipher
(32-bit block, 64-bit key, 32 rounds), designed by the NSA and published in 2013.

The core performs one Feistel round per clock cycle. The cipher state is two 16-bit words,
`L` and `R`, and the key is four 16-bit words, `k0..k3`. In each round:

- `L_new = R ^ f(L) ^ k0`, where `f(x) = ((x <<< 1) & (x <<< 8)) ^ (x <<< 2)`
- `R_new = L`
- the key schedule shifts `k1->k0, k2->k1, k3->k2` and computes a new `k3` from the
  round constant `0xFFFC`, the `z0` sequence bit for that round, and a rotate/XOR mix of
  the key words.

After 32 rounds (about 32 clock cycles) the ciphertext is held in `{L, R}`.

To fit in a single tile there is no separate holding register for the input data. Bytes
written through the register interface go **directly into the cipher state and key
registers**. As a result:

- the **key is consumed during encryption**, so all 12 bytes (plaintext and key) must be
  written again before every encryption,
- the plaintext and ciphertext share the same registers, so read the ciphertext before
  writing the next plaintext,
- writes are ignored while the core is busy.

### Register map

| Address | Write                                  | Read                                   |
|---------|----------------------------------------|----------------------------------------|
| 0 - 3   | plaintext bytes `[7:0]` to `[31:24]`   | ciphertext bytes `[7:0]` to `[31:24]`  |
| 4 - 11  | key bytes `[7:0]` to `[63:56]`         | `0x00` (key is write-only)             |
| 12      | -                                      | status = `{6'b0, done, busy}`          |

### Pins

| Pin          | Function                                                                 |
|--------------|--------------------------------------------------------------------------|
| `ui_in[7:0]` | Write data byte                                                          |
| `uio[3:0]`   | Register address                                                         |
| `uio[4]`     | WE: while high, `ui_in` is written to the addressed register every clock |
| `uio[5]`     | START: a rising edge starts encryption                                   |
| `uio[7]`     | DONE (output): stays high until the next START                           |
| `uo_out[7:0]`| Read data byte at the selected address                                   |

## How to test

Apply a clock and pulse `rst_n` low, then:

1. Write the 4 plaintext bytes: set `uio[3:0]` to the address (0 to 3), put the byte on
   `ui_in`, and hold `uio[4]` (WE) high for one clock. Repeat for each byte,
   least-significant byte first.
2. Write the 8 key bytes the same way at addresses 4 to 11, least-significant byte first.
3. Raise `uio[5]` (START) for at least one clock, then lower it.
4. Wait until `uio[7]` (DONE) goes high. This takes about 32 clocks.
5. Set the address to 0, 1, 2, 3 in turn and read `uo_out` to get the ciphertext bytes,
   least-significant byte first.

**Test vector** (from the SIMON paper):

| Item       | Value                |
|------------|----------------------|
| Key        | `0x1918111009080100` |
| Plaintext  | `0x65656877`         |
| Ciphertext | `0xC69BE9BB`         |

Written byte by byte, that is plaintext bytes `77 68 65 65` at addresses 0 to 3 and key
bytes `00 01 08 09 10 11 18 19` at addresses 4 to 11. The ciphertext reads back as
`BB E9 9B C6` at addresses 0 to 3.

A cocotb test (`test/test.py`) automates this sequence.

## External hardware

None. Any microcontroller (for example the RP2040 on the Tiny Tapeout demo board) can
drive the pins and read the result.
