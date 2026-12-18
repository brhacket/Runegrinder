#!/usr/bin/env python3
"""Runegrinder pixel-art generator.

Parametric humanoid renderer: draws outlined, shaded pixel figures from a
simple skeleton so walk/attack/cast cycles come out consistent for every
class and monster. Outputs sprite sheets (rows = directions, cols = frames)
plus tiles, gore, effects and UI art.

Usage: python3 tools/gen_sprites.py
"""
from __future__ import annotations

import math
import os
import random

from PIL import Image, ImageDraw, ImageChops, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "sprites")

FRAME = 64           # frame size (world px)
CHAR_H = 40          # nominal character height

# Direction rows: 0 down, 1 up, 2 left (right = mirrored at runtime)
DIRS = 4

# Animation column layout (must match src/autoload/db.gd ANIM layout)
ANIMS = [("idle", 2), ("walk", 6), ("attack", 4), ("cast", 4), ("death", 4)]
COLS = sum(n for _, n in ANIMS)

OUTLINE = (10, 8, 10, 255)


# ---------------------------------------------------------------- helpers
def new_frame(w: int = FRAME, h: int = FRAME) -> Image.Image:
    return Image.new("RGBA", (w, h), (0, 0, 0, 0))


def blend(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3)) + (255,)


def shade(color, f):
    """f>0 lighten toward white, f<0 darken toward black."""
    if f >= 0:
        return blend(color, (255, 255, 255), min(f, 1.0))
    return blend(color, (0, 0, 0), min(-f, 1.0))


def limb(d: ImageDraw.ImageDraw, p0, p1, w, fill, outline=OUTLINE):
    """Outlined capsule between two points."""
    x0, y0 = p0
    x1, y1 = p1
    # outline pass
    d.line([x0, y0, x1, y1], fill=outline, width=w + 2)
    for (x, y) in (p0, p1):
        d.ellipse([x - (w + 2) / 2, y - (w + 2) / 2, x + (w + 2) / 2, y + (w + 2) / 2], fill=outline)
    # fill pass
    d.line([x0, y0, x1, y1], fill=fill, width=w)
    for (x, y) in (p0, p1):
        d.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=fill)


def poly(d: ImageDraw.ImageDraw, pts, fill, outline=OUTLINE):
    d.polygon(pts, fill=outline)
    # inset roughly toward centroid
    cx = sum(p[0] for p in pts) / len(pts)
    cy = sum(p[1] for p in pts) / len(pts)
    inner = []
    for x, y in pts:
        vx, vy = x - cx, y - cy
        n = math.hypot(vx, vy) or 1.0
        inner.append((x - vx / n * 1.4, y - vy / n * 1.4))
    d.polygon(inner, fill=fill)


def circle(d: ImageDraw.ImageDraw, c, r, fill, outline=OUTLINE):
    x, y = c
    d.ellipse([x - r - 1, y - r - 1, x + r + 1, y + r + 1], fill=outline)
    d.ellipse([x - r, y - r, x + r, y + r], fill=fill)


def dot(d: ImageDraw.ImageDraw, c, r, fill):
    x, y = c
    d.ellipse([x - r, y - r, x + r, y + r], fill=fill)


# ---------------------------------------------------------------- skeleton
def with_outline(body: Image.Image, color=OUTLINE) -> Image.Image:
    """1px silhouette outline behind the drawn body (crisper than per-limb lines)."""
    a = body.split()[-1].point(lambda v: 255 if v > 40 else 0)
    dil = a.filter(ImageFilter.MaxFilter(3))
    mask = ImageChops.subtract(dil, a)
    out = Image.new("RGBA", body.size, (0, 0, 0, 0))
    out.paste(Image.new("RGBA", body.size, color), (0, 0), mask)
    out.paste(body, (0, 0), body)
    return out


def limb2(d, p0, p1, w, fill):
    """Un-outlined capsule (silhouette outline added in post)."""
    d.line([p0, p1], fill=fill, width=max(1, int(w)))
    r = w / 2.0
    for p in (p0, p1):
        d.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=fill)


def poly2(d, pts, fill):
    d.polygon(pts, fill=fill)


class Rig:
    """2.5D humanoid. facing: 0 down, 1 up, 2 left (right = mirror of left)."""

    def __init__(self, facing=0, scale=1.0, bulk=1.0):
        self.facing = facing
        self.s = scale
        self.bulk = bulk
        self.cx = 32
        self.feet_y = 60
        self.hip_y = self.feet_y - 16 * scale
        self.sh_y = self.feet_y - 32 * scale
        self.head_y = self.feet_y - 41 * scale
        self.head_r = max(5, int(round(6 * scale * (0.92 + 0.08 * bulk))))
        self.leg_w = max(4, int(round(4.5 * bulk * scale)))
        self.arm_w = max(3, int(round(4 * bulk * scale)))
        self.hip_half = max(3, int(round(4 * bulk * scale)))
        self.sh_half = max(6, int(round(7.5 * bulk * scale)))
        # pose state
        self.leg_phase = 0.0
        self.arm_a = [0.0, 0.0]       # [far arm, near arm] swing, signed
        self.weapon_angle = None      # absolute screen radians
        self.lean = 0                 # px, shoulders shift
        self.arm_fwd = 0.0            # 0..1 both arms reach toward aim
        self.body_bob = 0
        self.crouch = 0
        self.dead_t = 0.0

    # -- helpers --------------------------------------------------------
    @property
    def profile(self) -> bool:
        return self.facing == 2

    @property
    def weapon_side(self) -> int:
        """Screen side of the arm that holds the weapon (drawn last)."""
        return -1 if self.profile else 1

    def aim(self):
        if self.facing == 0:
            return (0.0, 1.0)
        if self.facing == 1:
            return (0.0, -1.0)
        return (-1.0, 0.0)

    def head_pos(self):
        x = self.cx + self.lean * 0.5 + (-1 if self.profile else 0)
        return (x, self.head_y + self.body_bob + self.crouch)

    def shoulder(self, side: int):
        y = self.sh_y + self.body_bob + self.crouch
        if self.profile:
            x = self.cx + self.lean + (3 if side > 0 else -2)
            return (x, y)
        return (self.cx + side * self.sh_half + self.lean, y)

    def hip(self, side: int):
        y = self.hip_y + self.body_bob + self.crouch
        if self.profile:
            return (self.cx + side * 1.5, y)
        return (self.cx + side * self.hip_half, y)

    def leg_pts(self, side: int, phase: float):
        """side: -1 screen-left leg, +1 screen-right (profile: -1 front)."""
        swing = math.sin(phase * math.tau)
        lift = max(0.0, math.sin(phase * math.tau)) * (5 if self.profile else 4)
        hx, hy = self.hip(side)
        if self.profile:
            fx = hx - swing * 7          # forward = -x (facing left)
            knee_x = (hx + fx) / 2 - 1
            knee_y = (hy + (self.feet_y - lift)) / 2 + 1
            return (hx, hy), (knee_x, knee_y), (fx, self.feet_y - lift + self.body_bob * 0.4)
        fx = hx + swing * 6
        knee_x = (hx + fx) / 2
        knee_y = (hy + (self.feet_y - lift)) / 2 + 1
        return (hx, hy), (knee_x, knee_y), (fx, self.feet_y - lift + self.body_bob * 0.4)

    def arm_pts(self, side: int, a: float):
        """side: arm on screen side; a=0 hangs down, + swings outward/forward."""
        sx, sy = self.shoulder(side)
        if self.arm_fwd > 0 and side == self.weapon_side:
            ax, ay = self.aim()
            reach = self.arm_fwd * 14 * self.s
            hx, hy = sx + ax * reach, sy + ay * reach
            ex, ey = sx + ax * reach * 0.5, sy + ay * reach * 0.5 + 2
            return (sx, sy), (ex, ey), (hx, hy)
        if self.profile:
            hx = sx - math.sin(a) * 9
            hy = sy + math.cos(a) * 11 * self.s
        else:
            hx = sx + math.sin(a) * 6
            hy = sy + math.cos(a) * 12 * self.s
        ex = (sx + hx) / 2 - side * 1.0
        ey = (sy + hy) / 2 + 1
        return (sx, sy), (ex, ey), (hx, hy)

    def hand(self, side: int):
        return self.arm_pts(side, 0.0)[2]


