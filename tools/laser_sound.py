#!/usr/bin/env python3
"""
Laser sound sample for the DAC (#lz), made from the beeper laser of the original 1983 ZX Spectrum game (routine at $67E7 of
the 48K version, see the disassembly):

        LD C, $08
  .loop LD B, C : DJNZ $        ; speaker off for C loops
        LD A, $10 : OUT ($FE), A ; speaker on
        LD B, C : DJNZ $        ; for C loops
        XOR A : OUT ($FE), A     ; speaker off
        INC C : LD A, C : CP $38 : JR NZ, .loop

A square wave whose period grows by 26 T-states per cycle: 48 cycles from about 13 kHz down to 2.4 kHz, about 12 ms. The
script replays the routine T-state by T-state (3.5 MHz, uncontended memory), then box-filters the speaker level into DAC
samples at the zxnDMA rate 875 kHz / prescaler. Speaker off is the DAC rest level $80, on is $80 + volume, so the sample
starts and ends at rest and the shot does not click.

Writes src/lzd_laser_sound_data.asm (do not edit it, run this script). With --wav DIR it also writes WAV files to listen to:
  laser_beeper.wav       the beeper routine itself at 3.5 MHz / 8,
  laser_dac.wav          exactly the bytes the DMA plays,
  laser_dac_burst.wav    ten shots, one every 4th frame (the rhythm of holding fire in the original).

Usage:
  python3 tools/laser_sound.py                       # Writes src/lzd_laser_sound_data.asm.
  python3 tools/laser_sound.py --wav /tmp/laser      # Plus the WAV files.

--slowdown stretches the T-states: the original runs from contended memory on a 48K machine, which makes it somewhat slower
than the uncontended timing (try 1.1 - 1.3 if the sound is too high).
"""

import argparse
import struct
import wave
from pathlib import Path

CPU_HZ = 3_500_000
DMA_BASE_HZ = 875_000
FRAME_T = 69_888                # T-states per 48K frame.
REST = 0x80

OUT_ASM = Path(__file__).resolve().parent.parent / "src" / "lzd_laser_sound_data.asm"


def djnz(b):
    """T-states of DJNZ $ starting with B = b (b > 0): taken 13, last 8."""
    return (b - 1) * 13 + 8


def beeper_events():
    """Returns ([(t, level)], end_t): speaker level changes of the routine, t in T-states from its first instruction."""
    t = 7                       # LD C, $08
    events = [(0, 0)]
    c = 0x08
    while True:
        t += 4 + djnz(c)        # LD B, C : DJNZ
        t += 7 + 11             # LD A, $10 : OUT ($FE), A
        events.append((t, 1))
        t += 4 + djnz(c)        # LD B, C : DJNZ
        t += 4 + 11             # XOR A : OUT ($FE), A
        events.append((t, 0))
        c += 1
        t += 4 + 4 + 7          # INC C : LD A, C : CP $38
        if c == 0x38:
            t += 7              # JR NZ not taken
            break
        t += 12                 # JR NZ taken
    t += 10                     # RET
    return events, t


def render(events, end_t, rate, slowdown):
    """Fraction of time the speaker is on, per sample at #rate."""
    step = CPU_HZ / rate
    end = end_t * slowdown
    count = int(end / step) + 1
    on = [0.0] * count
    edges = [(t * slowdown, lvl) for t, lvl in events] + [(end, 0)]
    for (t0, lvl), (t1, _) in zip(edges, edges[1:]):
        if not lvl:
            continue
        s = int(t0 / step)
        while t0 < t1:
            boundary = (s + 1) * step
            seg_end = min(t1, boundary)
            on[s] += (seg_end - t0) / step
            t0 = seg_end
            s += 1
    return on


def write_wav(path, rate, data):
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(1)
        w.setframerate(int(round(rate)))
        w.writeframes(bytes(data))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--prescaler", type=int, default=16, help="zxnDMA prescaler, rate = 875 kHz / prescaler (default 16)")
    ap.add_argument("--volume", type=int, default=96, help="DAC level of speaker on, above the rest level $80 (default 96)")
    ap.add_argument("--slowdown", type=float, default=1.0, help="T-state stretch for memory contention (default 1.0)")
    ap.add_argument("--wav", type=Path, help="Also write WAV files into this directory")
    ap.add_argument("--out", type=Path, default=OUT_ASM, help="Output asm file")
    args = ap.parse_args()

    assert 1 <= args.prescaler <= 255
    assert 1 <= args.volume <= 127

    events, end_t = beeper_events()
    rate = DMA_BASE_HZ / args.prescaler
    on = render(events, end_t, rate, args.slowdown)
    sample = [REST + round(args.volume * f) for f in on]
    while sample and sample[-1] == REST:
        sample.pop()
    sample.append(REST)         # The DAC keeps the last value: end at rest.

    prescaler_name = "LZ_PRESCALER"
    bytes_name = "LZ_SAMPLE_BYTES"
    lines = [
        "/*",
        "  Copyright (c) 2027 Maciej Miklas",
        "  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.",
        "*/",
        ";----------------------------------------------------------;",
        ";                    Laser Sound Data                      ;",
        ";----------------------------------------------------------;",
        "; Generated by tools/laser_sound.py, do not edit: run the script. Played by #lz, lives in bank 29 (#db2).",
        f"; Beeper laser {end_t} T-states ({end_t * args.slowdown / CPU_HZ * 1000:.1f} ms), {len(sample)} samples at"
        f" {rate:.0f} Hz (prescaler {args.prescaler}), volume {args.volume}, slowdown {args.slowdown}.",
        "",
        "    MODULE lzd",
        "",
        f"{prescaler_name.ljust(24)}= {args.prescaler}",
        f"{bytes_name.ljust(24)}= {len(sample)}",
        "",
        "sample",
    ]
    for i in range(0, len(sample), 16):
        lines.append("    DB " + ", ".join(f"${b:02X}" for b in sample[i:i + 16]))
    lines.append(f"    ASSERT $ - sample == {bytes_name}")
    lines += ["", ";----------------------------------------------------------;",
              ";                       ENDMODULE                          ;",
              ";----------------------------------------------------------;", "", "    ENDMODULE"]
    text = "\n".join(lines) + "\n"
    args.out.write_text(text)
    print(f"{args.out}: {len(sample)} bytes, {rate:.0f} Hz, {end_t * args.slowdown / CPU_HZ * 1000:.1f} ms")

    if args.wav:
        args.wav.mkdir(parents=True, exist_ok=True)
        hi_rate = CPU_HZ / 8
        hi = render(events, end_t, hi_rate, args.slowdown)
        write_wav(args.wav / "laser_beeper.wav", hi_rate, [REST + round(args.volume * f) for f in hi])
        write_wav(args.wav / "laser_dac.wav", rate, sample)
        gap = round(4 * FRAME_T / CPU_HZ * rate)
        burst = []
        for _ in range(10):
            burst += sample + [REST] * (gap - len(sample))
        write_wav(args.wav / "laser_dac_burst.wav", rate, burst)
        print(f"WAV files in {args.wav}")


if __name__ == "__main__":
    main()
