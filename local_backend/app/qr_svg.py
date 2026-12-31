from __future__ import annotations

import html
import io

from PIL import Image, ImageDraw

# Standards-compliant ISO/IEC 18004 QR Code generator (Byte mode, ECC Level L, Versions 1..9).
# Supports URLs up to 230 UTF-8 bytes with multi-block Reed-Solomon interleaving,
# BCH format/version encoding, all 8 ISO masks with penalty scoring, and crisp SVG + PNG output.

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
    return res[len(data) :]


# (version, size, data_cw_total, ecc_cw_per_block, num_blocks, align_positions)
# Exact ISO/IEC 18004 Table 9 specs for ECC Level L (Versions 1..9 all have single-count G1 blocks).
_VERSION_SPECS: list[tuple[int, int, int, int, int, list[int]]] = [
    (1, 21, 19, 7, 1, []),
    (2, 25, 34, 10, 1, [6, 18]),
    (3, 29, 55, 15, 1, [6, 22]),
    (4, 33, 80, 20, 1, [6, 26]),
    (5, 37, 108, 26, 1, [6, 30]),
    (6, 41, 136, 18, 2, [6, 34]),
    (7, 45, 156, 20, 2, [6, 22, 38]),
    (8, 49, 194, 24, 2, [6, 24, 42]),
    (9, 53, 232, 30, 2, [6, 26, 46]),
]


def _compute_format_info(mask_id: int, ecc_bits: int = 0b01) -> int:
    data = (ecc_bits << 3) | mask_id
    rem = data << 10
    for shift in range(4, -1, -1):
        if rem & (1 << (shift + 10)):
            rem ^= 0x537 << shift
    return ((data << 10) | rem) ^ 0x5412


def _compute_version_info(version: int) -> int:
    rem = version << 12
    for shift in range(5, -1, -1):
        if rem & (1 << (shift + 12)):
            rem ^= 0x1F25 << shift
    return (version << 12) | rem


def _pick_spec(byte_len: int) -> tuple[int, int, int, int, int, list[int]]:
    for spec in _VERSION_SPECS:
        # Byte mode V1..V9 overhead: 4-bit mode + 8-bit count + >=4-bit terminator -> fits in 2 bytes
        if byte_len + 2 <= spec[2]:
            return spec
    raise ValueError(f"Text too long for QR Versions 1..9 ({byte_len} bytes)")


def _build_interleaved_codewords(
    payload: bytes, data_cw: int, ecc_cw: int, num_blocks: int
) -> list[int]:
    bits: list[int] = []

    def push(val: int, count: int) -> None:
        for i in range(count - 1, -1, -1):
            bits.append((val >> i) & 1)

    push(0b0100, 4)  # Byte mode
    push(len(payload), 8)  # 8-bit char count for V1..V9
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

    block_len = data_cw // num_blocks
    data_blocks = [
        codewords[i * block_len : (i + 1) * block_len] for i in range(num_blocks)
    ]
    ecc_blocks = [_rs_encode(blk, ecc_cw) for blk in data_blocks]

    interleaved: list[int] = []
    for col_idx in range(block_len):
        for blk in data_blocks:
            interleaved.append(blk[col_idx])
    for col_idx in range(ecc_cw):
        for eblk in ecc_blocks:
            interleaved.append(eblk[col_idx])
    return interleaved