# ---------------------------------------------------------------- weapons
def draw_weapon(d, hand, angle, pal, kind, s=1.0, glow=None):
    hx, hy = hand
    ux, uy = math.cos(angle), math.sin(angle)
    px, py = -uy, ux

    def pt(along, side=0.0):
        return (hx + ux * along * s + px * side * s, hy + uy * along * s + py * side * s)

    metal = pal["metal"]
    dark = shade(metal, -0.35)
    light = shade(metal, 0.35)
    wood = pal.get("wood", (78, 58, 40, 255))
    leather = pal.get("leather", (60, 45, 35, 255))

    if kind == "mace":
        limb2(d, pt(-3), pt(15), 3, wood)
        circle_noline(d, pt(17), 5, metal)
        for a in range(0, 360, 90):
            r = math.radians(a)
            tip = (pt(17)[0] + math.cos(r) * 7, pt(17)[1] + math.sin(r) * 7)
            d.line([pt(17), tip], fill=dark, width=2)
        dot(d, (pt(17)[0] - 1, pt(17)[1] - 2), 1, shade(metal, 0.5))
    elif kind == "sword":
        limb2(d, pt(-3), pt(4), 3, leather)
        d.line([pt(4, -4), pt(4, 4)], fill=dark, width=3)
        b0, b1 = pt(4), pt(22)
        d.line([b0, b1], fill=dark, width=5)
        d.line([b0, b1], fill=metal, width=3)
        d.line([(b0[0] + px, b0[1] + py), (b1[0] + px, b1[1] + py)], fill=light, width=1)
        d.polygon([pt(22, -2), pt(22, 2), pt(24)], fill=light)
    elif kind == "dagger":
        limb2(d, pt(-2), pt(3), 3, leather)
        d.line([pt(3, -3), pt(3, 3)], fill=dark, width=2)
        d.line([pt(3), pt(12)], fill=metal, width=3)
        d.line([pt(3), pt(11)], fill=light, width=1)
        d.polygon([pt(12, -1.5), pt(12, 1.5), pt(14)], fill=light)
    elif kind == "bow":
        center = pt(6)
        r = 14 * s
        box = [center[0] - r, center[1] - r, center[0] + r, center[1] + r]
        d.arc(box, start=math.degrees(angle) - 72, end=math.degrees(angle) + 72,
              fill=wood, width=3)
        a0 = math.radians(math.degrees(angle) - 72)
        a1 = math.radians(math.degrees(angle) + 72)
        p0 = (center[0] + math.cos(a0) * r, center[1] + math.sin(a0) * r)
        p1 = (center[0] + math.cos(a1) * r, center[1] + math.sin(a1) * r)
        d.line([p0, p1], fill=(214, 204, 184, 255), width=1)
        # grip
        d.line([pt(4, -2), pt(4, 2)], fill=dark, width=3)
    elif kind == "crossbow":
        limb2(d, pt(-5), pt(9), 3, wood)
        f = pt(8)
        d.line([(f[0] - px * 9 * s, f[1] - py * 9 * s), (f[0] + px * 9 * s, f[1] + py * 9 * s)],
               fill=dark, width=3)
        d.line([(f[0] - px * 9 * s, f[1] - py * 9 * s), (f[0] + ux * 4, f[1] + uy * 4)],
               fill=(214, 204, 184, 255), width=1)
        d.line([(f[0] + px * 9 * s, f[1] + py * 9 * s), (f[0] + ux * 4, f[1] + uy * 4)],
               fill=(214, 204, 184, 255), width=1)
        circle_noline(d, pt(3), 2, metal)
        d.line([pt(0, -3), pt(6, -3)], fill=dark, width=2)
    elif kind in ("staff", "talisman"):
        limb2(d, pt(-6), pt(18), 3, wood)
        if kind == "staff":
            if glow:
                circle_noline(d, pt(20), 4, glow)
                dot(d, pt(20), 2, shade(glow, 0.6))
            else:
                circle_noline(d, pt(20), 4, metal)
                dot(d, (pt(20)[0] - 1, pt(20)[1] - 1), 1, shade(metal, 0.5))
        else:
            circle_noline(d, pt(19), 3, pal.get("cloth2", (150, 120, 70, 255)))
            d.line([pt(19), pt(25, -2)], fill=(232, 226, 210, 255), width=2)
            d.line([pt(19), pt(25, 2)], fill=(232, 226, 210, 255), width=2)
    elif kind == "spear":
        limb2(d, pt(-9), pt(15), 3, wood)
        d.polygon([pt(15, -3), pt(15, 3), pt(24)], fill=metal)
        d.polygon([pt(16, -1), pt(16, 1), pt(22)], fill=light)
    elif kind == "quarterstaff":
        limb2(d, pt(-13), pt(16), 3, wood)
        d.line([pt(9, -3), pt(9, 3)], fill=dark, width=2)
        d.line([pt(-7, -3), pt(-7, 3)], fill=dark, width=2)
        d.line([pt(9, -3), pt(9, 3)], fill=light, width=1)
    elif kind == "wand":
        limb2(d, pt(-2), pt(9), 3, leather)
        if glow:
            circle_noline(d, pt(11), 3, glow)
        else:
            circle_noline(d, pt(11), 3, metal)
    elif kind == "claw":
        for i in range(3):
            off = (i - 1) * 2.5
            d.line([pt(1, off), pt(11 + i, off + 1)], fill=(238, 234, 224, 255), width=2)
            d.line([pt(1, off), pt(9 + i, off + 1)], fill=(255, 255, 255, 255), width=1)


def circle_noline(d, c, r, fill):
    d.ellipse([c[0] - r, c[1] - r, c[0] + r, c[1] + r], fill=fill)


def outline_of(color):
    return shade(color, -0.6)


# ---------------------------------------------------------------- heads
def draw_head(d, rig: Rig, pal, style):
    hx, hy = rig.head_pos()
    r = rig.head_r
    skin = pal["skin"]
    hair = pal.get("hair", (40, 32, 28, 255))
    f = rig.facing
    prof = rig.profile

    def eyes_down():
        d.point((hx - 2, hy + 1), fill=(24, 18, 18, 255))
        d.point((hx + 2, hy + 1), fill=(24, 18, 18, 255))

    def eyes_prof():
        d.point((hx - r + 3, hy + 1), fill=(24, 18, 18, 255))

    def nose_prof(col=skin):
        d.polygon([(hx - r, hy), (hx - r - 2, hy + 3), (hx - r + 1, hy + 4)], fill=col)

    def back_of_head(col):
        d.ellipse([hx - r, hy - r, hx + r, hy + r], fill=col)

    if style == "hood":
        cloth = pal["cloth"]
        if f == 1:
            back_of_head(cloth)
            d.polygon([(hx - r, hy), (hx, hy - r - 3), (hx + r, hy)], fill=shade(cloth, -0.2))
        elif prof:
            back_of_head(cloth)
            d.ellipse([hx - r + 1, hy - 1, hx + 2, hy + r - 2], fill=skin)
            eyes_prof()
            d.polygon([(hx + r - 2, hy - 1), (hx + r + 3, hy + 3), (hx + r - 2, hy + 6)],
                      fill=shade(cloth, -0.2))
        else:
            back_of_head(cloth)
            d.ellipse([hx - r + 2, hy - 1, hx + r - 2, hy + r - 1], fill=skin)
            eyes_down()
            d.polygon([(hx - r, hy), (hx, hy - r - 3), (hx + r, hy)], fill=shade(cloth, -0.2))
    elif style == "helm":
        metal = pal["metal"]
        if f == 1:
            back_of_head(metal)
            d.line([hx - r + 2, hy - 2, hx + r - 2, hy - 2], fill=shade(metal, -0.3), width=1)
            d.polygon([(hx - 2, hy - r), (hx + 1, hy - r - 4), (hx + 4, hy - r + 1)],
                      fill=pal.get("accent", (180, 60, 50, 255)))
        elif prof:
            back_of_head(metal)
            d.rectangle([hx - r, hy, hx + 1, hy + 2], fill=(16, 12, 14, 255))
            d.polygon([(hx - 2, hy - r), (hx + 2, hy - r - 4), (hx + 5, hy - r + 1)],
                      fill=pal.get("accent", (180, 60, 50, 255)))
            d.line([hx - r + 1, hy - r + 2, hx + r - 2, hy - r + 2], fill=shade(metal, 0.4), width=1)
        else:
            back_of_head(metal)
            d.rectangle([hx - r + 1, hy, hx + r - 1, hy + 2], fill=(16, 12, 14, 255))
            d.line([hx - r + 2, hy - r + 2, hx + r - 2, hy - r + 2], fill=shade(metal, 0.4), width=1)
    elif style == "hat":
        cloth = pal["cloth"]
        if f == 1:
            back_of_head(hair)
            d.ellipse([hx - r - 3, hy - r + 2, hx + r + 3, hy + 3], fill=shade(cloth, -0.15))
            d.polygon([(hx - r + 1, hy - r + 2), (hx + 1, hy - r - 8), (hx + r - 1, hy - r + 2)],
                      fill=cloth)
        else:
            back_of_head(skin)
            if f == 0:
                eyes_down()
            else:
                eyes_prof()
                nose_prof()
            brim_y = hy - r + 3
            d.ellipse([hx - r - 3, brim_y - 2, hx + r + 3, brim_y + 5], fill=shade(cloth, -0.35))
            d.ellipse([hx - r - 2, brim_y - 1, hx + r + 2, brim_y + 4], fill=cloth)
            d.polygon([(hx - r + 1, brim_y), (hx + 1, brim_y - r - 5), (hx + r - 1, brim_y)],
                      fill=shade(cloth, -0.12))
            d.line([(hx - r + 2, brim_y + 1), (hx + r - 2, brim_y + 1)],
                   fill=pal.get("accent", (140, 60, 160, 255)), width=1)
    elif style == "bare":
        if f == 1:
            back_of_head(skin)
            d.chord([hx - r, hy - r, hx + r, hy + r], 180, 360, fill=hair)
        else:
            back_of_head(skin)
            d.chord([hx - r, hy - r, hx + r, hy + r], 180, 360, fill=hair)
            if f == 0:
                eyes_down()
                d.line([hx - 2, hy + 4, hx + 2, hy + 4], fill=shade(skin, -0.4), width=1)
            else:
                eyes_prof()
                nose_prof()
                d.line([hx + 1, hy - r + 1, hx + r - 1, hy - r + 3], fill=hair, width=2)
    elif style == "circlet":
        metal = pal.get("metal", (200, 180, 90, 255))
        back_of_head(skin)
        d.chord([hx - r, hy - r, hx + r, hy + r], 180, 360, fill=hair)
        if f == 1:
            d.line([hx - r, hy - r + 3, hx + r, hy - r + 3], fill=metal, width=1)
        else:
            d.line([hx - r, hy - r + 3, hx + r, hy - r + 3], fill=metal, width=1)
            if f == 0:
                eyes_down()
            else:
                eyes_prof()
                nose_prof()
    elif style == "antler":
        back_of_head(skin)
        d.chord([hx - r, hy - r, hx + r, hy + r], 180, 360, fill=hair)
        for s_ in (-1, 1):
            base = (hx + s_ * (r - 1), hy - r + 1)
            tip = (hx + s_ * (r + 4), hy - r - 5)
            d.line([base, tip], fill=(228, 218, 198, 255), width=2)
            d.line([tip, (tip[0] - s_, tip[1] - 4)], fill=(228, 218, 198, 255), width=1)
        if f == 0:
            eyes_down()
        elif f == 2:
            eyes_prof()
            nose_prof()
    elif style == "mask":
        cloth = pal["cloth"]
        wrap = pal.get("accent", (90, 70, 140, 255))
        if f == 1:
            back_of_head(cloth)
            d.polygon([(hx - r, hy), (hx, hy - r - 3), (hx + r, hy)], fill=shade(cloth, -0.25))
        elif prof:
            back_of_head(cloth)
            d.rectangle([hx - r + 1, hy + 1, hx + 2, hy + r - 2], fill=wrap)
            d.rectangle([hx - r + 1, hy - 1, hx + 2, hy + 2], fill=(18, 14, 20, 255))
            d.point((hx - r + 3, hy), fill=(235, 220, 120, 255))
            d.polygon([(hx - r, hy - 1), (hx, hy - r - 3), (hx + r, hy)], fill=shade(cloth, -0.25))
        else:
            back_of_head(cloth)
            d.rectangle([hx - r + 2, hy + 1, hx + r - 2, hy + r - 1], fill=wrap)
            d.rectangle([hx - r + 2, hy - 1, hx + r - 2, hy + 2], fill=(18, 14, 20, 255))
            d.point((hx - 2, hy), fill=(235, 220, 120, 255))
            d.point((hx + 2, hy), fill=(235, 220, 120, 255))
            d.polygon([(hx - r, hy - 1), (hx, hy - r - 3), (hx + r, hy)], fill=shade(cloth, -0.25))
    elif style == "bone":
        bone = (228, 222, 202, 255)
        if f == 1:
            back_of_head(bone)
            d.line([hx - r + 2, hy - 3, hx + r - 2, hy - 3], fill=(188, 182, 164, 255), width=1)
            d.line([hx, hy - r + 2, hx, hy - 2], fill=(188, 182, 164, 255), width=1)
        elif prof:
            back_of_head(bone)
            d.rectangle([hx - r + 2, hy - 1, hx - r + 5, hy + 2], fill=(22, 18, 18, 255))
            d.polygon([(hx - r, hy + 3), (hx - r - 2, hy + 5), (hx - r + 2, hy + 6)], fill=bone)
            d.line([hx - r + 2, hy + 4, hx + 1, hy + 4], fill=(70, 60, 54, 255), width=1)
            for i in range(3):
                d.line([hx - r + 3 + i * 2, hy + 4, hx - r + 3 + i * 2, hy + 6],
                       fill=(70, 60, 54, 255), width=1)
        else:
            back_of_head(bone)
            d.rectangle([hx - 4, hy - 1, hx - 2, hy + 2], fill=(22, 18, 18, 255))
            d.rectangle([hx + 2, hy - 1, hx + 4, hy + 2], fill=(22, 18, 18, 255))
            d.line([hx - 3, hy + 4, hx + 3, hy + 4], fill=(70, 60, 54, 255), width=1)
            for i in range(3):
                d.line([hx - 2 + i * 2, hy + 4, hx - 2 + i * 2, hy + 6],
                       fill=(70, 60, 54, 255), width=1)
    elif style == "beast":
        skin = pal["skin"]
        if f == 1:
            back_of_head(skin)
            d.polygon([(hx + 1, hy - r), (hx + 4, hy - r - 4), (hx + 6, hy - r + 1)],
                      fill=shade(skin, -0.3))
        elif prof:
            back_of_head(skin)
            d.polygon([(hx - r, hy), (hx - r - 6, hy + 3), (hx - r + 1, hy + 6)], fill=skin)
            d.polygon([(hx - r - 6, hy + 3), (hx - r - 6, hy + 5), (hx - r, hy + 6)],
                      fill=shade(skin, -0.3))
            d.point((hx - r + 3, hy + 1), fill=(255, 70, 44, 255))
            d.polygon([(hx + 1, hy - r), (hx + 4, hy - r - 4), (hx + 6, hy - r + 1)],
                      fill=shade(skin, -0.3))
            d.line([hx - r + 1, hy + 5, hx - r + 5, hy + 5], fill=(240, 236, 226, 255), width=1)
        else:
            back_of_head(skin)
            d.ellipse([hx - 3, hy, hx + 3, hy + r - 1], fill=shade(skin, -0.18))
            d.point((hx - 2, hy - 1), fill=(255, 70, 44, 255))
            d.point((hx + 2, hy - 1), fill=(255, 70, 44, 255))
            d.line([hx - 2, hy + r - 3, hx + 2, hy + r - 3], fill=(240, 236, 226, 255), width=1)
    else:  # plain
        if f == 1:
            back_of_head(skin)
            d.chord([hx - r, hy - r, hx + r, hy + r], 180, 360, fill=hair)
        else:
            back_of_head(skin)
            d.chord([hx - r, hy - r, hx + r, hy + r], 180, 360, fill=hair)
            if f == 0:
                eyes_down()
            else:
                eyes_prof()
                nose_prof()


