#!/usr/bin/env python3
"""
Assemble high-resolution 1st-form character sprite sheets into:
  1) atlas.png (640x2880 RGBA, 4 cols x 18 rows of 160x160 transparent cells)
  2) <folder_name>.png (clean labeled 4x18 reference sheet using korean_font.ttc)
  3) Optional diagnostic previews (walk_right 4-frame zoom strip, dark-bg alpha check)

Input: 6 generated 4x3 sprite sheets (pure white #FFFFFF background):
  - sheet_01_idle   : idle_down, idle_up, idle_right
  - sheet_02_walk   : walk_down, walk_up, walk_right
  - sheet_03_attack : attack_right, attack_down, attack_up
  - sheet_04_hit    : hit_right, hit_down, hit_up
  - sheet_05_stun   : stun_right, stun_down, stun_up
  - sheet_06_death  : death_right, death_down, death_up

Matches SpriteFactory.ROW_ANIMS and FighterUnit constants exactly:
  CELL_W = 160, CELL_H = 160, COLS = 4, ROWS = 18
  ATLAS_FOOT_OFFSET_PX = 70.0 -> foot baseline at y = 150
  ATLAS_IDLE_HEIGHT_PX ~ 124..132 px
"""

import argparse
import collections
import json
import math
import os
import statistics
import sys
from PIL import Image, ImageDraw, ImageFont

try:
    import numpy as np
    HAS_NUMPY = True
except ImportError:
    HAS_NUMPY = False

CELL_W = 160
CELL_H = 160
COLS = 4
ROWS = 18
FOOT_Y = 150
TARGET_STAND_H = 130.0
MAX_CELL_W = 154
MAX_CELL_H = 150

ROW_LABELS_KO = [
    "idle 앞", "idle 뒤", "idle 우",
    "앞 걷기", "뒤 걷기", "우 걷기",
    "공격 우", "공격 앞", "공격 뒤",
    "피해 우", "피해 앞", "피해 뒤",
    "스턴 우", "스턴 앞", "스턴 뒤",
    "사망 우", "사망 앞", "사망 뒤",
]

ROW_NAMES_EN = [
    "idle_down", "idle_up", "idle_right",
    "walk_down", "walk_up", "walk_right",
    "attack_right", "attack_down", "attack_up",
    "hit_right", "hit_down", "hit_up",
    "stun_right", "stun_down", "stun_up",
    "death_right", "death_down", "death_up",
]

FONT_PATH = "/storage/emulated/0/Works/belt_game/assets/fonts/korean_font.ttc"


def find_split_valleys(proj, count, margin_ratio=0.06):
    """
    Find (count - 1) split coordinates along a 1D foreground projection array.
    First trims outer empty whitespace to [active_lo, active_hi] so wide outer
    canvas margins can NEVER steal an interior split cut, then finds the cleanest
    empty whitespace valleys between the `count` sprites inside [active_lo, active_hi].
    """
    n = len(proj)
    nz = [i for i, v in enumerate(proj) if v > 0]
    if not nz:
        return [int(round(i * n / float(count))) for i in range(count + 1)]

    # Expand active span slightly (up to 4px) while staying strictly inside the real content bounds
    active_lo = max(0, nz[0] - 4)
    active_hi = min(n, nz[-1] + 5)
    span = active_hi - active_lo
    slot = span / float(count)

    cuts = [0]
    for i in range(1, count):
        nom = active_lo + int(round(i * slot))
        lo = max(active_lo + int(round((i - 0.45) * slot)), cuts[-1] + int(slot * 0.40))
        hi = min(active_lo + int(round((i + 0.45) * slot)), active_hi - int(slot * 0.40))
        if lo >= hi:
            cuts.append(nom)
            continue
        seg = proj[lo:hi + 1]
        min_v = min(seg)
        thresh = min_v + max(1, int(0.02 * max(seg) if max(seg) > 0 else 0))
        best_run = None
        cur_start = None
        for idx, val in enumerate(seg):
            if val <= thresh:
                if cur_start is None:
                    cur_start = idx
            else:
                if cur_start is not None:
                    run = (idx - cur_start, cur_start, idx - 1)
                    if best_run is None or run[0] > best_run[0]:
                        best_run = run
                    cur_start = None
        if cur_start is not None:
            run = (len(seg) - cur_start, cur_start, len(seg) - 1)
            if best_run is None or run[0] > best_run[0]:
                best_run = run

        if best_run is not None:
            mid = (best_run[1] + best_run[2]) // 2
            cuts.append(lo + mid)
        else:
            best_idx = min(range(len(seg)), key=lambda k: (seg[k], abs((lo + k) - nom)))
            cuts.append(lo + best_idx)
    cuts.append(n)
    return cuts


