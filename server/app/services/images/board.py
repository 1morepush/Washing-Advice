"""Taking the board out of a cutout that still has some of it.

A garment laid on a white board that does not fill the photograph defeats the
network in one particular way: what stands out from the carpet is the *board*,
so the board comes back as part of the subject, all of it or the piece that
shows between two trouser legs. Two steps put that right:

1. A **second look** (`second_look_box`, `accept_second_look`): the network is
   asked again about only what it found. Now the board fills the frame and is
   the background. The answer is used only when what it takes away looks like
   board, because a second look at a garment that fills its own frame can lose
   part of it.
2. **Gaps** (`without_gaps`): a patch inside the subject in the colour of the
   background around it, open to that background, mostly walled in by garment
   and as flat as a board is, is the space between two legs.

Both lean on one measurement. A board or a wall, once its lighting is taken
out, varies by well under 1% of its brightness; cloth, however plain, has
folds, and varied by 2.5% or more in everything this was tried on. So a white
collar lining, a white sleeve or a white print on a white board is kept, because
it is not flat enough to be board.

The same steps, at the same sizes, are in `app/lib/data/cutout/board.dart`.
"""

from __future__ import annotations

import numpy as np
from PIL import Image

from app.services.images.cutout import _label

# The analysis runs on a copy this size: which patches are board is a coarse
# question, and the labeller is linear in pixels.
_EDGE = 192

# The most a surface may vary, as a share of its brightness, and be board.
_FLAT = 0.015
# How near a background colour, in RGB, a pixel must be to be taken for it.
_SAME_COLOUR = 22.0
# The same question at full size, where noise has not been averaged away.
_SAME_COLOUR_FULL = 48.0
# A background colour has to be at least this share of the background.
_MIN_COLOUR_SHARE = 0.01

# A gap is at least, and at most, this share of the subject.
_MIN_GAP = 0.004
_MAX_GAP = 0.35
# How much of a gap's outline may be open. A leg gap is open at the hem only; a
# white sleeve or panel is open along most of its length.
_MAX_OPEN = 0.40

# A second look has to leave this much of the first, or it has found a print on
# a garment and not a garment on a board.
_MIN_KEPT = 0.30
# And has to take away at least this much to be worth the change.
_MIN_TAKEN = 0.02


def second_look_box(mask: np.ndarray) -> tuple[int, int, int, int] | None:
    """The part of the frame [mask] covers, or None when a look at it alone
    would be the same look again."""
    rows = np.flatnonzero(mask.any(axis=1))
    columns = np.flatnonzero(mask.any(axis=0))
    if rows.size == 0:
        return None
    height, width = mask.shape
    left, right = int(columns[0]), int(columns[-1]) + 1
    top, bottom = int(rows[0]), int(rows[-1]) + 1
    if (right - left) * (bottom - top) >= 0.95 * width * height:
        return None
    if right - left < 32 or bottom - top < 32:
        return None
    return left, top, right, bottom


def accept_second_look(rgb: np.ndarray, first: np.ndarray, second: np.ndarray) -> bool:
    """Whether what [second] drops from [first] is board."""
    small, before = _shrink(rgb, first)
    _, after = _shrink(rgb, second)
    taken = before & ~after
    subject = int(before.sum())
    if taken.sum() < subject * _MIN_TAKEN or after.sum() < subject * _MIN_KEPT:
        return False
    # Two cells in from either edge: the outline itself is never flat.
    inside = _erode(taken, 2)
    if inside.sum() < taken.sum() * 0.25:
        return False
    # Each piece by itself: a board is often lit differently either side.
    labels, sizes = _label(inside)
    flat = sum(size for lab, size in sizes.items() if _is_flat(small, labels == lab))
    return bool(flat >= 0.8 * inside.sum())