# ---------------------------------------------------------------- bodies
def draw_body(d, rig: Rig, pal, opts):
    cloth = pal["cloth"]
    cloth2 = pal.get("cloth2", shade(cloth, 0.18))
    metal = pal["metal"]
    leather = pal.get("leather", shade(cloth, -0.3))
    pants = shade(leather, -0.25) if opts.get("plate") else leather
    s = rig.s

    # death: collapse pose handled via rig.crouch/lean set in frame_for
    phase = rig.leg_phase

    # ---- far leg / far arm (behind body)
    far_leg = 1 if not rig.profile else 1     # screen-right leg drawn first
    hip, knee, foot = rig.leg_pts(far_leg, phase + 0.5)
    limb2(d, hip, knee, rig.leg_w, shade(pants, -0.18))
    limb2(d, knee, foot, rig.leg_w - 1, shade(pants, -0.18))
    d.ellipse([foot[0] - 3, foot[1] - 2, foot[0] + 3, foot[1] + 2], fill=shade(leather, -0.12))

    far_side = -rig.weapon_side   # opposite of the weapon arm
    sh, el, hd = rig.arm_pts(far_side, rig.arm_a[0])
    limb2(d, sh, el, rig.arm_w, shade(cloth, -0.28))
    limb2(d, el, hd, rig.arm_w - 1, shade(leather, -0.1) if opts.get("gloves") else shade(cloth, -0.28))
    if opts.get("claw_back"):
        for i in range(3):
            d.line([hd, (hd[0] + 5, hd[1] + 1 + i * 2 - 2)], fill=(232, 228, 218, 255), width=1)

    # ---- torso
    if rig.profile:
        lean = rig.lean
        top_f = rig.cx - 4 + lean      # front (screen-left, facing dir)
        top_b = rig.cx + 4 + lean
        bot_f = rig.cx - 3
        bot_b = rig.cx + 4
        pts = [(top_f, rig.sh_y + rig.body_bob + rig.crouch),
               (top_b, rig.sh_y + rig.body_bob + rig.crouch),
               (bot_b, rig.hip_y + rig.body_bob + rig.crouch),
               (bot_f, rig.hip_y + rig.body_bob + rig.crouch)]
        poly2(d, pts, cloth)
        # chest shading front edge
        d.line([(top_f + 1, rig.sh_y + 2 + rig.body_bob), (bot_f + 1, rig.hip_y - 1 + rig.body_bob)],
               fill=shade(cloth, 0.22), width=1)
    else:
        shL = rig.shoulder(-1)
        shR = rig.shoulder(1)
        hipL = rig.hip(-1)
        hipR = rig.hip(1)
        poly2(d, [shL, shR, hipR, hipL], cloth)
        mid_s = ((shL[0] + shR[0]) / 2, shL[1])
        mid_h = ((hipL[0] + hipR[0]) / 2, hipL[1])
        # light from upper-left
        d.line([(shL[0] + 1, shL[1] + 1), (hipL[0] + 1, hipL[1] - 1)],
               fill=shade(cloth, 0.25), width=1)
        d.line([(shR[0] - 1, shR[1] + 1), (hipR[0] - 1, hipR[1] - 1)],
               fill=shade(cloth, -0.3), width=1)

    if opts.get("plate"):
        if rig.profile:
            d.polygon([(rig.cx - 3 + rig.lean, rig.sh_y + 2 + rig.body_bob + rig.crouch),
                       (rig.cx + 3 + rig.lean, rig.sh_y + 2 + rig.body_bob + rig.crouch),
                       (rig.cx + 3, rig.hip_y - 5 + rig.body_bob + rig.crouch),
                       (rig.cx - 2, rig.hip_y - 5 + rig.body_bob + rig.crouch)],
                      fill=metal)
            d.line([(rig.cx - 1 + rig.lean, rig.sh_y + 3 + rig.body_bob),
                    (rig.cx - 1, rig.hip_y - 6 + rig.body_bob)], fill=shade(metal, 0.3), width=1)
        else:
            shL = rig.shoulder(-1); shR = rig.shoulder(1)
            hipL = rig.hip(-1); hipR = rig.hip(1)
            plate = [(shL[0] + 1, shL[1] + 1), (shR[0] - 1, shR[1] + 1),
                     (hipR[0] - 1, hipR[1] - 5), (hipL[0] + 1, hipL[1] - 5)]
            poly2(d, plate, metal)
            d.line([((shL[0] + shR[0]) / 2, shL[1] + 2), ((hipL[0] + hipR[0]) / 2, hipL[1] - 6)],
                   fill=shade(metal, -0.3), width=1)
            d.line([(shL[0] + 2, shL[1] + 2), (hipL[0] + 2, hipL[1] - 6)],
                   fill=shade(metal, 0.3), width=1)
        # pauldrons
        for side in (-1, 1):
            sx, sy = rig.shoulder(side)
            rr = max(3, int(3.5 * s * rig.bulk))
            d.ellipse([sx - rr, sy - rr + 1, sx + rr, sy + rr + 1],
                      fill=shade(metal, 0.12 if side < 0 else -0.16))
            d.ellipse([sx - rr + 1, sy - rr + 1, sx + rr - 1, sy - 1],
                      fill=shade(metal, 0.3 if side < 0 else -0.05))
    elif opts.get("tabard"):
        acc = pal.get("accent", (150, 50, 45, 255))
        if rig.profile:
            d.polygon([(rig.cx - 2, rig.sh_y + 3 + rig.body_bob + rig.crouch),
                       (rig.cx + 2, rig.sh_y + 3 + rig.body_bob + rig.crouch),
                       (rig.cx + 3, rig.feet_y - 8), (rig.cx - 3, rig.feet_y - 8)], fill=acc)
        else:
            w = rig.hip_half - 1
            mid_s = ((rig.shoulder(-1)[0] + rig.shoulder(1)[0]) / 2, rig.sh_y + rig.body_bob + rig.crouch)
            mid_h = ((rig.hip(-1)[0] + rig.hip(1)[0]) / 2, rig.hip_y + rig.body_bob + rig.crouch)
            poly2(d, [(mid_s[0] - w, mid_s[1]), (mid_s[0] + w, mid_s[1]),
                      (mid_h[0] + w, mid_h[1] + 6), (mid_h[0] - w, mid_h[1] + 6)], acc)
            d.line([mid_s, (mid_h[0], mid_h[1] + 6)], fill=shade(acc, -0.3), width=1)
    elif opts.get("robe"):
        pass  # skirt drawn after legs
    else:
        # belt
        if rig.profile:
            d.line([(rig.cx - 3, rig.hip_y - 5 + rig.body_bob + rig.crouch),
                    (rig.cx + 4, rig.hip_y - 5 + rig.body_bob + rig.crouch)],
                   fill=leather, width=3)
        else:
            d.line([(rig.hip(-1)[0], rig.hip(-1)[1] - 5), (rig.hip(1)[0], rig.hip(1)[1] - 5)],
                   fill=leather, width=3)

    # ---- near leg
    near_leg = -1 if not rig.profile else -1
    hip, knee, foot = rig.leg_pts(near_leg, phase)
    if opts.get("robe") and not rig.profile:
        # robe skirt: hide thighs, show shins
        hipL = rig.hip(-1); hipR = rig.hip(1)
        poly2(d, [(hipL[0] - 1, hipL[1] - 3), (hipR[0] + 1, hipR[1] - 3),
                  (hipR[0] + 4, rig.feet_y - 5), (hipL[0] - 4, rig.feet_y - 5)], cloth2)
        limb2(d, knee, foot, max(2, rig.leg_w - 1), shade(leather, -0.1))
        d.ellipse([foot[0] - 3, foot[1] - 2, foot[0] + 3, foot[1] + 2], fill=leather)
    else:
        limb2(d, hip, knee, rig.leg_w, pants)
        limb2(d, knee, foot, rig.leg_w - 1, pants)
        d.ellipse([foot[0] - 3, foot[1] - 2, foot[0] + 3, foot[1] + 2], fill=shade(leather, 0.1))

    # ---- head
    draw_head(d, rig, pal, opts.get("head", "plain"))

    # ---- near arm + weapon
    weapon = opts.get("weapon")
    wa = rig.weapon_angle
    if wa is None:
        wa = math.radians(80 if not rig.profile else 85)
    sh, el, hd = rig.arm_pts(rig.weapon_side, rig.arm_a[1])
    sleeve = metal if opts.get("plate") else cloth
    limb2(d, sh, el, rig.arm_w, sleeve)
    limb2(d, el, hd, rig.arm_w - 1, shade(sleeve, -0.14))
    if opts.get("claw_front"):
        for i in range(3):
            d.line([hd, (hd[0] + 6, hd[1] + 1 + i * 2 - 2)], fill=(246, 242, 232, 255), width=2)
    elif weapon:
        draw_weapon(d, hd, wa, pal, weapon, s=s, glow=opts.get("glow"))

    # cast glow in off hand
    if opts.get("cast") and opts.get("glow"):
        _, _, off = rig.arm_pts(-rig.weapon_side, rig.arm_a[0])
        gr = 3 + int(opts.get("glow_r", 0))
        circle_noline(d, off, gr, opts["glow"])
        dot(d, off, max(1, gr - 2), shade(opts["glow"], 0.7))