def slice_4x3_sheet(img_rgb):
    """
    Slice a 4-col x 3-row white-background sprite sheet cleanly along empty whitespace valleys.
    Returns list of 3 rows, each containing 4 RGB PIL Images.
    """
    w, h = img_rgb.size
    if HAS_NUMPY:
        arr = np.asarray(img_rgb, dtype=np.int16)
        # Foreground pixel: deviates from pure white
        fg = ((255 - arr.min(axis=2)) > 16) | ((arr.max(axis=2) - arr.min(axis=2)) > 14)
        row_proj = fg.sum(axis=1).tolist()
    else:
        px = img_rgb.load()
        row_proj = []
        for y in range(h):
            c = 0
            for x in range(w):
                r, g, b = px[x, y]
                if (255 - min(r, g, b)) > 16 or (max(r, g, b) - min(r, g, b)) > 14:
                    c += 1
            row_proj.append(c)

    y_cuts = find_split_valleys(row_proj, 3)
    rows = []
    for r_idx in range(3):
        y0, y1 = y_cuts[r_idx], y_cuts[r_idx + 1]
        if HAS_NUMPY:
            col_proj = fg[y0:y1, :].sum(axis=0).tolist()
        else:
            col_proj = []
            for x in range(w):
                c = 0
                for y in range(y0, y1):
                    r, g, b = px[x, y]
                    if (255 - min(r, g, b)) > 16 or (max(r, g, b) - min(r, g, b)) > 14:
                        c += 1
                col_proj.append(c)
        x_cuts = find_split_valleys(col_proj, 4)
        row_cells = []
        for c_idx in range(4):
            x0, x1 = x_cuts[c_idx], x_cuts[c_idx + 1]
            row_cells.append(img_rgb.crop((x0, y0, x1, y1)))
        rows.append(row_cells)
    return rows


