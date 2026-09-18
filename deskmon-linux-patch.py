#!/usr/bin/env python3
"""
Deskmon Linux patch.

Deskmon's WindowManager does Windows-only things that break under Proton:
  - SetWindowPos(hWnd, TOPMOST, 0, 0, 0, 0, flags=0)  -> window gets resized to 0x0 ("disappears")
  - SetWindowLong(EXSTYLE, LAYERED|TRANSPARENT)        -> window becomes click-through
  - repeats that every frame in SetClickthrough()

Modes:
  solid     (default) normal window with black background, fully clickable
  colorkey  EXPERIMENTAL: asks Wine to make pure-black pixels see-through
            (SetLayeredWindowAttributes with LWA_COLORKEY). Whether Wine applies
            that to Vulkan-rendered windows depends on the Proton version.

Always patches from the untouched backup (Assembly-CSharp.dll.orig), so you can
switch modes freely. If the code doesn't look as expected (e.g. the dev changed
it in a future build), nothing is changed.

Usage: deskmon-linux-patch.py <Assembly-CSharp.dll> [solid|colorkey]
"""
import re
import shutil
import sys
from pathlib import Path

NOP, POP = 0x00, 0x26
LDC_0, LDC_1, LDC_3, CALL = 0x16, 0x17, 0x19, 0x28

# ldc.i4.s -20 ; ldc.i4 <exstyle> ; call <MethodDef> ; pop            (13 bytes)
SWL_BOTH = rb"\x1F\xEC\x20\x20\x00\x08\x00\x28...\x06\x26"    # LAYERED|TRANSPARENT
SWL_LAYERED = rb"\x1F\xEC\x20\x00\x00\x08\x00\x28...\x06\x26"   # LAYERED
# ldarg.0 ; ldfld hWnd ; ldsfld HWND_TOPMOST ; ldc.i4.0 x5 ; call SetWindowPos ; pop   (22 bytes)
SWP_BLOCK = rb"\x02\x7B...\x04\x7E...\x04\x16\x16\x16\x16\x16\x28(...\x06)\x26"


def find(pat, data):
    return list(re.finditer(pat, data, re.S))


def main() -> int:
    if len(sys.argv) not in (2, 3):
        print(__doc__)
        return 2
    dll = Path(sys.argv[1])
    mode = sys.argv[2] if len(sys.argv) == 3 else "solid"
    if mode not in ("solid", "colorkey"):
        print(f"unknown mode {mode!r}", file=sys.stderr)
        return 2

    backup = dll.with_name(dll.name + ".orig")
    if not backup.exists():
        shutil.copy2(dll, backup)
    data = bytearray(backup.read_bytes())

    both, layered, swp = find(SWL_BOTH, data), find(SWL_LAYERED, data), find(SWP_BLOCK, data)
    if len(both) != 2 or len(layered) != 1 or len(swp) != 1:
        print("deskmon patch: code doesn't look as expected, NOT patching.", file=sys.stderr)
        return 1

    swp_start = swp[0].start()
    start_swl = [m for m in both if m.start() == swp_start - 13]
    if len(start_swl) != 1:
        print("deskmon patch: unexpected layout in WindowManager.Start, NOT patching.", file=sys.stderr)
        return 1
    start_swl = start_swl[0]
    frame_swl = [m for m in both if m is not start_swl] + layered

    def kill_call(off):  # hWnd already on stack: pop it, NOP the rest
        data[off] = POP
        for i in range(off + 1, off + 13):
            data[i] = NOP

    for m in frame_swl:  # SetClickthrough(): never touch the window style per frame
        kill_call(m.start())

    if mode == "solid":
        kill_call(start_swl.start())
        data[swp_start + 15] = LDC_3  # SetWindowPos flags 0 -> SWP_NOMOVE|SWP_NOSIZE
    else:
        # Start(): LAYERED only (not click-through)
        data[start_swl.start() + 3] = 0x00  # 0x00080020 -> 0x00080000
        # Replace SetWindowPos with SetLayeredWindowAttributes(hWnd, 0x000000, 0, LWA_COLORKEY).
        # The game declares SetLayeredWindowAttributes right after SetWindowPos -> token + 1.
        swp_tok = int.from_bytes(swp[0].group(1), "little")
        swl_tok = int.from_bytes(data[start_swl.start() + 8:start_swl.start() + 12], "little")
        if swl_tok != swp_tok - 1:
            print("deskmon patch: method order changed, colorkey mode unavailable.", file=sys.stderr)
            return 1
        slwa_tok = (swp_tok + 1).to_bytes(4, "little")
        o = swp_start + 6  # keep "ldarg.0 ; ldfld hWnd"
        new = bytes([LDC_0, LDC_0, LDC_1, CALL]) + slwa_tok + bytes([POP])
        data[o:o + len(new)] = new
        for i in range(o + len(new), swp_start + 22):
            data[i] = NOP

    dll.write_bytes(data)
    print(f"deskmon patch: applied ({mode} mode).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