# ---------------------------------------------------------------- anim frames
def aim_angle(facing):
    if facing == 0:
        return math.pi / 2
    if facing == 1:
        return -math.pi / 2
    return math.pi


def frame_for(pal, opts, facing, anim, i, n):
    flip = False
    if facing == 3:          # row 3 = right = mirrored left-facing geometry
        facing = 2
        flip = True
    rig = Rig(facing=facing, scale=opts.get("scale", 1.0), bulk=opts.get("bulk", 1.0))
    opts = dict(opts)
    weapon = opts.get("weapon")
    ranged = weapon in ("bow", "crossbow")

    if anim == "idle":
        t = i / max(n, 1)
        rig.body_bob = int(round(math.sin(t * math.tau)))
        rig.arm_a = [math.sin(t * math.tau) * 0.12, -math.sin(t * math.tau) * 0.12]
        if weapon and not ranged:
            rig.weapon_angle = math.radians(84 + math.sin(t * math.tau) * 3) if not rig.profile \
                else math.radians(86 + math.sin(t * math.tau) * 3)
        elif ranged:
            rig.weapon_angle = aim_angle(facing) if facing != 0 else math.pi / 2 * 0 + math.pi / 2
            rig.weapon_angle = aim_angle(facing)
    elif anim == "walk":
        rig.leg_phase = i / n
        s = math.sin(i / n * math.tau)
        rig.arm_a = [s * 0.5, -s * 0.5] if not rig.profile else [s * 0.6, s * 0.6]
        rig.body_bob = int(round(abs(math.sin(i / n * math.tau * 2))))
        if weapon and not ranged:
            rig.weapon_angle = math.radians(84 + s * 6)
        elif ranged:
            rig.weapon_angle = aim_angle(facing)
    elif anim == "attack":
        opts["attack"] = True
        if ranged:
            # 0 nock, 1 draw, 2 loose, 3 recover — both hands toward aim on loose
            rig.arm_fwd = [0.45, 0.3, 1.0, 0.55][i]
            rig.weapon_angle = aim_angle(facing)
            rig.lean = [0, -1, 1, 0][i] if facing != 2 else [0, 1, -1, 0][i]
        else:
            if facing == 2:   # profile: horizontal sweep behind -> front
                seq = [-0.4, 1.1, 2.9, 1.5]
            else:             # down/up: overhead diagonal sweep
                seq = [-0.9, 0.5, 2.1, 1.5]
            rig.weapon_angle = seq[i]
            # arm follows weapon on the weapon side
            rig.arm_a = [0.0, [ -0.9, 0.4, 1.2, 0.2 ][i]] if facing != 2 else \
                        [0.0, [ -0.5, 0.6, 1.6, 0.2 ][i]]
            if i <= 1:
                rig.lean = -2 if facing != 2 else 1
            else:
                rig.lean = 2 if facing != 2 else -1
            rig.body_bob = 1 if i == 2 else 0
            if i == 2:
                rig.leg_phase = 0.12
    elif anim == "cast":
        opts["cast"] = True
        rig.arm_fwd = [0.3, 0.7, 1.0, 0.6][i]
        aa = aim_angle(facing)
        if weapon in ("staff", "wand", "talisman"):
            base = aa
            rig.weapon_angle = base + [ -0.9, -0.4, 0.0, 0.15 ][i]
        rig.lean = [0, 0, 1, 0][i] if facing != 2 else [0, 0, -1, 0][i]
        if opts.get("glow"):
            opts["glow_r"] = [1, 2, 3, 1][i]
    elif anim == "death":
        t = i / max(n - 1, 1)
        rig.dead_t = t
        rig.crouch = int(t * 14)
        rig.lean = int(-5 * t) if facing != 2 else int(4 * t)
        rig.arm_a = [-1.2 * t, -0.8 * t] if facing != 2 else [-1.0 * t, -1.4 * t]
        rig.arm_fwd = 0.25 * (1 - t)
        if weapon:
            rig.weapon_angle = math.radians(-60 - 80 * t if facing != 2 else 230 + 70 * t)
        else:
            rig.arm_fwd = 0.0
            rig.arm_a = [-1.4 * t, -1.1 * t]

    body = new_frame()
    d = ImageDraw.Draw(body)
    draw_body(d, rig, pal, opts)
    body = with_outline(body)

    if flip:
        body = body.transpose(Image.FLIP_LEFT_RIGHT)
    return body


# ---------------------------------------------------------------- palettes
CLASSES = {
    "warrior": dict(
        cloth=(72, 84, 102, 255), cloth2=(58, 68, 84, 255), metal=(148, 158, 172, 255),
        leather=(86, 62, 44, 255), skin=(206, 168, 138, 255), hair=(52, 40, 32, 255),
        accent=(168, 62, 48, 255), wood=(94, 70, 46, 255),
        opts=dict(head="helm", weapon="mace", plate=True, gloves=True)),
    "ranger": dict(
        cloth=(56, 84, 58, 255), cloth2=(44, 66, 46, 255), metal=(130, 138, 128, 255),
        leather=(96, 74, 48, 255), skin=(214, 176, 144, 255), hair=(116, 84, 48, 255),
        accent=(196, 168, 96, 255), wood=(110, 82, 50, 255),
        opts=dict(head="hood", weapon="bow")),
    "huntress": dict(
        cloth=(46, 92, 96, 255), cloth2=(36, 72, 78, 255), metal=(142, 150, 146, 255),
        leather=(104, 78, 52, 255), skin=(198, 156, 122, 255), hair=(36, 30, 28, 255),
        accent=(214, 148, 74, 255), wood=(104, 78, 48, 255),
        opts=dict(head="circlet", weapon="spear", gloves=True)),
    "sorceress": dict(
        cloth=(52, 62, 128, 255), cloth2=(40, 48, 104, 255), metal=(198, 204, 224, 255),
        leather=(70, 66, 96, 255), skin=(222, 190, 162, 255), hair=(224, 226, 232, 255),
        accent=(120, 180, 255, 255), wood=(88, 74, 120, 255),
        opts=dict(head="circlet", weapon="staff", robe=True, glow=(120, 190, 255, 255))),
    "mercenary": dict(
        cloth=(94, 60, 48, 255), cloth2=(74, 48, 40, 255), metal=(160, 148, 120, 255),
        leather=(112, 78, 50, 255), skin=(200, 160, 128, 255), hair=(46, 36, 30, 255),
        accent=(214, 176, 96, 255), wood=(96, 72, 48, 255),
        opts=dict(head="hood", weapon="crossbow", gloves=True)),
    "monk": dict(
        cloth=(178, 122, 52, 255), cloth2=(146, 98, 42, 255), metal=(210, 200, 170, 255),
        leather=(128, 92, 56, 255), skin=(216, 178, 142, 255), hair=(30, 26, 24, 255),
        accent=(232, 214, 150, 255), wood=(116, 86, 52, 255),
        opts=dict(head="bare", weapon="quarterstaff")),
    "druid": dict(
        cloth=(78, 94, 58, 255), cloth2=(60, 74, 46, 255), metal=(146, 138, 108, 255),
        leather=(94, 74, 48, 255), skin=(204, 166, 132, 255), hair=(98, 78, 54, 255),
        accent=(168, 196, 120, 255), wood=(104, 82, 52, 255),
        opts=dict(head="antler", weapon="talisman", tabard=True)),
    "witch": dict(
        cloth=(74, 46, 96, 255), cloth2=(58, 36, 76, 255), metal=(170, 150, 200, 255),
        leather=(64, 48, 74, 255), skin=(216, 186, 164, 255), hair=(40, 30, 44, 255),
        accent=(150, 90, 220, 255), wood=(84, 64, 96, 255),
        opts=dict(head="hat", weapon="wand", robe=True, glow=(170, 90, 240, 255))),
    "duelist": dict(
        cloth=(138, 46, 52, 255), cloth2=(108, 38, 44, 255), metal=(172, 176, 186, 255),
        leather=(92, 62, 44, 255), skin=(210, 172, 140, 255), hair=(36, 30, 28, 255),
        accent=(226, 214, 170, 255), wood=(100, 76, 50, 255),
        opts=dict(head="circlet", weapon="sword", gloves=True)),
    "shadow": dict(
        cloth=(52, 44, 66, 255), cloth2=(40, 34, 52, 255), metal=(130, 128, 150, 255),
        leather=(60, 50, 70, 255), skin=(196, 166, 146, 255), hair=(26, 22, 30, 255),
        accent=(96, 210, 170, 255), wood=(78, 66, 90, 255),
        opts=dict(head="mask", weapon="dagger", claw_front=True)),
}