def remove_white_bg_clean(cell_rgb, clear_enclosed_pockets=True, clear_leg_gaps=True, has_white_shirt=False):
    """
    Remove pure-white background via exterior flood-fill + enclosed pocket cleanup
    (including lower-leg enclosed light pockets below 66% body height, and hair/neck
    pure-white gaps when character doesn't wear a white shirt),
    followed by smooth anti-aliased edge alpha and white-matte decontamination.
    """
    w0, h0 = cell_rgb.size
    # Pad by 2px white so flood fill always wraps around all 4 edges cleanly
    padded = Image.new("RGB", (w0 + 4, h0 + 4), (255, 255, 255))
    padded.paste(cell_rgb, (2, 2))
    w, h = padded.size

    if HAS_NUMPY:
        arr = np.asarray(padded, dtype=np.int16)
        r = arr[:, :, 0]
        g = arr[:, :, 1]
        b = arr[:, :, 2]
        min_c = np.minimum(np.minimum(r, g), b)
        max_c = np.maximum(np.maximum(r, g), b)
        chroma = max_c - min_c
        lum = (0.299 * r + 0.587 * g + 0.114 * b)

        # Candidate exterior background pixels (allow tiny JPEG compression ripple near white)
        bg_cand = (min_c >= 232) & (chroma <= 18)

        # BFS flood fill from all border pixels
        bg_mask = np.zeros((h, w), dtype=bool)
        q = collections.deque()
        for x in range(w):
            if bg_cand[0, x]:
                bg_mask[0, x] = True
                q.append((0, x))
            if bg_cand[h - 1, x]:
                bg_mask[h - 1, x] = True
                q.append((h - 1, x))
        for y in range(1, h - 1):
            if bg_cand[y, 0]:
                bg_mask[y, 0] = True
                q.append((y, 0))
            if bg_cand[y, w - 1]:
                bg_mask[y, w - 1] = True
                q.append((y, w - 1))

        while q:
            cy, cx = q.popleft()
            if cy > 0 and not bg_mask[cy - 1, cx] and bg_cand[cy - 1, cx]:
                bg_mask[cy - 1, cx] = True
                q.append((cy - 1, cx))
            if cy + 1 < h and not bg_mask[cy + 1, cx] and bg_cand[cy + 1, cx]:
                bg_mask[cy + 1, cx] = True
                q.append((cy + 1, cx))
            if cx > 0 and not bg_mask[cy, cx - 1] and bg_cand[cy, cx - 1]:
                bg_mask[cy, cx - 1] = True
                q.append((cy, cx - 1))
            if cx + 1 < w and not bg_mask[cy, cx + 1] and bg_cand[cy, cx + 1]:
                bg_mask[cy, cx + 1] = True
                q.append((cy, cx + 1))

        # Optional: clear genuinely pure flat #FFFFFF enclosed pockets (arm-loop / leg gaps)
        # while strictly protecting soft watercolor white shirts / eyes
        if clear_enclosed_pockets:
            fg_ys = np.where(~bg_mask)[0]
            if len(fg_ys) > 0:
                fg_y0, fg_y1 = int(fg_ys.min()), int(fg_ys.max())
                fg_h = max(1, fg_y1 - fg_y0)
            else:
                fg_y0, fg_y1, fg_h = 0, h - 1, h

            # 1) Lower-leg gap cleanup (strictly below 68% of sprite height where trousers/shoes live):
            # Allows slightly JPEG-shaded neutral pockets (min_c >= 210, chroma <= 20) between calves/knees
            if clear_leg_gaps and fg_h > 30:
                leg_y_start = fg_y0 + int(fg_h * 0.68)
                leg_cand = np.zeros((h, w), dtype=bool)
                leg_cand[leg_y_start:, :] = (min_c[leg_y_start:, :] >= 212) & (chroma[leg_y_start:, :] <= 20) & (~bg_mask[leg_y_start:, :])
                l_vis = np.zeros((h, w), dtype=bool)
                lys, lxs = np.where(leg_cand)
                for sy, sx in zip(lys.tolist(), lxs.tolist()):
                    if l_vis[sy, sx]:
                        continue
                    comp = []
                    cq = collections.deque([(sy, sx)])
                    l_vis[sy, sx] = True
                    while cq:
                        py, px = cq.popleft()
                        comp.append((py, px))
                        for ny, nx in ((py - 1, px), (py + 1, px), (py, px - 1), (py, px + 1)):
                            if 0 <= ny < h and 0 <= nx < w and not l_vis[ny, nx] and leg_cand[ny, nx]:
                                l_vis[ny, nx] = True
                                cq.append((ny, nx))
                    if len(comp) >= 18:
                        mean_m = sum(int(min_c[p[0], p[1]]) for p in comp) / float(len(comp))
                        if mean_m >= 230.0:
                            for py, px in comp:
                                bg_mask[py, px] = True

            # 2) Upper/mid enclosed pure-white voids (e.g. arm-to-waist loop)
            pure_w = (min_c >= 247) & (chroma <= 6) & (~bg_mask)
            visited = np.zeros((h, w), dtype=bool)

            ys, xs = np.where(pure_w)
            for sy, sx in zip(ys.tolist(), xs.tolist()):
                if visited[sy, sx]:
                    continue
                comp = []
                cq = collections.deque([(sy, sx)])
                visited[sy, sx] = True
                while cq:
                    py, px = cq.popleft()
                    comp.append((py, px))
                    for ny, nx in ((py - 1, px), (py + 1, px), (py, px - 1), (py, px + 1)):
                        if 0 <= ny < h and 0 <= nx < w and not visited[ny, nx] and pure_w[ny, nx]:
                            visited[ny, nx] = True
                            cq.append((ny, nx))
                area = len(comp)
                if area < (10 if not has_white_shirt else 25):
                    continue
                cys = [p[0] for p in comp]
                cy_mean = sum(cys) / area
                rel_y = (cy_mean - fg_y0) / float(fg_h)
                vals = [int(min_c[p[0], p[1]]) for p in comp]
                mean_min = sum(vals) / float(area)
                cond_lower = (rel_y > 0.48 and mean_min >= 250.0)
                cond_mid = (rel_y > 0.30 and mean_min >= 253.5 and area >= 90)
                # For characters without a white shirt/coat, also clean pure-white gaps trapped between hair locks/ponytail & neck/shoulders
                cond_hair = (not has_white_shirt and 0.14 <= rel_y <= 0.46 and mean_min >= 246.0 and area >= 10)
                if cond_lower or cond_mid or cond_hair:
                    for py, px in comp:
                        bg_mask[py, px] = True
                    eq = collections.deque(comp)
                    while eq:
                        py, px = eq.popleft()
                        for ny, nx in ((py - 1, px), (py + 1, px), (py, px - 1), (py, px + 1)):
                            if 0 <= ny < h and 0 <= nx < w and not bg_mask[ny, nx] and bg_cand[ny, nx]:
                                bg_mask[ny, nx] = True
                                eq.append((ny, nx))

            # 3) Dedicated hair/neck enclosed white triangle cleanup (for characters without white shirt/collar)
            if not has_white_shirt and fg_h > 40:
                hn_y0 = fg_y0 + int(fg_h * 0.14)
                hn_y1 = fg_y0 + int(fg_h * 0.44)
                hn_cand = np.zeros((h, w), dtype=bool)
                hn_cand[hn_y0:hn_y1, :] = (min_c[hn_y0:hn_y1, :] >= 238) & (chroma[hn_y0:hn_y1, :] <= 14) & (~bg_mask[hn_y0:hn_y1, :])
                hn_vis = np.zeros((h, w), dtype=bool)
                hys, hxs = np.where(hn_cand)
                for sy, sx in zip(hys.tolist(), hxs.tolist()):
                    if hn_vis[sy, sx]:
                        continue
                    comp = []
                    cq = collections.deque([(sy, sx)])
                    hn_vis[sy, sx] = True
                    while cq:
                        py, px = cq.popleft()
                        comp.append((py, px))
                        for ny, nx in ((py - 1, px), (py + 1, px), (py, px - 1), (py, px + 1)):
                            if 0 <= ny < h and 0 <= nx < w and not hn_vis[ny, nx] and hn_cand[ny, nx]:
                                hn_vis[ny, nx] = True
                                cq.append((ny, nx))
                    if len(comp) >= 12:
                        mean_m = sum(int(min_c[p[0], p[1]]) for p in comp) / float(len(comp))
                        if mean_m >= 244.0:
                            for py, px in comp:
                                bg_mask[py, px] = True
                            eq = collections.deque(comp)
                            while eq:
                                py, px = eq.popleft()
                                for ny, nx in ((py - 1, px), (py + 1, px), (py, px - 1), (py, px + 1)):
                                    if 0 <= ny < h and 0 <= nx < w and not bg_mask[ny, nx] and bg_cand[ny, nx]:
                                        bg_mask[ny, nx] = True
                                        eq.append((ny, nx))

        # Remove tiny isolated dust specks far from main sprite (area <= 3 px)
        # Keep genuine dizzy stars/swirls & impact marks (which are >= 5 px)
        alpha = np.where(bg_mask, 0.0, 255.0).astype(np.float32)

        # Anti-aliased boundary decontamination:
        # Find 1-px and 2-px boundary rings of foreground touching bg_mask
        bg_dil1 = bg_mask.copy()
        bg_dil1[1:, :] |= bg_mask[:-1, :]
        bg_dil1[:-1, :] |= bg_mask[1:, :]
        bg_dil1[:, 1:] |= bg_mask[:, :-1]
        bg_dil1[:, :-1] |= bg_mask[:, 1:]
        ring1 = bg_dil1 & (~bg_mask)

        bg_dil2 = bg_dil1.copy()
        bg_dil2[1:, :] |= bg_dil1[:-1, :]
        bg_dil2[:-1, :] |= bg_dil1[1:, :]
        bg_dil2[:, 1:] |= bg_dil1[:, :-1]
        bg_dil2[:, :-1] |= bg_dil1[:, 1:]
        ring2 = bg_dil2 & (~bg_dil1)

        out_r = r.astype(np.float32).copy()
        out_g = g.astype(np.float32).copy()
        out_b = b.astype(np.float32).copy()

        # On ring1: anti-aliased ink pixels blended with white background
        # Any neutral/light-gray edge pixel gets smooth alpha & unpremultiplied dark ink color
        edge1_neutral = ring1 & (chroma <= 28) & (lum >= 85.0)
        a1 = np.clip((248.0 - lum) / (248.0 - 48.0), 0.0, 1.0)
        alpha = np.where(edge1_neutral, a1 * 255.0, alpha)
        # Unpremultiply white matte: C_fg = (C_obs - (1 - a) * 255) / max(a, 0.12)
        safe_a1 = np.maximum(a1, 0.15)
        unp_r1 = np.clip((out_r - (1.0 - a1) * 255.0) / safe_a1, 20.0, 255.0)
        unp_g1 = np.clip((out_g - (1.0 - a1) * 255.0) / safe_a1, 20.0, 255.0)
        unp_b1 = np.clip((out_b - (1.0 - a1) * 255.0) / safe_a1, 20.0, 255.0)
        out_r = np.where(edge1_neutral, unp_r1, out_r)
        out_g = np.where(edge1_neutral, unp_g1, out_g)
        out_b = np.where(edge1_neutral, unp_b1, out_b)

        # Also gently soften colored edge pixels on ring1 that are very bright (>220)
        edge1_bright = ring1 & (~edge1_neutral) & (lum >= 225.0)
        a1b = np.clip((252.0 - lum) / 40.0, 0.0, 1.0)
        alpha = np.where(edge1_bright, a1b * 255.0, alpha)

        # On ring2: catch any lingering JPEG 2nd-pixel white halo (very light gray > 218 touching ink)
        edge2_halo = ring2 & (chroma <= 18) & (lum >= 218.0)
        a2 = np.clip((248.0 - lum) / 60.0, 0.0, 1.0)
        alpha = np.where(edge2_halo, np.minimum(alpha, a2 * 255.0), alpha)

        rgba = np.zeros((h, w, 4), dtype=np.uint8)
        rgba[:, :, 0] = np.clip(out_r, 0, 255).astype(np.uint8)
        rgba[:, :, 1] = np.clip(out_g, 0, 255).astype(np.uint8)
        rgba[:, :, 2] = np.clip(out_b, 0, 255).astype(np.uint8)
        rgba[:, :, 3] = np.clip(alpha, 0, 255).astype(np.uint8)
        # Zero RGB where alpha == 0 for clean compression and bilinear sampling
        zero_a = rgba[:, :, 3] < 8
        rgba[zero_a] = 0
        # Crop away the 2px padding
        rgba = rgba[2:-2, 2:-2, :]
        return Image.fromarray(rgba, mode="RGBA")

    raise RuntimeError("NumPy is required for fast sprite matting.")