def without_gaps(rgb: np.ndarray, mask: np.ndarray) -> np.ndarray:
    """[mask] without the patches of background it closed in on."""
    small, subject = _shrink(rgb, mask)
    area = int(subject.sum())
    outside = _erode(~subject, 1)
    if area == 0 or outside.sum() < 20:
        return mask
    palette = _palette(small[outside])
    if len(palette) == 0:
        return mask
    match = subject & (_nearest(small, palette) <= _SAME_COLOUR)
    labels, sizes = _label(match)

    gaps = np.zeros_like(subject)
    cores = np.zeros_like(subject)
    for lab, size in sizes.items():
        if not area * _MIN_GAP <= size <= area * _MAX_GAP:
            continue
        patch = labels == lab
        # Too thin to be a gap: a stripe, a seam, a sliver along the outline.
        core = _erode(patch, 2)
        if core.sum() < size * 0.15:
            continue
        opened, total = _outline(patch, subject)
        if opened == 0 or opened > total * _MAX_OPEN:
            continue
        if _is_flat(small, core):
            gaps |= patch
            cores |= core
    if not gaps.any():
        return mask

    # Back at full size: near a gap, whatever has the background's colour.
    height, width = mask.shape
    near = _dilate(gaps, 2)
    zone = (
        np.asarray(
            Image.fromarray((near * 255).astype(np.uint8), mode="L").resize(
                (width, height), Image.Resampling.NEAREST
            )
        )
        >= 128
    )
    # The colours of its middle: at its edge they are half garment.
    colours = _palette(small[cores])
    if len(colours) == 0:
        return mask
    full = rgb.astype(np.float32)
    take = np.zeros_like(mask)
    ys, xs = np.nonzero(zone & mask)
    pixels = full[ys, xs]
    distance = np.full(len(pixels), np.inf, dtype=np.float32)
    for colour in colours:
        distance = np.minimum(distance, np.linalg.norm(pixels - colour, axis=1))
    take[ys, xs] = distance <= _SAME_COLOUR_FULL
    result: np.ndarray = mask & ~take
    return result


def _shrink(rgb: np.ndarray, mask: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    height, width = mask.shape
    scale = min(1.0, _EDGE / max(height, width))
    size = (max(1, round(width * scale)), max(1, round(height * scale)))
    image = Image.fromarray(rgb.astype(np.uint8), mode="RGB").resize(size, Image.Resampling.BOX)
    cover = Image.fromarray((mask * 255).astype(np.uint8), mode="L").resize(
        size, Image.Resampling.BOX
    )
    return np.asarray(image, dtype=np.float32), np.asarray(cover) >= 128


def _palette(pixels: np.ndarray) -> np.ndarray:
    """The colours [pixels] are made of: the mean of each 16-level cell that
    holds a real share of them."""
    cells = (pixels // 16).astype(np.int64)
    keys = cells[:, 0] * 256 + cells[:, 1] * 16 + cells[:, 2]
    _, inverse, counts = np.unique(keys, return_inverse=True, return_counts=True)
    keep = np.flatnonzero(counts >= max(3, len(pixels) * _MIN_COLOUR_SHARE))
    return np.array([pixels[inverse == i].mean(axis=0) for i in keep], dtype=np.float32)


def _nearest(image: np.ndarray, palette: np.ndarray) -> np.ndarray:
    best = np.full(image.shape[:2], np.inf, dtype=np.float32)
    for colour in palette:
        best = np.minimum(best, np.linalg.norm(image - colour, axis=2))
    return best


def _is_flat(image: np.ndarray, patch: np.ndarray) -> bool:
    """Whether [patch] is a smooth surface once its lighting is taken out.

    The lighting is a quadratic in x and y, fitted to the patch's brightness; a
    lamp to one side or a corner in shade is that, and a fold is not.
    """
    ys, xs = np.nonzero(patch)
    if len(ys) < 12:
        return False
    values = image[ys, xs] @ np.array([0.299, 0.587, 0.114], dtype=np.float32)
    values = values.astype(np.float64)
    height, width = patch.shape
    x = xs / width - 0.5
    y = ys / height - 0.5
    terms = np.stack([np.ones_like(x), x, y, x * x, y * y, x * y], axis=1)
    normal = terms.T @ terms + 1e-6 * np.eye(6)
    residual = values - terms @ np.linalg.solve(normal, terms.T @ values)
    return bool(residual.std() <= _FLAT * max(values.mean(), 1.0))


def _outline(patch: np.ndarray, subject: np.ndarray) -> tuple[int, int]:
    """How many of [patch]'s outer sides face the background or the frame, and
    how many sides it has."""
    padded = np.pad(patch, 1)
    inside = np.pad(subject, 1)
    opened = total = 0
    for axis, step in ((0, 1), (0, -1), (1, 1), (1, -1)):
        neighbour = np.roll(padded, step, axis=axis)
        side = neighbour & ~padded
        total += int(side.sum())
        opened += int((side & ~inside).sum())
    return opened, total


def _erode(mask: np.ndarray, steps: int) -> np.ndarray:
    for _ in range(steps):
        grown = np.pad(mask, 1, constant_values=True)
        mask = (
            grown[1:-1, 1:-1]
            & grown[:-2, 1:-1]
            & grown[2:, 1:-1]
            & grown[1:-1, :-2]
            & grown[1:-1, 2:]
        )
    return mask


def _dilate(mask: np.ndarray, steps: int) -> np.ndarray:
    return ~_erode(~mask, steps)