def sheet(pal, opts, name, subdir="entities"):
    rows = []
    for facing in range(DIRS):
        cols = []
        for anim, n in ANIMS:
            for i in range(n):
                cols.append(frame_for(pal, opts, facing, anim, i, n))
        w = FRAME * len(cols)
        row = Image.new("RGBA", (w, FRAME), (0, 0, 0, 0))
        x = 0
        for c in cols:
            row.paste(c, (x, 0), c)
            x += FRAME
        rows.append(row)
    total_w = max(r.width for r in rows)
    out = Image.new("RGBA", (total_w, FRAME * len(rows)), (0, 0, 0, 0))
    for y, r in enumerate(rows):
        out.paste(r, (0, y * FRAME))
    path = os.path.join(OUT, subdir, f"{name}.png")
    out.save(path)
    print("wrote", path, out.size)
    return path


def gen_players():
    for name, spec in CLASSES.items():
        pal = {k: v for k, v in spec.items() if k != "opts"}
        opts = dict(spec["opts"])
        sheet(pal, opts, name)


# ---------------------------------------------------------------- monsters
MONSTERS = {
    "rotting_dead": dict(
        pal=dict(cloth=(72, 80, 62, 255), cloth2=(58, 64, 50, 255), metal=(96, 100, 92, 255),
                 leather=(78, 70, 54, 255), skin=(146, 158, 122, 255), hair=(60, 66, 48, 255),
                 accent=(110, 130, 90, 255)),
        opts=dict(head="bone", bulk=1.15, weapon=None)),
    "bone_archer": dict(
        pal=dict(cloth=(96, 84, 64, 255), cloth2=(78, 68, 52, 255), metal=(140, 134, 118, 255),
                 leather=(92, 76, 54, 255), skin=(224, 218, 198, 255), hair=(180, 174, 156, 255),
                 accent=(168, 60, 50, 255), wood=(108, 84, 56, 255)),
        opts=dict(head="bone", weapon="bow")),
    "flesh_hound": dict(
        pal=dict(cloth=(120, 40, 40, 255), cloth2=(96, 32, 34, 255), metal=(180, 170, 160, 255),
                 leather=(140, 54, 48, 255), skin=(168, 66, 58, 255), hair=(96, 30, 30, 255),
                 accent=(240, 220, 200, 255)),
        opts=dict(head="beast", bulk=1.1, claw_front=True, claw_back=True)),
    "void_reaver": dict(
        pal=dict(cloth=(46, 34, 66, 255), cloth2=(36, 26, 52, 255), metal=(150, 120, 220, 255),
                 leather=(52, 40, 72, 255), skin=(84, 62, 120, 255), hair=(30, 22, 46, 255),
                 accent=(190, 120, 255, 255)),
        opts=dict(head="mask", weapon="claw", claw_front=True)),
    "corpse_brute": dict(
        pal=dict(cloth=(66, 62, 56, 255), cloth2=(52, 48, 44, 255), metal=(110, 106, 98, 255),
                 leather=(74, 66, 56, 255), skin=(138, 146, 118, 255), hair=(54, 58, 44, 255),
                 accent=(160, 60, 54, 255)),
        opts=dict(head="bone", bulk=1.5, weapon=None)),
    "grave_tyrant": dict(
        pal=dict(cloth=(40, 34, 44, 255), cloth2=(30, 26, 34, 255), metal=(196, 176, 108, 255),
                 leather=(56, 46, 50, 255), skin=(120, 128, 104, 255), hair=(40, 36, 34, 255),
                 accent=(176, 44, 40, 255), wood=(74, 60, 48, 255)),
        opts=dict(head="bone", bulk=1.6, weapon="mace", plate=True)),
}


def gen_monsters():
    for name, spec in MONSTERS.items():
        opts = dict(spec["opts"])
        scale = opts.pop("scale", 1.0)
        if opts.get("bulk", 1.0) >= 1.5:
            scale = 1.25
        opts["scale"] = scale
        sheet(spec["pal"], opts, name)


# ---------------------------------------------------------------- tiles
def gen_tiles():
    rnd = random.Random(7)
    out_dir = os.path.join(OUT, "tiles")
    os.makedirs(out_dir, exist_ok=True)

    def noise_tile(base, variance, cracks=0, blood=0, moss=0):
        img = Image.new("RGBA", (16, 16), base)
        px = img.load()
        for y in range(16):
            for x in range(16):
                n = rnd.randint(-variance, variance)
                px[x, y] = shade(base[:3], n / 100.0)
        d = ImageDraw.Draw(img)
        # slab seams
        d.line([0, 0, 15, 0], fill=shade(base[:3], -0.28))
        d.line([0, 0, 0, 15], fill=shade(base[:3], -0.22))
        if rnd.random() < 0.5:
            d.line([8, 0, 8, 15], fill=shade(base[:3], -0.18))
        for _ in range(cracks):
            x0, y0 = rnd.randint(0, 15), rnd.randint(0, 15)
            x1, y1 = x0 + rnd.randint(-5, 5), y0 + rnd.randint(-5, 5)
            d.line([x0, y0, x1, y1], fill=shade(base[:3], -0.4))
        for _ in range(moss):
            x, y = rnd.randint(0, 15), rnd.randint(0, 15)
            d.ellipse([x - 1, y - 1, x + 2, y + 2], fill=(58, 84, 48, 200))
        for _ in range(blood):
            x, y = rnd.randint(1, 14), rnd.randint(1, 14)
            r = rnd.randint(1, 3)
            d.ellipse([x - r, y - r, x + r, y + r], fill=(96, 14, 16, 220))
        return img

    floors = [
        noise_tile((74, 72, 78, 255), 14, cracks=1),
        noise_tile((66, 64, 70, 255), 12, cracks=2),
        noise_tile((80, 76, 80, 255), 10, cracks=0, moss=2),
        noise_tile((70, 62, 64, 255), 12, cracks=1, blood=2),
        noise_tile((58, 56, 62, 255), 10, cracks=3),
        noise_tile((76, 70, 66, 255), 12, cracks=1, blood=1),
    ]
    for i, t in enumerate(floors):
        t.save(os.path.join(out_dir, f"floor_{i}.png"))

    # wall face + top (drawn 16x32: top lip + face)
    def wall_tile(base, top=True):
        img = Image.new("RGBA", (16, 16), base)
        px = img.load()
        for y in range(16):
            for x in range(16):
                n = rnd.randint(-10, 10)
                px[x, y] = shade(base[:3], n / 100.0)
        d = ImageDraw.Draw(img)
        if top:
            d.rectangle([0, 0, 15, 4], fill=shade(base[:3], 0.18))
            d.line([0, 4, 15, 4], fill=shade(base[:3], -0.3))
        d.line([0, 0, 0, 15], fill=shade(base[:3], -0.25))
        if rnd.random() < 0.6:
            d.line([8, 5, 8, 15], fill=shade(base[:3], -0.2))
        return img

    wall_tile((52, 50, 58, 255)).save(os.path.join(out_dir, "wall.png"))
    wall_tile((46, 44, 52, 255), top=False).save(os.path.join(out_dir, "wall_dark.png"))

    # pillar 24x48
    pil = Image.new("RGBA", (24, 48), (0, 0, 0, 0))
    d = ImageDraw.Draw(pil)
    base = (86, 82, 90, 255)
    d.rectangle([4, 6, 19, 44], fill=outline_of(base))
    d.rectangle([5, 7, 18, 43], fill=base)
    d.line([8, 7, 8, 43], fill=shade(base, 0.25), width=2)
    d.line([15, 7, 15, 43], fill=shade(base, -0.3), width=2)
    d.rectangle([2, 0, 21, 6], fill=outline_of(base))
    d.rectangle([3, 1, 20, 5], fill=shade(base, 0.1))
    d.rectangle([1, 42, 22, 47], fill=outline_of(base))
    d.rectangle([2, 43, 21, 46], fill=shade(base, -0.1))
    # cracks
    d.line([10, 12, 13, 22], fill=shade(base, -0.4), width=1)
    d.line([13, 22, 11, 32], fill=shade(base, -0.4), width=1)
    pil.save(os.path.join(out_dir, "pillar.png"))

    # brazier 16x20 (flame animated separately)
    bz = Image.new("RGBA", (16, 22), (0, 0, 0, 0))
    d = ImageDraw.Draw(bz)
    iron = (70, 66, 72, 255)
    d.polygon([(3, 8), (12, 8), (10, 16), (5, 16)], fill=outline_of(iron))
    d.polygon([(4, 9), (11, 9), (9, 15), (6, 15)], fill=iron)
    d.line([7, 16, 7, 21], fill=iron, width=2)
    d.line([9, 16, 9, 21], fill=iron, width=2)
    d.line([4, 21, 11, 21], fill=iron, width=2)
    d.ellipse([3, 4, 12, 11], fill=(40, 36, 40, 255))
    bz.save(os.path.join(out_dir, "brazier.png"))

    # bones prop
    for i in range(2):
        bb = Image.new("RGBA", (16, 12), (0, 0, 0, 0))
        d = ImageDraw.Draw(bb)
        bone = (216, 210, 190, 255)
        rnd2 = random.Random(40 + i)
        for _ in range(4):
            x0, y0 = rnd2.randint(1, 14), rnd2.randint(1, 10)
            ln = rnd2.randint(4, 8)
            ang = rnd2.uniform(0, math.tau)
            d.line([x0, y0, x0 + math.cos(ang) * ln, y0 + math.sin(ang) * ln],
                   fill=shade(bone, -0.3), width=3)
            d.line([x0, y0, x0 + math.cos(ang) * ln, y0 + math.sin(ang) * ln], fill=bone, width=2)
        bb.save(os.path.join(out_dir, f"bones_{i}.png"))

    # crate / urn
    cr = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    d = ImageDraw.Draw(cr)
    wood = (96, 74, 48, 255)
    d.rectangle([1, 3, 14, 14], fill=outline_of(wood))
    d.rectangle([2, 4, 13, 13], fill=wood)
    d.line([2, 4, 13, 13], fill=shade(wood, -0.3), width=1)
    d.line([13, 4, 2, 13], fill=shade(wood, -0.3), width=1)
    d.rectangle([1, 3, 14, 5], fill=shade(wood, 0.2))
    cr.save(os.path.join(out_dir, "crate.png"))


