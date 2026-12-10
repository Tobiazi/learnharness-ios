"""Draws the 1024 px app icon: a small knowledge graph on a dark blue background.

Run: uv run --with pillow python tools/make_icon.py
"""
from pathlib import Path

from PIL import Image, ImageDraw

SIZE = 1024
SCALE = 4  # draw large, then shrink, for smooth edges
OUT = Path(__file__).resolve().parent.parent / "app/LearnHarness/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png"

S = SIZE * SCALE
img = Image.new("RGB", (S, S))
draw = ImageDraw.Draw(img)

# Vertical gradient from deep blue to blue-violet.
top, bottom = (16, 28, 64), (46, 58, 140)
for y in range(S):
    t = y / (S - 1)
    draw.line([(0, y), (S, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)))

# Node positions as fractions of the icon size. The last node is the goal.
nodes = [(0.24, 0.70), (0.40, 0.44), (0.30, 0.24), (0.62, 0.62), (0.58, 0.30), (0.78, 0.40)]
edges = [(0, 1), (2, 1), (1, 4), (1, 3), (0, 3), (3, 5), (4, 5)]
pt = [(x * S, y * S) for x, y in nodes]

line_w = int(0.022 * S)
for a, b in edges:
    draw.line([pt[a], pt[b]], fill=(150, 170, 235), width=line_w)

for i, (x, y) in enumerate(pt):
    goal = i == len(pt) - 1
    r = (0.085 if goal else 0.062) * S
    fill = (255, 196, 70) if goal else (235, 240, 255)
    draw.ellipse([x - r, y - r, x + r, y + r], fill=fill)

img.resize((SIZE, SIZE), Image.LANCZOS).save(OUT)
print(f"wrote {OUT}")