def _mask_bit(mask_id: int, r: int, c: int) -> bool:
    if mask_id == 0:
        return (r + c) % 2 == 0
    if mask_id == 1:
        return r % 2 == 0
    if mask_id == 2:
        return c % 3 == 0
    if mask_id == 3:
        return (r + c) % 3 == 0
    if mask_id == 4:
        return ((r // 2) + (c // 3)) % 2 == 0
    if mask_id == 5:
        return ((r * c) % 2 + (r * c) % 3) == 0
    if mask_id == 6:
        return (((r * c) % 2 + (r * c) % 3) % 2) == 0
    return (((r + c) % 2 + (r * c) % 3) % 2) == 0


def _apply_format_and_version(
    grid: list[list[bool]], size: int, version: int, mask_id: int
) -> None:
    fmt = _compute_format_info(mask_id, ecc_bits=0b01)
    # ISO/IEC 18004 format bit i=0..14 (LSB=0 .. MSB=14):
    # Top-left copy: LSB at (0, 8) .. (7, 8) -> (8, 8) -> (8, 7) .. (8, 0) = MSB
    # Split copy: LSB at (8, size-1) .. (8, size-8) & (size-7, 8) .. (size-1, 8) = MSB
    top_left_coords = [
        (0, 8), (1, 8), (2, 8), (3, 8), (4, 8), (5, 8), (7, 8),
        (8, 8),
        (8, 7), (8, 5), (8, 4), (8, 3), (8, 2), (8, 1), (8, 0),
    ]
    split_coords = [
        (8, size - 1), (8, size - 2), (8, size - 3), (8, size - 4),
        (8, size - 5), (8, size - 6), (8, size - 7), (8, size - 8),
        (size - 7, 8), (size - 6, 8), (size - 5, 8), (size - 4, 8),
        (size - 3, 8), (size - 2, 8), (size - 1, 8),
    ]
    for i in range(15):
        bit = bool((fmt >> i) & 1)
        r1, c1 = top_left_coords[i]
        r2, c2 = split_coords[i]
        grid[r1][c1] = bit
        grid[r2][c2] = bit

    if version >= 7:
        vinfo = _compute_version_info(version)
        for k in range(18):
            bit = bool((vinfo >> k) & 1)
            a = k // 3
            b = size - 11 + (k % 3)
            grid[a][b] = bit
            grid[b][a] = bit


def _penalty_score(grid: list[list[bool]]) -> int:
    size = len(grid)
    score = 0

    # Rule 1: 5+ consecutive same-color modules in rows and columns
    for r in range(size):
        row = grid[r]
        run_len = 1
        for c in range(1, size):
            if row[c] == row[c - 1]:
                run_len += 1
            else:
                if run_len >= 5:
                    score += 3 + (run_len - 5)
                run_len = 1
        if run_len >= 5:
            score += 3 + (run_len - 5)

    for c in range(size):
        run_len = 1
        for r in range(1, size):
            if grid[r][c] == grid[r - 1][c]:
                run_len += 1
            else:
                if run_len >= 5:
                    score += 3 + (run_len - 5)
                run_len = 1
        if run_len >= 5:
            score += 3 + (run_len - 5)

    # Rule 2: 2x2 blocks of same color
    for r in range(size - 1):
        row_a = grid[r]
        row_b = grid[r + 1]
        for c in range(size - 1):
            v = row_a[c]
            if v == row_a[c + 1] == row_b[c] == row_b[c + 1]:
                score += 3

    # Rule 3: finder-like 1:1:3:1:1 patterns
    p1 = (True, False, True, True, True, False, True, False, False, False, False)
    p2 = (False, False, False, False, True, False, True, True, True, False, True)
    for r in range(size):
        row = tuple(grid[r])
        for c in range(size - 10):
            seg = row[c : c + 11]
            if seg == p1 or seg == p2:
                score += 40
    for c in range(size):
        col_vals = tuple(grid[r][c] for r in range(size))
        for r in range(size - 10):
            seg = col_vals[r : r + 11]
            if seg == p1 or seg == p2:
                score += 40

    # Rule 4: dark ratio balance around 50%
    dark = sum(1 for row in grid for cell in row if cell)
    percent = (dark * 100) // (size * size)
    prev_mult = abs(percent - (percent % 5) - 50) // 5
    next_mult = abs(percent + (5 - percent % 5) - 50) // 5
    score += min(prev_mult, next_mult) * 10
    return score


def encode_qr_matrix(text: str) -> list[list[bool]]:
    payload = text.encode("utf-8")
    ver, size, data_cw, ecc_cw, num_blocks, aligns = _pick_spec(len(payload))
    all_cw = _build_interleaved_codewords(payload, data_cw, ecc_cw, num_blocks)
    bit_stream: list[bool] = []
    for cw in all_cw:
        for i in range(7, -1, -1):
            bit_stream.append(bool((cw >> i) & 1))

    base: list[list[bool]] = [[False] * size for _ in range(size)]
    reserved: list[list[bool]] = [[False] * size for _ in range(size)]

    def set_mod(r: int, c: int, val: bool) -> None:
        if 0 <= r < size and 0 <= c < size:
            base[r][c] = val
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
            if (
                (ar < 9 and ac < 9)
                or (ar < 9 and ac > size - 10)
                or (ar > size - 10 and ac < 9)
            ):
                continue
            for dr in range(-2, 3):
                for dc in range(-2, 3):
                    dark = max(abs(dr), abs(dc)) in (0, 2)
                    set_mod(ar + dr, ac + dc, dark)

    for i in range(8, size - 8):
        val = i % 2 == 0
        set_mod(6, i, val)
        set_mod(i, 6, val)

    # Dark module always fixed at (4 * ver + 9, 8) == (size - 8, 8)
    set_mod(size - 8, 8, True)

    # Reserve format info strips
    for i in range(9):
        if i != 6:
            reserved[8][i] = True
            reserved[i][8] = True
    for i in range(8):
        reserved[8][size - 1 - i] = True
        reserved[size - 1 - i][8] = True

    # Reserve version info areas for V >= 7
    if ver >= 7:
        for r in range(6):
            for c in range(size - 11, size - 8):
                reserved[r][c] = True
                reserved[c][r] = True

    # Collect zig-zag data bit positions once
    data_coords: list[tuple[int, int]] = []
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
                    data_coords.append((r, c))
        upward = not upward
        col -= 2

    best_grid: list[list[bool]] | None = None
    best_penalty = 1 << 60
    for mask_id in range(8):
        candidate = [row[:] for row in base]
        for idx, (r, c) in enumerate(data_coords):
            raw_bit = bit_stream[idx] if idx < len(bit_stream) else False
            candidate[r][c] = raw_bit ^ _mask_bit(mask_id, r, c)
        _apply_format_and_version(candidate, size, ver, mask_id)
        score = _penalty_score(candidate)
        if score < best_penalty:
            best_penalty = score
            best_grid = candidate

    assert best_grid is not None
    return best_grid


def render_qr_svg(
    text: str,
    *,
    module_px: int = 8,
    quiet_modules: int = 4,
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
                rects.append(
                    f'<rect x="{x}" y="{y}" width="{module_px}" height="{module_px}"/>'
                )
    safe_label = html.escape(text, quote=True)
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {dim} {dim}" '
        f'width="{dim}" height="{dim}" role="img" aria-label="QR for {safe_label}">'
        f'<rect width="100%" height="100%" fill="{bg}" rx="12"/>'
        f'<g fill="{fg}">{"".join(rects)}</g></svg>'
    )


def render_qr_png(
    text: str,
    *,
    module_px: int = 10,
    quiet_modules: int = 4,
    fg: tuple[int, int, int] = (15, 23, 42),
    bg: tuple[int, int, int] = (255, 255, 255),
) -> bytes:
    matrix = encode_qr_matrix(text)
    n = len(matrix)
    dim = (n + quiet_modules * 2) * module_px
    img = Image.new("RGB", (dim, dim), color=bg)
    draw = ImageDraw.Draw(img)
    for r, row in enumerate(matrix):
        for c, dark in enumerate(row):
            if dark:
                x0 = (c + quiet_modules) * module_px
                y0 = (r + quiet_modules) * module_px
                draw.rectangle(
                    (x0, y0, x0 + module_px - 1, y0 + module_px - 1),
                    fill=fg,
                )
    out = io.BytesIO()
    img.save(out, format="PNG")
    return out.getvalue()