# ---------------------------------------------------------------- gore
def gen_gore():
    out_dir = os.path.join(OUT, "gore")
    os.makedirs(out_dir, exist_ok=True)
    rnd = random.Random(99)

    def splat(size, blobs, color, dark):
        img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        c = size // 2
        for _ in range(blobs):
            r = rnd.randint(size // 8, size // 3)
            x = c + rnd.randint(-size // 4, size // 4)
            y = c + rnd.randint(-size // 4, size // 4)
            d.ellipse([x - r, y - r, x + r, y + r], fill=color)
        # droplets
        for _ in range(blobs * 2):
            r = rnd.randint(1, 2)
            x, y = rnd.randint(0, size - 1), rnd.randint(0, size - 1)
            d.ellipse([x - r, y - r, x + r, y + r], fill=color)
        # dark center
        d.ellipse([c - size // 6, c - size // 6, c + size // 6, c + size // 6], fill=dark)
        return img

    blood = (128, 16, 18, 235)
    blood_dark = (74, 8, 12, 240)
    for i in range(6):
        splat(rnd.choice([24, 32, 40]), rnd.randint(3, 6), blood, blood_dark).save(
            os.path.join(out_dir, f"splat_{i}.png"))

    # pooling blood (larger, darker)
    pool = Image.new("RGBA", (48, 40), (0, 0, 0, 0))
    d = ImageDraw.Draw(pool)
    for _ in range(6):
        r = rnd.randint(8, 17)
        x, y = 24 + rnd.randint(-8, 8), 20 + rnd.randint(-6, 6)
        d.ellipse([x - r, y - r, x + r, y + r], fill=(96, 10, 14, 230))
    d.ellipse([14, 10, 34, 30], fill=(64, 6, 10, 240))
    pool.save(os.path.join(out_dir, "pool.png"))

    # gibs: arm, leg, chunk, head
    def gib(kind, color):
        img = Image.new("RGBA", (12, 12), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        if kind == "arm":
            limb(d, (2, 6), (10, 4), 3, color)
            d.ellipse([8, 2, 12, 6], fill=shade(color, -0.2))
        elif kind == "leg":
            limb(d, (2, 4), (9, 9), 3, color)
            d.ellipse([8, 7, 12, 11], fill=(60, 46, 36, 255))
        elif kind == "chunk":
            d.polygon([(2, 5), (6, 2), (10, 6), (7, 10), (3, 9)], fill=outline_of(color))
            d.polygon([(3, 5), (6, 3), (9, 6), (7, 9), (4, 8)], fill=color)
            d.line([5, 5, 8, 7], fill=blood_dark, width=1)
        else:  # head
            circle(d, (6, 6), 4, (206, 170, 140, 255))
            d.ellipse([3, 4, 5, 6], fill=(30, 20, 20, 255))
            d.line([4, 9, 8, 9], fill=blood_dark, width=1)
        return img

    for kind, col in [("arm", (150, 150, 130, 255)), ("leg", (140, 140, 124, 255)),
                      ("chunk", (170, 60, 56, 255)), ("head", None)]:
        g = gib(kind, col or (160, 60, 56, 255))
        g.save(os.path.join(out_dir, f"gib_{kind}.png"))

    # blood drop particle (4px)
    drop = Image.new("RGBA", (6, 6), (0, 0, 0, 0))
    d = ImageDraw.Draw(drop)
    d.ellipse([1, 1, 4, 4], fill=(150, 18, 20, 255))
    d.point((2, 1), fill=(200, 60, 56, 255))
    drop.save(os.path.join(out_dir, "drop.png"))


# ---------------------------------------------------------------- effects
def gen_effects():
    out_dir = os.path.join(OUT, "effects")
    os.makedirs(out_dir, exist_ok=True)

    # melee slash arcs (4 frames), 48x48, aim right
    for i in range(4):
        img = Image.new("RGBA", (48, 48), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        t = i / 3
        r0, r1 = 14 + t * 4, 20 + t * 4
        spread = 100 - t * 30
        alpha = int(230 * (1 - abs(t - 0.5) * 0.8))
        col = (255, 246, 224, alpha)
        for rr, w, c in ((r1, 3, col), (r0, 2, (255, 230, 170, alpha // 2))):
            box = [24 - rr, 24 - rr, 24 + rr, 24 + rr]
            d.arc(box, start=-spread / 2 + 90, end=spread / 2 + 90, fill=c, width=w)
        img.save(os.path.join(out_dir, f"slash_{i}.png"))

    # impact star
    for i in range(3):
        img = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        s = 6 + i * 5
        a = 255 - i * 60
        for ang in range(0, 360, 45):
            r = math.radians(ang)
            d.line([16, 16, 16 + math.cos(r) * s, 16 + math.sin(r) * s],
                   fill=(255, 240, 200, a), width=2)
        d.ellipse([16 - s // 3, 16 - s // 3, 16 + s // 3, 16 + s // 3],
                  fill=(255, 255, 240, a))
        img.save(os.path.join(out_dir, f"impact_{i}.png"))

    # fireball (3 frames) 16x16
    for i in range(3):
        img = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        r = 5 + i
        d.ellipse([8 - r, 8 - r, 8 + r, 8 + r], fill=(220, 96, 24, 255))
        d.ellipse([8 - r + 1, 8 - r + 1, 8 + r - 2, 8 + r - 2], fill=(255, 176, 52, 255))
        d.ellipse([8 - r // 2, 8 - r // 2, 8 + r // 2, 8 + r // 2], fill=(255, 240, 170, 255))
        # tail
        d.ellipse([1, 6, 7, 10], fill=(255, 140, 40, 200))
        img.save(os.path.join(out_dir, f"fireball_{i}.png"))

    # ice shard
    img = Image.new("RGBA", (14, 14), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.polygon([(1, 7), (10, 3), (13, 7), (10, 11)], fill=(150, 220, 255, 255))
    d.polygon([(3, 7), (10, 5), (11, 7), (10, 9)], fill=(225, 245, 255, 255))
    img.save(os.path.join(out_dir, "ice_shard.png"))

    # arrow
    img = Image.new("RGBA", (16, 8), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.line([2, 4, 13, 4], fill=(140, 110, 70, 255), width=2)
    d.polygon([(12, 2), (15, 4), (12, 6)], fill=(210, 210, 220, 255))
    d.line([2, 4, 4, 2], fill=(230, 230, 235, 255), width=1)
    d.line([2, 4, 4, 6], fill=(230, 230, 235, 255), width=1)
    img.save(os.path.join(out_dir, "arrow.png"))

    # explosion frames (6) 48x48
    for i in range(6):
        img = Image.new("RGBA", (48, 48), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        t = i / 5
        r = 4 + t * 18
        a = int(255 * (1 - t))
        if t < 0.5:
            d.ellipse([24 - r, 24 - r, 24 + r, 24 + r], fill=(255, 200, 90, a))
            d.ellipse([24 - r * 0.6, 24 - r * 0.6, 24 + r * 0.6, 24 + r * 0.6],
                      fill=(255, 245, 210, a))
        else:
            d.ellipse([24 - r, 24 - r, 24 + r, 24 + r], outline=(250, 140, 50, a), width=4)
            d.ellipse([24 - r * 0.7, 24 - r * 0.7, 24 + r * 0.7, 24 + r * 0.7],
                      outline=(120, 110, 105, a), width=3)
        for ang in range(0, 360, 40):
            rr = math.radians(ang + i * 10)
            px = 24 + math.cos(rr) * (r + 4)
            py = 24 + math.sin(rr) * (r + 4)
            d.ellipse([px - 2, py - 2, px + 2, py + 2], fill=(90, 84, 80, a))
        img.save(os.path.join(out_dir, f"explosion_{i}.png"))

    # nova ring (ice/lightning) 4 frames
    for i in range(4):
        img = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        r = 8 + i * 12
        a = 240 - i * 50
        d.ellipse([32 - r, 32 - r, 32 + r, 32 + r], outline=(170, 230, 255, a), width=3)
        d.ellipse([32 - r + 3, 32 - r + 3, 32 + r - 3, 32 + r - 3],
                  outline=(240, 250, 255, a // 2), width=1)
        img.save(os.path.join(out_dir, f"nova_{i}.png"))

    # lightning bolt (4 frames) 24x48
    rnd = random.Random(3)
    for i in range(4):
        img = Image.new("RGBA", (24, 48), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        pts = [(12, 0)]
        x = 12
        for y in range(6, 48, 6):
            x = max(3, min(21, x + rnd.randint(-7, 7)))
            pts.append((x, y))
        d.line(pts, fill=(255, 255, 255, 255), width=3)
        d.line(pts, fill=(140, 200, 255, 255), width=1)
        img.save(os.path.join(out_dir, f"bolt_{i}.png"))

    # ground shockwave (earthquake) 4 frames, ellipse ring
    for i in range(4):
        img = Image.new("RGBA", (64, 40), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        t = i / 3
        rx, ry = 10 + t * 22, 5 + t * 11
        a = 230 - i * 50
        d.ellipse([32 - rx, 20 - ry, 32 + rx, 20 + ry], outline=(210, 190, 150, a), width=3)
        d.ellipse([32 - rx + 4, 20 - ry + 2, 32 + rx - 4, 20 + ry - 2],
                  outline=(150, 130, 100, a // 2), width=1)
        img.save(os.path.join(out_dir, f"shock_{i}.png"))

    # blood spray burst (5 frames)
    rnd = random.Random(11)
    for i in range(5):
        img = Image.new("RGBA", (48, 48), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        t = i / 4
        n = 14
        for k in range(n):
            ang = (k / n) * math.tau + rnd.uniform(-0.2, 0.2)
            dist = 4 + t * 18 + rnd.uniform(-2, 2)
            x = 24 + math.cos(ang) * dist
            y = 24 + math.sin(ang) * dist
            r = max(1, int(3 * (1 - t)))
            a = int(255 * (1 - t * 0.8))
            d.ellipse([x - r, y - r, x + r, y + r], fill=(150, 16, 20, a))
        img.save(os.path.join(out_dir, f"spray_{i}.png"))

    # level-up halo
    for i in range(4):
        img = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        t = i / 3
        r = 10 + t * 22
        a = int(220 * (1 - t * 0.7))
        d.ellipse([32 - r, 44 - r, 32 + r, 44 + r], outline=(255, 214, 120, a), width=3)
        for k in range(8):
            ang = k / 8 * math.tau
            x = 32 + math.cos(ang) * r
            y = 44 + math.sin(ang) * r * 0.6
            d.ellipse([x - 1, y - 1, x + 1, y + 1], fill=(255, 235, 170, a))
        img.save(os.path.join(out_dir, f"halo_{i}.png"))

    # orb pickups 12x12: xp gold, life red, mana blue, point purple
    orbs = {"orb_xp": (255, 204, 74), "orb_life": (226, 60, 56),
            "orb_mana": (86, 148, 255), "orb_point": (196, 120, 255)}
    for name, col in orbs.items():
        img = Image.new("RGBA", (12, 12), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        d.ellipse([1, 1, 10, 10], fill=shade(col, -0.2))
        d.ellipse([2, 2, 9, 9], fill=col + (255,))
        d.ellipse([4, 3, 7, 6], fill=shade(col, 0.6))
        img.save(os.path.join(out_dir, f"{name}.png"))


# ---------------------------------------------------------------- UI art
def gen_ui():
    out_dir = os.path.join(OUT, "ui")
    os.makedirs(out_dir, exist_ok=True)

    # skill slot frame 72x72: dark iron with gold bevel
    def slot(size=72, rarity=(146, 124, 74)):
        img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        d.rounded_rectangle([0, 0, size - 1, size - 1], radius=8, fill=(22, 20, 24, 255))
        d.rounded_rectangle([1, 1, size - 2, size - 2], radius=8, outline=rarity, width=2)
        d.rounded_rectangle([4, 4, size - 5, size - 5], radius=6,
                            outline=shade(rarity, -0.4), width=1)
        # inner shadow
        d.line([8, 8, size - 9, 8], fill=(255, 255, 255, 26), width=1)
        return img

    slot().save(os.path.join(out_dir, "slot.png"))
    slot(rarity=(190, 168, 96)).save(os.path.join(out_dir, "slot_active.png"))
    slot(56, rarity=(120, 104, 70)).save(os.path.join(out_dir, "slot_small.png"))

    # panel background: dark stone with border
    def panel(w, h, border=(120, 104, 72)):
        img = Image.new("RGBA", (w, h), (16, 14, 18, 252))
        d = ImageDraw.Draw(img)
        d.rectangle([0, 0, w - 1, h - 1], outline=border, width=2)
        d.rectangle([3, 3, w - 4, h - 4], outline=shade(border, -0.45), width=1)
        # corner ornaments
        for (cx, cy) in ((6, 6), (w - 7, 6), (6, h - 7), (w - 7, h - 7)):
            d.rectangle([cx - 3, cy - 3, cx + 3, cy + 3], outline=border, width=1)
            d.point((cx, cy), fill=border)
        # subtle noise
        rnd = random.Random(w * 31 + h)
        px = img.load()
        for _ in range(w * h // 18):
            x, y = rnd.randint(2, w - 3), rnd.randint(2, h - 3)
            r, g, b, a = px[x, y]
            n = rnd.randint(-6, 6)
            px[x, y] = (max(0, min(255, r + n)), max(0, min(255, g + n)), max(0, min(255, b + n)), a)
        return img

    panel(420, 260).save(os.path.join(out_dir, "panel.png"))
    panel(680, 560).save(os.path.join(out_dir, "panel_big.png"))
    panel(1240, 90, border=(96, 84, 60)).save(os.path.join(out_dir, "panel_bar.png"))

    # globe frame: ornate ring 128x128 (fill drawn in-engine)
    def globe_frame():
        size = 128
        img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        c = size // 2
        r = 56
        # outer iron ring
        d.ellipse([c - r - 6, c - r - 6, c + r + 6, c + r + 6], fill=(28, 24, 28, 255))
        d.ellipse([c - r - 6, c - r - 6, c + r + 6, c + r + 6], outline=(96, 82, 58, 255), width=3)
        d.ellipse([c - r - 2, c - r - 2, c + r + 2, c + r + 2], outline=(58, 50, 42, 255), width=2)
        # inner lip (transparent center)
        d.ellipse([c - r, c - r, c + r, c + r], fill=(0, 0, 0, 0))
        d.ellipse([c - r, c - r, c + r, c + r], outline=(140, 122, 84, 255), width=2)
        # rivets
        for k in range(8):
            ang = k / 8 * math.tau
            x = c + math.cos(ang) * (r + 4)
            y = c + math.sin(ang) * (r + 4)
            d.ellipse([x - 2, y - 2, x + 2, y + 2], fill=(176, 156, 108, 255))
        # skull ornament top
        d.ellipse([c - 7, c - r - 12, c + 7, c - r + 2], fill=(206, 198, 176, 255))
        d.rectangle([c - 4, c - r - 4, c - 2, c - r - 1], fill=(20, 16, 16, 255))
        d.rectangle([c + 2, c - r - 4, c + 4, c - r - 1], fill=(20, 16, 16, 255))
        d.line([c - 3, c - r, c + 3, c - r], fill=(60, 52, 48, 255), width=1)
        return img

    globe_frame().save(os.path.join(out_dir, "globe_frame.png"))

    # flask 48x64
    fl = Image.new("RGBA", (36, 52), (0, 0, 0, 0))
    d = ImageDraw.Draw(fl)
    glass = (74, 96, 120, 255)
    d.rectangle([14, 4, 21, 12], fill=(64, 50, 38, 255))  # cork
    d.rectangle([13, 12, 22, 16], fill=(90, 74, 56, 255))  # neck band
    d.polygon([(10, 16), (25, 16), (31, 34), (28, 47), (7, 47), (4, 34)],
              fill=outline_of(glass))
    d.polygon([(11, 17), (24, 17), (30, 34), (27, 46), (8, 46), (5, 34)], fill=glass)
    # liquid
    d.polygon([(8, 30), (27, 30), (26, 45), (9, 45)], fill=(190, 36, 40, 255))
    d.ellipse([10, 32, 16, 37], fill=(240, 110, 100, 200))
    d.line([13, 20, 13, 30], fill=(200, 220, 240, 160), width=1)
    fl.save(os.path.join(out_dir, "flask.png"))

    # button base 240x64
    def button(w=260, h=64, border=(150, 128, 78)):
        img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        d.rounded_rectangle([0, 0, w - 1, h - 1], radius=6, fill=(24, 20, 26, 255))
        d.rounded_rectangle([0, 0, w - 1, h - 1], radius=6, outline=border, width=2)
        d.line([4, 4, w - 5, 4], fill=(255, 255, 255, 30), width=1)
        d.line([4, h - 5, w - 5, h - 5], fill=(0, 0, 0, 90), width=1)
        # side notches
        for x in (10, w - 11):
            d.rectangle([x, h // 2 - 6, x + 2, h // 2 + 6], fill=border)
        return img

    button().save(os.path.join(out_dir, "button.png"))
    button(border=(196, 172, 104)).save(os.path.join(out_dir, "button_hover.png"))

    # minimap? skip. XP bar frame 512x18
    xb = Image.new("RGBA", (512, 16), (0, 0, 0, 0))
    d = ImageDraw.Draw(xb)
    d.rounded_rectangle([0, 0, 511, 15], radius=4, fill=(14, 12, 16, 235))
    d.rounded_rectangle([0, 0, 511, 15], radius=4, outline=(120, 104, 72, 255), width=1)
    xb.save(os.path.join(out_dir, "xp_frame.png"))

    # joystick base (semi transparent ring)
    js = Image.new("RGBA", (160, 160), (0, 0, 0, 0))
    d = ImageDraw.Draw(js)
    d.ellipse([4, 4, 155, 155], fill=(30, 28, 34, 90))
    d.ellipse([4, 4, 155, 155], outline=(190, 176, 140, 110), width=3)
    d.ellipse([40, 40, 119, 119], outline=(190, 176, 140, 60), width=2)
    js.save(os.path.join(out_dir, "joy_base.png"))
    knob = Image.new("RGBA", (72, 72), (0, 0, 0, 0))
    d = ImageDraw.Draw(knob)
    d.ellipse([2, 2, 69, 69], fill=(44, 40, 50, 230))
    d.ellipse([2, 2, 69, 69], outline=(210, 196, 156, 220), width=3)
    d.ellipse([14, 14, 57, 57], fill=(58, 54, 66, 230))
    d.ellipse([20, 18, 40, 34], fill=(90, 86, 100, 160))
    knob.save(os.path.join(out_dir, "joy_knob.png"))

    # vignette 640x360 (radial dark edges) — used as fullscreen overlay
    vig = Image.new("RGBA", (320, 180), (0, 0, 0, 0))
    px = vig.load()
    for y in range(180):
        for x in range(320):
            dx = (x - 160) / 160
            dy = (y - 90) / 90
            dist = math.hypot(dx, dy)
            a = max(0.0, dist - 0.55) / 0.9
            px[x, y] = (6, 4, 8, int(min(1.0, a * 1.7) * 190))
    vig.save(os.path.join(out_dir, "vignette.png"))

    # damage number font is engine font; skip.

    # skill icons 40x40
    icons = {
        "basic": "sword", "slam": "slam", "quake": "quake", "leap": "leap",
        "lightning_arrow": "bolt", "poison_arrow": "drop_green", "escape_shot": "arrow_side",
        "puncture": "spear_tip", "twister": "swirl", "explosive_spear": "spear_fire",
        "spark": "spark", "ice_nova": "snow", "firewall": "flame",
        "grenade": "grenade", "flash": "flash", "gas": "gas",
        "falling_thunder": "thunder", "glacial": "ice_wave", "tempest_bell": "bell",
        "entangle": "vines", "furious_slam": "slam2", "volcano": "volcano",
        "contagion": "skull_green", "unearth": "bones", "skeleton": "skeleton",
        "bloodied_blade": "whirl", "charged_slash": "charge", "engage": "dash",
        "ethereal": "knives", "viper": "fang", "freezing_trap": "trap",
        "flask": "flask", "dodge": "dodge", "tree": "tree",
    }

    def icon(kind):
        img = Image.new("RGBA", (40, 40), (18, 16, 22, 255))
        d = ImageDraw.Draw(img)
        d.rectangle([0, 0, 39, 39], outline=(0, 0, 0, 0), width=0)
        gold = (226, 196, 116, 255)
        steel = (208, 214, 226, 255)
        red = (214, 58, 52, 255)
        blue = (96, 168, 255, 255)
        green = (110, 200, 96, 255)
        purple = (178, 110, 240, 255)
        orange = (255, 150, 52, 255)

        if kind in ("sword", "charge", "whirl", "dash"):
            d.line([8, 32, 30, 10], fill=steel, width=4)
            d.line([8, 32, 30, 10], fill=(255, 255, 255, 120), width=1)
            d.line([8, 26, 16, 34], fill=gold, width=3)
            d.point((31, 9), fill=(255, 255, 255, 255))
        elif kind in ("slam", "slam2", "quake", "thunder"):
            d.polygon([(20, 6), (30, 20), (24, 20), (28, 34), (12, 18), (18, 18), (14, 6)],
                      fill=orange if kind != "thunder" else blue)
            if kind == "quake":
                d.line([6, 34, 34, 34], fill=(210, 190, 150, 255), width=2)
                d.line([10, 30, 14, 34], fill=(210, 190, 150, 255), width=1)
                d.line([26, 30, 30, 34], fill=(210, 190, 150, 255), width=1)
        elif kind in ("bolt", "spark", "flash", "thunder"):
            d.line([22, 5, 14, 20, 22, 20, 16, 35], fill=blue, width=3)
            d.line([22, 5, 14, 20, 22, 20, 16, 35], fill=(255, 255, 255, 160), width=1)
        elif kind in ("drop_green", "gas", "skull_green", "vines", "fang"):
            col = green
            if kind == "fang":
                d.polygon([(10, 8), (16, 30), (20, 12)], fill=(235, 235, 220, 255))
                d.polygon([(22, 10), (26, 30), (32, 8)], fill=(235, 235, 220, 255))
            elif kind == "skull_green":
                d.ellipse([10, 8, 30, 28], fill=(210, 230, 200, 255))
                d.rectangle([13, 24, 27, 30], fill=(210, 230, 200, 255))
                d.rectangle([14, 14, 18, 19], fill=(20, 30, 20, 255))
                d.rectangle([22, 14, 26, 19], fill=(20, 30, 20, 255))
                d.line([16, 27, 16, 30], fill=(20, 30, 20, 255), width=1)
                d.line([20, 27, 20, 30], fill=(20, 30, 20, 255), width=1)
                d.line([24, 27, 24, 30], fill=(20, 30, 20, 255), width=1)
            elif kind == "vines":
                for i in range(3):
                    pts = [(8 + i * 8, 34), (12 + i * 8, 24), (8 + i * 8, 14), (12 + i * 8, 6)]
                    d.line(pts, fill=green, width=2)
            else:  # gas / drop
                d.ellipse([12, 12, 28, 28], fill=(140, 220, 120, 255))
                d.ellipse([8, 18, 20, 30], fill=(110, 190, 96, 220))
                d.ellipse([20, 8, 32, 20], fill=(160, 230, 140, 220))
        elif kind in ("flame", "volcano", "grenade", "firewall", "spear_fire"):
            if kind == "grenade":
                d.ellipse([12, 14, 28, 32], fill=(70, 76, 70, 255))
                d.rectangle([17, 8, 23, 15], fill=(110, 116, 104, 255))
                d.line([23, 10, 30, 6], fill=orange, width=2)
                d.point((31, 5), fill=(255, 230, 120, 255))
            else:
                d.polygon([(20, 6), (28, 18), (26, 30), (14, 30), (12, 18)],
                          fill=(255, 130, 40, 255))
                d.polygon([(20, 14), (25, 22), (23, 30), (17, 30), (15, 22)],
                          fill=(255, 220, 120, 255))
                if kind == "volcano":
                    d.line([8, 32, 32, 32], fill=(90, 80, 74, 255), width=3)
        elif kind in ("snow", "ice_wave", "ice"):
            col = (160, 226, 255, 255)
            for k in range(6):
                ang = k / 6 * math.tau
                d.line([20, 20, 20 + math.cos(ang) * 13, 20 + math.sin(ang) * 13], fill=col, width=2)
                ax, ay = 20 + math.cos(ang) * 13, 20 + math.sin(ang) * 13
                d.line([ax, ay, ax + math.cos(ang + 0.6) * 4, ay + math.sin(ang + 0.6) * 4], fill=col, width=1)
                d.line([ax, ay, ax + math.cos(ang - 0.6) * 4, ay + math.sin(ang - 0.6) * 4], fill=col, width=1)
        elif kind in ("arrow_side", "leap", "dodge"):
            d.line([6, 26, 30, 14], fill=(220, 214, 200, 255), width=3)
            d.polygon([(30, 10), (36, 14), (28, 18)], fill=steel)
            d.line([6, 26, 12, 30], fill=(140, 110, 70, 255), width=2)
            if kind == "dodge":
                d.arc([4, 8, 36, 34], start=200, end=340, fill=gold, width=2)
        elif kind in ("spear_tip", "puncture"):
            d.line([8, 32, 28, 12], fill=(130, 100, 66, 255), width=3)
            d.polygon([(26, 8), (34, 6), (30, 16)], fill=steel)
        elif kind in ("swirl", "twirl", "bell"):
            if kind == "bell":
                d.polygon([(12, 26), (14, 14), (20, 8), (26, 14), (28, 26)], fill=gold)
                d.rectangle([10, 26, 30, 29], fill=shade(gold, -0.3))
                d.line([20, 6, 20, 9], fill=gold, width=2)
                d.ellipse([18, 30, 23, 35], fill=gold)
            else:
                for i, rr in enumerate((14, 9, 4)):
                    d.arc([20 - rr, 20 - rr, 20 + rr, 20 + rr],
                          start=i * 90, end=i * 90 + 250, fill=(180, 220, 255, 255), width=2)
        elif kind in ("skull", "bones", "skeleton", "tree"):
            if kind == "tree":
                d.line([20, 34, 20, 18], fill=(150, 120, 80, 255), width=3)
                d.line([20, 22, 10, 12], fill=(150, 120, 80, 255), width=2)
                d.line([20, 20, 30, 12], fill=(150, 120, 80, 255), width=2)
                d.ellipse([6, 6, 18, 16], fill=(90, 140, 80, 255))
                d.ellipse([22, 6, 34, 16], fill=(80, 130, 74, 255))
                d.ellipse([13, 2, 27, 12], fill=(104, 156, 88, 255))
            elif kind == "skeleton":
                d.ellipse([12, 6, 28, 22], fill=(226, 220, 200, 255))
                d.rectangle([15, 22, 25, 32], fill=(226, 220, 200, 255))
                d.rectangle([14, 12, 18, 16], fill=(20, 16, 16, 255))
                d.rectangle([22, 12, 26, 16], fill=(20, 16, 16, 255))
                d.line([16, 26, 24, 26], fill=(70, 64, 58, 255), width=1)
            else:  # bones
                for i in range(3):
                    d.line([8 + i * 3, 32 - i * 8, 26 + i * 2, 10 + i * 6],
                           fill=(222, 216, 196, 255), width=3)
                    d.ellipse([7 + i * 3, 30 - i * 8, 12 + i * 3, 35 - i * 8], fill=(222, 216, 196, 255))
        elif kind in ("knives", "ethereal"):
            for i in range(4):
                ang = -0.9 + i * 0.5
                x0, y0 = 20, 30
                x1 = x0 + math.cos(ang) * 20
                y1 = y0 + math.sin(ang) * 20
                d.line([x0, y0, x1, y1], fill=(200, 240, 220, 255), width=2)
                d.polygon([(x1, y1), (x1 - 3, y1 - 1), (x1 - 1, y1 - 3)], fill=(255, 255, 255, 255))
        elif kind in ("trap", "freezing_trap"):
            d.ellipse([8, 20, 32, 34], outline=(160, 200, 230, 255), width=2)
            for k in range(6):
                ang = k / 6 * math.tau
                d.line([20 + math.cos(ang) * 6, 27 + math.sin(ang) * 4,
                        20 + math.cos(ang) * 12, 27 + math.sin(ang) * 7],
                       fill=(200, 235, 255, 255), width=2)
        else:
            # default: rune diamond
            d.polygon([(20, 6), (34, 20), (20, 34), (6, 20)], outline=gold, width=2)
            d.point((20, 20), fill=gold)
        return img

    for name, kind in icons.items():
        icon(kind).save(os.path.join(out_dir, f"icon_{name}.png"))


# ---------------------------------------------------------------- portraits
def gen_portraits():
    """Class card portraits: bust of idle-down frame scaled 4x over dark bg."""
    out_dir = os.path.join(OUT, "ui")
    for name, spec in CLASSES.items():
        pal = {k: v for k, v in spec.items() if k != "opts"}
        opts = dict(spec["opts"])
        frame = frame_for(pal, opts, 0, "idle", 0, 2)
        # crop bust (head + torso): y 8..44 of 64
        bust = frame.crop((8, 6, 56, 46))  # 48x40
        big = bust.resize((48 * 6, 40 * 6), Image.NEAREST)
        card = Image.new("RGBA", big.size, (0, 0, 0, 0))
        card.paste(big, (0, 0))
        card.save(os.path.join(out_dir, f"portrait_{name}.png"))
        print("portrait", name)


def main():
    os.makedirs(os.path.join(OUT, "entities"), exist_ok=True)
    gen_players()
    gen_monsters()
    gen_tiles()
    gen_gore()
    gen_effects()
    gen_ui()
    gen_portraits()
    print("done")


if __name__ == "__main__":
    main()