def main_body_bbox(img_rgba):
    """
    Find bounding box of the largest connected component (the character's main body),
    so floating dizzy stars, motion swooshes, or impact sparks don't skew centering or standing height.
    Falls back to full bbox if empty.
    """
    arr = np.asarray(img_rgba)
    mask = arr[:, :, 3] > 32
    if not mask.any():
        return None
    h, w = mask.shape
    visited = np.zeros((h, w), dtype=bool)
    best_comp = None
    best_area = 0

    # Downsample by 2 for ultra-fast connected-component labeling
    sm = mask[::2, ::2]
    sh, sw = sm.shape
    sv = np.zeros((sh, sw), dtype=bool)
    ys, xs = np.where(sm)
    for sy, sx in zip(ys.tolist(), xs.tolist()):
        if sv[sy, sx]:
            continue
        q = collections.deque([(sy, sx)])
        sv[sy, sx] = True
        min_x = max_x = sx
        min_y = max_y = sy
        area = 0
        while q:
            py, px = q.popleft()
            area += 1
            if px < min_x: min_x = px
            if px > max_x: max_x = px
            if py < min_y: min_y = py
            if py > max_y: max_y = py
            for ny, nx in ((py - 1, px), (py + 1, px), (py, px - 1), (py, px + 1)):
                if 0 <= ny < sh and 0 <= nx < sw and not sv[ny, nx] and sm[ny, nx]:
                    sv[ny, nx] = True
                    q.append((ny, nx))
        if area > best_area:
            best_area = area
            best_comp = (min_x * 2, min_y * 2, min(w, (max_x + 1) * 2), min(h, (max_y + 1) * 2))

    if best_comp is None:
        return img_rgba.getbbox()
    return best_comp


