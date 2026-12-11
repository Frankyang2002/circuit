#!/usr/bin/env python3
"""Normalize tier power PNGs to a shared 1024x1024 canvas and shape size."""

from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image

CANVAS = 1024
CONTENT = 880
ALPHA_THRESHOLD = 16
NAMES = ("circpow", "tripow", "diapow", "pentpow", "hexpow")


def _power_dir(project_root: Path) -> Path:
	return project_root / "assets" / "place" / "power"


def _clean_and_crop(image: Image.Image, threshold: int = ALPHA_THRESHOLD) -> Image.Image:
	pixels = image.load()
	width, height = image.size
	min_x, min_y = width, height
	max_x, max_y = -1, -1
	for y in range(height):
		for x in range(width):
			alpha = pixels[x, y][3]
			if alpha >= threshold:
				min_x = min(min_x, x)
				min_y = min(min_y, y)
				max_x = max(max_x, x)
				max_y = max(max_y, y)
			elif alpha > 0:
				pixels[x, y] = (0, 0, 0, 0)
	if max_x < min_x or max_y < min_y:
		raise ValueError("image has no opaque pixels")
	return image.crop((min_x, min_y, max_x + 1, max_y + 1))


def _normalize(image: Image.Image) -> Image.Image:
	cropped = _clean_and_crop(image.copy())
	crop_w, crop_h = cropped.size
	scale = CONTENT / max(crop_w, crop_h)
	new_w = max(1, int(round(crop_w * scale)))
	new_h = max(1, int(round(crop_h * scale)))
	resized = cropped.resize((new_w, new_h), Image.Resampling.LANCZOS)
	canvas = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
	canvas.paste(resized, ((CANVAS - new_w) // 2, (CANVAS - new_h) // 2), resized)
	return canvas


def main() -> int:
	project_root = Path(__file__).resolve().parents[1]
	power_dir = _power_dir(project_root)
	for name in NAMES:
		source_path = power_dir / f"{name}.png"
		if not source_path.exists():
			print(f"missing: {source_path}", file=sys.stderr)
			return 1
		normalized = _normalize(Image.open(source_path).convert("RGBA"))
		normalized.save(source_path)
		bbox = normalized.getbbox()
		if bbox is None:
			print(f"{name}: empty output", file=sys.stderr)
			return 1
		content_w = bbox[2] - bbox[0]
		content_h = bbox[3] - bbox[1]
		print(
			f"{name}: canvas={CANVAS}x{CANVAS} "
			f"content={content_w}x{content_h} max={max(content_w, content_h)}"
		)
	return 0


if __name__ == "__main__":
	raise SystemExit(main())
