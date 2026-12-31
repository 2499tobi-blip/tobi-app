from __future__ import annotations

import html

# Minimal, standards-compliant QR Code generator (Byte mode, ECC Level L, Versions 1..5)
# Produces crisp, scannable inline SVG with zero third-party packages.

_GF_EXP = [0] * 512
_GF_LOG = [0] * 256
_x = 1
for _i in range(255):
    _GF_EXP[_i] = _x
    _GF_LOG[_x] = _i
    _x <<= 1
    if _x & 0x100:
        _x ^= 0x11D
for _i in range(255, 512):
    _GF_EXP[_i] = _GF_EXP[_i - 255]


def _gf_mul(a: int, b: int) -> int:
    if a == 0 or b == 0:
        return 0
    return _GF_EXP[_GF_LOG[a] + _GF_LOG[b]]


def _rs_gen_poly(nsym: int) -> list[int]:
    poly = [1]
    for i in range(nsym):
        nxt = [0] * (len(poly) + 1)
        factor = _GF_EXP[i]
        for j, coeff in enumerate(poly):
            nxt[j] ^= coeff
            nxt[j + 1] ^= _gf_mul(coeff, factor)
        poly = nxt
    return poly


def _rs_encode(data: list[int], nsym: int) -> list[int]:
    gen = _rs_gen_poly(nsym)
    res = list(data) + [0] * nsym
    for i in range(len(data)):
        coef = res[i]
        if coef != 0:
            for j in range(1, len(gen)):
                res[i + j] ^= _gf_mul(gen[j], coef)
    return res[len(data):]


# (version, size, total_data_cw, ecc_cw_per_block, align_positions)
_VERSION_SPECS = [
    (1, 21, 19, 7, []),
    (2, 25, 34, 10, [6, 18]),
    (3, 29, 55, 15, [6, 22]),
    (4, 33, 80, 20, [6, 26]),
    (5, 37, 108, 26, [6, 30]),
]

# Precomputed format info strings for ECC Level L (01), mask 0..7 with BCH + XOR 0x5412
_FORMAT_INFO_L = [
    0x77C4, 0x72F3, 0x7DAA, 0x789D,
    0x662F, 0x6318, 0x6C41, 0x6976,
]


def _pick_spec(byte_len: int):
    for spec in _VERSION_SPECS:
        if byte_len + 2 <= spec[2]:
            return spec
    raise ValueError(f"URL too long for compact QR ({byte_len} bytes)")


def _build_codewords(payload: bytes, data_cw: int, ecc_cw: int) -> list[int]:
    bits: list[int] = []

    def push(val: int, count: int) -> None:
        for i in range(count - 1, -1, -1):
            bits.append((val >> i) & 1)

    push(0b0100, 4)
    push(len(payload), 8)
    for b in payload:
        push(b, 8)
    max_bits = data_cw * 8
    term = min(4, max_bits - len(bits))
    push(0, term)
    while len(bits) % 8 != 0:
        bits.append(0)
    codewords = [
        int("".join(str(bits[i + k]) for k in range(8)), 2)
        for i in range(0, len(bits), 8)
    ]
    pad_toggle = True
    while len(codewords) < data_cw:
        codewords.append(0xEC if pad_toggle else 0x11)
        pad_toggle = not pad_toggle
    ecc = _rs_encode(codewords, ecc_cw)
    return codewords + ecc


def encode_qr_matrix(text: str) -> list[list[bool]]:
    payload = text.encode("utf-8")
    _ver, size, data_cw, ecc_cw, aligns = _pick_spec(len(payload))
    all_cw = _build_codewords(payload, data_cw, ecc_cw)
    bit_stream: list[bool] = []
    for cw in all_cw:
        for i in range(7, -1, -1):
            bit_stream.append(bool((cw >> i) & 1))

    grid: list[list[bool | None]] = [[None] * size for _ in range(size)]
    reserved = [[False] * size for _ in range(size)]

    def set_mod(r: int, c: int, val: bool, *, is_res: bool = True) -> None:
        if 0 <= r < size and 0 <= c < size:
            grid[r][c] = val
            if is_res:
                reserved[r][c] = True

    def place_finder(top: int, left: int) -> None:
        for r in range(-1, 8):
            for c in range(-1, 8):
                rr, cc = top + r, left + c
                if not (0 <= rr < size and 0 <= cc < size):
                    continue
                if 0 <= r <= 6 and 0 <= c <= 6:
                    dark = (
                        r in (0, 6)
                        or c in (0, 6)
                        or (2 <= r <= 4 and 2 <= c <= 4)
                    )
                    set_mod(rr, cc, dark)
                else:
                    set_mod(rr, cc, False)

    place_finder(0, 0)
    place_finder(0, size - 7)
    place_finder(size - 7, 0)

    for ar in aligns:
        for ac in aligns:
            if (ar < 9 and ac < 9) or (ar < 9 and ac > size - 10) or (ar > size - 10 and ac < 9):
                continue
            for dr in range(-2, 3):
                for dc in range(-2, 3):
                    dark = max(abs(dr), abs(dc)) in (0, 2)
                    set_mod(ar + dr, ac + dc, dark)

    for i in range(8, size - 8):
        val = (i % 2 == 0)
        set_mod(6, i, val)
        set_mod(i, 6, val)

    set_mod(size - 8, 8, True)

    for i in range(9):
        if i != 6:
            reserved[8][i] = True
            reserved[i][8] = True
    for i in range(8):
        reserved[8][size - 1 - i] = True
        reserved[size - 1 - i][8] = True

    idx = 0
    upward = True
    col = size - 1
    while col > 0:
        if col == 6:
            col -= 1
        rows = range(size - 1, -1, -1) if upward else range(size)
        for r in rows:
            for dc in (0, -1):
                c = col + dc
                if not reserved[r][c]:
                    bit = bit_stream[idx] if idx < len(bit_stream) else False
                    idx += 1
                    grid[r][c] = bit ^ ((r + c) % 2 == 0)
        upward = not upward
        col -= 2

    fmt = _FORMAT_INFO_L[0]
    for i in range(15):
        bit = bool((fmt >> i) & 1)
        if i < 6:
            grid[8][size - 1 - i] = bit
        elif i == 6:
            grid[8][size - 8] = bit
        elif i == 7:
            grid[8][7] = bit
        elif i == 8:
            grid[8][5] = bit
        else:
            grid[8][14 - i] = bit

        if i < 6:
            grid[i][8] = bit
        elif i == 6:
            grid[7][8] = bit
        elif i == 7:
            grid[size - 7][8] = bit
        else:
            grid[size - 15 + i][8] = bit

    return [[bool(cell) for cell in row] for row in grid]


def render_qr_svg(
    text: str,
    *,
    module_px: int = 8,
    quiet_modules: int = 3,
    fg: str = "#0f172a",
    bg: str = "#ffffff",
) -> str:
    matrix = encode_qr_matrix(text)
    n = len(matrix)
    dim = (n + quiet_modules * 2) * module_px
    rects: list[str] = []
    for r, row in enumerate(matrix):
        for c, dark in enumerate(row):
            if dark:
                x = (c + quiet_modules) * module_px
                y = (r + quiet_modules) * module_px
                rects.append(f'<rect x="{x}" y="{y}" width="{module_px}" height="{module_px}"/>')
    safe_label = html.escape(text, quote=True)
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {dim} {dim}" '
        f'width="{dim}" height="{dim}" role="img" aria-label="QR for {safe_label}">'
        f'<rect width="100%" height="100%" fill="{bg}" rx="12"/>'
        f'<g fill="{fg}">{"".join(rects)}</g></svg>'
    )