def place_in_160_cell(sprite_rgba, scale_factor, is_death=False):
    """
    Scale sprite_rgba uniformly by scale_factor (clamping only if it would clip outside 154x150),
    align main body's bottom to FOOT_Y (150), and center main body horizontally at x=80.
    """
    full_bb = sprite_rgba.getbbox()
    if not full_bb:
        return Image.new("RGBA", (CELL_W, CELL_H), (0, 0, 0, 0))

    body_bb = main_body_bbox(sprite_rgba) or full_bb
    fx0, fy0, fx1, fy1 = full_bb
    bx0, by0, bx1, by1 = body_bb

    fw = max(1, fx1 - fx0)
    fh = max(1, fy1 - fy0)

    # Uniform scale, clamped only if full frame (including effects) would overflow the 160x160 cell
    s = scale_factor
    if fw * s > MAX_CELL_W:
        s = min(s, MAX_CELL_W / float(fw))
    if fh * s > MAX_CELL_H:
        s = min(s, MAX_CELL_H / float(fh))

    cropped = sprite_rgba.crop(full_bb)
    nw = max(1, int(round(fw * s)))
    nh = max(1, int(round(fh * s)))
    resized = cropped.resize((nw, nh), Image.Resampling.LANCZOS)

    # Compute main body center & bottom inside resized image
    body_cx_rel = ((bx0 + bx1) * 0.5 - fx0) * s
    body_bot_rel = (by1 - fy0) * s

    # Target x so main body center sits at x = 80
    dx = int(round(CELL_W * 0.5 - body_cx_rel))
    # Clamp dx so no pixels of full frame clip off left/right
    dx = max(2, min(CELL_W - 2 - nw, dx))

    # Target y so main body bottom (feet/ground contact) sits cleanly at FOOT_Y = 150
    dy = int(round(FOOT_Y - body_bot_rel))
    # Clamp dy so nothing clips off top or bottom
    dy = max(2, min(CELL_H - 2 - nh, dy))

    cell = Image.new("RGBA", (CELL_W, CELL_H), (0, 0, 0, 0))
    cell.alpha_composite(resized, (dx, dy))
    return cell


def build_labeled_sheet(atlas_img, title_text, out_path):
    """
    Compose a crisp, high-resolution labeled 4x18 character sprite sheet matching the
    aesthetic of char_profiles_1.png (warm cream paper #FAF7F0, dark charcoal ink typography).
    """
    bg_col = (250, 247, 240)
    ink_col = (30, 28, 26)
    sub_line_col = (218, 212, 200)

    label_w = 210
    col_gap = 28
    row_gap = 12
    pad_x = 36
    pad_top = 110
    pad_bot = 36

    w = pad_x + label_w + COLS * CELL_W + (COLS - 1) * col_gap + pad_x
    h = pad_top + ROWS * CELL_H + (ROWS - 1) * row_gap + pad_bot

    sheet = Image.new("RGBA", (w, h), bg_col + (255,))
    draw = ImageDraw.Draw(sheet)

    try:
        title_font = ImageFont.truetype(FONT_PATH, 36)
        row_font = ImageFont.truetype(FONT_PATH, 26)
    except Exception:
        title_font = ImageFont.load_default()
        row_font = ImageFont.load_default()

    # Title + subtle hand-drawn style underline
    draw.text((pad_x, 30), title_text, fill=ink_col, font=title_font)
    draw.line([(pad_x, 82), (w - pad_x, 82)], fill=ink_col, width=3)

    for r in range(ROWS):
        ry = pad_top + r * (CELL_H + row_gap)
        # Subtle divider between action groups (idle / walk / attack / hit / stun / death)
        if r > 0 and r % 3 == 0:
            draw.line([(pad_x, ry - row_gap // 2), (w - pad_x, ry - row_gap // 2)], fill=sub_line_col, width=2)
        # Row label vertically centered
        label = ROW_LABELS_KO[r]
        bbox_t = draw.textbbox((0, 0), label, font=row_font)
        th = bbox_t[3] - bbox_t[1]
        draw.text((pad_x + 12, ry + (CELL_H - th) // 2 - 4), label, fill=ink_col, font=row_font)

        for c in range(COLS):
            cell = atlas_img.crop((c * CELL_W, r * CELL_H, (c + 1) * CELL_W, (r + 1) * CELL_H))
            cx = pad_x + label_w + c * (CELL_W + col_gap)
            sheet.alpha_composite(cell, (cx, ry))

    sheet.convert("RGB").save(out_path, "PNG", optimize=True)


def verify_atlas(atlas_path, char_id="char"):
    """
    Automated QA check on a 640x2880 RGBA character atlas:
      - Dimensions & mode
      - Zero cyan/green fringe pixels
      - Per-row foot baseline alignment
      - walk_right Col 0 vs Col 2 arm-band pixel difference (catches duplicate near-arm bug!)
    """
    im = Image.open(atlas_path)
    arr = np.asarray(im)
    ok_size = (im.size == (640, 2880) and im.mode == "RGBA")
    r, g, b, a = arr[:, :, 0].astype(np.int16), arr[:, :, 1].astype(np.int16), arr[:, :, 2].astype(np.int16), arr[:, :, 3]
    cyan_px = int(((g > r + 25) & (b > r + 25) & (a > 50)).sum())

    # Check walk_right (row 5) Col 0 vs Col 2 upper-body/arm band (y=55..115 inside 160x160 cell)
    c0 = arr[5 * CELL_H + 55:5 * CELL_H + 115, 0:CELL_W, :]
    c2 = arr[5 * CELL_H + 55:5 * CELL_H + 115, 2 * CELL_W:3 * CELL_W, :]
    mask_union = (c0[:, :, 3] > 60) | (c2[:, :, 3] > 60)
    mask_xor = (c0[:, :, 3] > 60) ^ (c2[:, :, 3] > 60)
    arm_sil_diff = float(mask_xor.sum()) / max(1.0, float(mask_union.sum()))
    rgb_diff = float(np.abs(c0[:, :, :3].astype(np.float32) - c2[:, :, :3].astype(np.float32))[mask_union].mean()) if mask_union.any() else 0.0

    bad_bots = []
    for row_i in range(ROWS):
        for col_i in range(COLS):
            bb = im.crop((col_i * CELL_W, row_i * CELL_H, (col_i + 1) * CELL_W, (row_i + 1) * CELL_H)).getbbox()
            if not bb or bb[3] < 146 or bb[3] > 154:
                bad_bots.append((ROW_NAMES_EN[row_i], col_i, bb[3] if bb else None))

    report = {
        "char_id": char_id,
        "ok_size": ok_size,
        "cyan_px": cyan_px,
        "walk_right_c0_c2_sil_diff": round(arm_sil_diff, 4),
        "walk_right_c0_c2_rgb_diff": round(rgb_diff, 2),
        "bad_baselines": bad_bots,
    }
    print(f"[QA {char_id}] size={im.size} {im.mode} | cyan_px={cyan_px} | walk_right(c0 vs c2) sil_diff={arm_sil_diff:.3f} rgb_diff={rgb_diff:.1f} | bad_bots={len(bad_bots)}")
    if bad_bots:
        print("  Baseline warnings:", bad_bots[:6])
    return report


def build_diagnostics(atlas_img, diag_dir, char_id):
    """
    Save diagnostic verification visuals:
      1) <char_id>_walk_right_zoom.png (4 frames at 2x zoom on checkerboard + dark slate)
      2) <char_id>_walk_right.gif (looping animated GIF at 7.6 fps matching Godot SpriteFactory!)
      3) <char_id>_attack_up_zoom.png (idle_up + 4 attack_up frames at 2x zoom on checkerboard + dark slate)
      4) <char_id>_alpha_check_dark.png (full 4x18 atlas over dark navy to expose any white halo!)
    """
    os.makedirs(diag_dir, exist_ok=True)

    # 1. Walk_right zoom strip (row 5)
    row_wr = 5
    scale = 2
    zw, zh = CELL_W * scale, CELL_H * scale
    strip = Image.new("RGBA", (zw * COLS, zh * 2), (34, 40, 52, 255))
    draw = ImageDraw.Draw(strip)
    sq = 16
    for y in range(0, zh, sq):
        for x in range(0, zw * COLS, sq):
            col = (228, 228, 232, 255) if ((x // sq + y // sq) % 2 == 0) else (206, 206, 212, 255)
            draw.rectangle([x, y, x + sq - 1, y + sq - 1], fill=col)

    gif_frames = []
    for c in range(COLS):
        cell = atlas_img.crop((c * CELL_W, row_wr * CELL_H, (c + 1) * CELL_W, (row_wr + 1) * CELL_H))
        big = cell.resize((zw, zh), Image.Resampling.NEAREST)
        strip.alpha_composite(big, (c * zw, 0))
        strip.alpha_composite(big, (c * zw, zh))
        draw.line([(c * zw, FOOT_Y * scale), ((c + 1) * zw - 1, FOOT_Y * scale)], fill=(255, 80, 80, 140), width=1)
        draw.line([(c * zw, zh + FOOT_Y * scale), ((c + 1) * zw - 1, zh + FOOT_Y * scale)], fill=(255, 80, 80, 140), width=1)
        gf = Image.new("RGBA", (zw, zh), (250, 247, 240, 255))
        gf.alpha_composite(big, (0, 0))
        gif_frames.append(gf.convert("P", palette=Image.Palette.ADAPTIVE))

    strip.convert("RGB").save(os.path.join(diag_dir, f"{char_id}_walk_right_zoom.png"))
    gif_frames[0].save(
        os.path.join(diag_dir, f"{char_id}_walk_right.gif"),
        save_all=True,
        append_images=gif_frames[1:],
        duration=int(round(1000.0 / 7.6)),
        loop=0,
    )

    # 2. Attack_up zoom strip (idle_up col 0 + attack_up cols 0..3)
    au_strip = Image.new("RGBA", (zw * 5, zh * 2), (34, 40, 52, 255))
    au_draw = ImageDraw.Draw(au_strip)
    for y in range(0, zh, sq):
        for x in range(0, zw * 5, sq):
            col = (228, 228, 232, 255) if ((x // sq + y // sq) % 2 == 0) else (206, 206, 212, 255)
            au_draw.rectangle([x, y, x + sq - 1, y + sq - 1], fill=col)
    au_cells = [atlas_img.crop((0, 1 * CELL_H, CELL_W, 2 * CELL_H))] + [
        atlas_img.crop((c * CELL_W, 8 * CELL_H, (c + 1) * CELL_W, 9 * CELL_H)) for c in range(COLS)
    ]
    for idx, cell in enumerate(au_cells):
        big = cell.resize((zw, zh), Image.Resampling.NEAREST)
        au_strip.alpha_composite(big, (idx * zw, 0))
        au_strip.alpha_composite(big, (idx * zw, zh))
        au_draw.line([(idx * zw, FOOT_Y * scale), ((idx + 1) * zw - 1, FOOT_Y * scale)], fill=(255, 80, 80, 140), width=1)
        au_draw.line([(idx * zw, zh + FOOT_Y * scale), ((idx + 1) * zw - 1, zh + FOOT_Y * scale)], fill=(255, 80, 80, 140), width=1)
    au_strip.convert("RGB").save(os.path.join(diag_dir, f"{char_id}_attack_up_zoom.png"))

    # 3. Full 4x18 dark-background alpha check (compact 640x2880 over dark slate)
    dark = Image.new("RGBA", atlas_img.size, (26, 32, 44, 255))
    dark.alpha_composite(atlas_img)
    dark.convert("RGB").save(os.path.join(diag_dir, f"{char_id}_alpha_check_dark.png"))


def assemble_character(sheet_paths, out_atlas_path, out_labeled_path, title_text, diag_dir=None, char_id="char", target_stand_h=TARGET_STAND_H, has_white_shirt=False):
    """
    sheet_paths: list of 6 paths [idle, walk, attack, hit, stun, death]
    """
    assert len(sheet_paths) == 6, "Expected exactly 6 sheet paths"

    # Extract all 18 rows x 4 cols of clean RGBA sprites
    all_rows_rgba = []
    sheet_body_heights = []

    for s_idx, spath in enumerate(sheet_paths):
        img = Image.open(spath).convert("RGB")
        rows_rgb = slice_4x3_sheet(img)
        s_heights = []
        for r_rgb in rows_rgb:
            row_rgba = []
            for c_idx, cell_rgb in enumerate(r_rgb):
                sp = remove_white_bg_clean(cell_rgb, clear_enclosed_pockets=True, has_white_shirt=has_white_shirt)
                row_rgba.append(sp)
                bb = main_body_bbox(sp)
                if bb:
                    bh = bb[3] - bb[1]
                    # For death sheet (s_idx==5), only measure Col 0 (standing/buckling) for reference height!
                    # For attack/hit/stun, standing frames give accurate scale reference
                    if s_idx == 5:
                        if c_idx == 0:
                            s_heights.append(bh)
                    else:
                        s_heights.append(bh)
            all_rows_rgba.append(row_rgba)
        sheet_body_heights.append((img.size[1], s_heights))

    # Reference standing body height from Sheet 0 (Idle)
    idle_img_h, idle_hs = sheet_body_heights[0]
    h_ref_idle = statistics.median(idle_hs)
    base_scale = target_stand_h / h_ref_idle

    print(f"[{char_id}] Idle img_h={idle_img_h}, median body_h={h_ref_idle:.1f}px -> base_scale={base_scale:.4f}")

    atlas = Image.new("RGBA", (CELL_W * COLS, CELL_H * ROWS), (0, 0, 0, 0))

    for s_idx in range(6):
        img_h, s_hs = sheet_body_heights[s_idx]
        # Scale expected from resolution ratio
        res_scale = base_scale * (idle_img_h / float(img_h))
        if s_idx == 0:
            s_scale = base_scale
        elif s_idx == 5:
            # Death sheet: keep tightly matched to Idle resolution scale (Col 0 is already slightly hunched ~94%)
            if s_hs:
                est_stand_h = statistics.median(s_hs) / 0.94
                cand = target_stand_h / est_stand_h
                s_scale = max(res_scale * 0.92, min(res_scale * 1.08, cand))
            else:
                s_scale = res_scale
        else:
            # Walk, Attack, Hit, Stun: compute scale from sheet median standing height, softly clamped around res_scale
            if s_hs:
                # Attack/Hit/Stun crouched frames are slightly shorter (~95-97%), use 75th percentile
                s_sorted = sorted(s_hs)
                p75 = s_sorted[int(0.75 * (len(s_sorted) - 1))]
                cand = target_stand_h / float(p75)
                s_scale = max(res_scale * 0.90, min(res_scale * 1.12, cand))
            else:
                s_scale = res_scale

        print(f"  Sheet {s_idx+1}: img_h={img_h}, med_h={statistics.median(s_hs) if s_hs else 0:.1f} -> scale={s_scale:.4f}")

        for local_r in range(3):
            global_r = s_idx * 3 + local_r
            for c in range(COLS):
                sp = all_rows_rgba[global_r][c]
                cell = place_in_160_cell(sp, s_scale, is_death=(s_idx == 5))
                atlas.paste(cell, (c * CELL_W, global_r * CELL_H))

    os.makedirs(os.path.dirname(out_atlas_path), exist_ok=True)
    atlas.save(out_atlas_path, "PNG", optimize=True)
    print(f"  Saved atlas -> {out_atlas_path} ({atlas.size}, {atlas.mode})")

    if out_labeled_path:
        build_labeled_sheet(atlas, title_text, out_labeled_path)
        print(f"  Saved labeled sheet -> {out_labeled_path}")

    if diag_dir:
        build_diagnostics(atlas, diag_dir, char_id)
        print(f"  Saved diagnostics -> {diag_dir}")

    return verify_atlas(out_atlas_path, char_id=char_id)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--char-id", required=True)
    parser.add_argument("--title", required=True)
    parser.add_argument("--out-atlas", required=True)
    parser.add_argument("--out-labeled", required=True)
    parser.add_argument("--diag-dir", default=None)
    parser.add_argument("--stand-h", type=float, default=TARGET_STAND_H)
    parser.add_argument("--sheets", nargs=6, required=True, help="6 sheets: idle walk attack hit stun death")
    args = parser.parse_args()
    assemble_character(
        args.sheets,
        args.out_atlas,
        args.out_labeled,
        args.title,
        diag_dir=args.diag_dir,
        char_id=args.char_id,
        target_stand_h=args.stand_h,
    )


if __name__ == "__main__":
    main()
