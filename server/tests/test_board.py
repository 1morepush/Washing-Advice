"""Board left in a cutout, and white clothes that must not be taken for it.

Drawn scenes: black trousers with folds on a white board lit from one side.
`app/test/data/cutout/board_test.dart` asks the phone's copy the same questions.
"""

from __future__ import annotations

import numpy as np
import pytest
from PIL import Image

from app.services.images import learned
from app.services.images.board import accept_second_look, second_look_box, without_gaps
from app.services.images.learned import LearnedRemover

W, H = 200, 240
Y, X = np.mgrid[0:H, 0:W]
GAP = (Y >= 100) & (Y < 220) & (np.abs(X - 100) <= (Y - 100) / 6)
TROUSERS = (X >= 50) & (X < 150) & (Y >= 20) & (Y < 220) & ~GAP
BOARD = (X >= 20) & (X < 180) & (Y >= 10) & (Y < 230)
TEE = (X >= 40) & (X < 160) & (Y >= 40) & (Y < 200)


def cloth(brightness: float, depth: float = 0.08) -> np.ndarray:
    folds: np.ndarray = np.sin(X / 5 + Y / 9) * np.sin(Y / 7)
    return brightness * (1 + depth * folds)


def photo(*layers: tuple[np.ndarray, np.ndarray]) -> np.ndarray:
    """A white board, brighter to the left, with each (where, brightness) on it."""
    grey = 244 - 20 * X / W + np.random.default_rng(1).uniform(0, 3, (H, W))
    for where, brightness in layers:
        grey = np.where(where, brightness, grey)
    return np.repeat(grey.round().clip(0, 255).astype(np.uint8)[..., None], 3, axis=2)


def carpet() -> tuple[np.ndarray, np.ndarray]:
    return ~BOARD, np.random.default_rng(2).uniform(110, 160, (H, W))


def test_board_between_two_legs_is_taken_out() -> None:
    out = without_gaps(photo((TROUSERS, cloth(40))), TROUSERS | GAP)
    assert out[GAP].mean() < 0.02
    assert out[TROUSERS].all()


def test_a_gap_is_found_when_the_photograph_ends_at_the_hem() -> None:
    crop = np.s_[10:220, 40:160]
    out = without_gaps(photo((TROUSERS, cloth(40)))[crop], (TROUSERS | GAP)[crop])
    assert out[GAP[crop]].mean() < 0.02
    assert out[TROUSERS[crop]].all()


@pytest.mark.parametrize(
    ("white", "depth"),
    [
        pytest.param((X < 70) & (Y < 90), 0.05, id="sleeve"),
        pytest.param((X > 85) & (X < 115), 0.05, id="panel open at the hem"),
        # Flat as board, both of them, and saved by where they are.
        pytest.param((X > 80) & (X < 120) & (Y > 90) & (Y < 120), 0.0, id="print"),
        pytest.param((X > 98) & (X < 102), 0.0, id="thin stripe"),
    ],
)
def test_white_cloth_on_a_white_board_is_kept(white: np.ndarray, depth: float) -> None:
    rgb = photo((TEE, cloth(50)), (TEE & white, cloth(232, depth)))
    assert (without_gaps(rgb, TEE) == TEE).all()


def test_a_white_garment_on_a_white_board_is_left_alone() -> None:
    assert (without_gaps(photo((TEE, cloth(230))), TEE) == TEE).all()


def test_the_second_look_covers_what_was_found() -> None:
    assert second_look_box(BOARD) == (20, 10, 180, 230)
    assert second_look_box(np.ones((H, W), dtype=bool)) is None
    assert second_look_box(np.zeros((H, W), dtype=bool)) is None


def test_a_second_look_is_believed_only_when_it_drops_board() -> None:
    on_board = photo((TROUSERS, cloth(40)), carpet())
    on_cloth = photo((np.ones_like(BOARD), cloth(225)), (TROUSERS, cloth(40)), carpet())
    only_a_print = (X > 80) & (X < 120) & (Y > 90) & (Y < 130)
    assert accept_second_look(on_board, BOARD, TROUSERS)
    assert not accept_second_look(on_cloth, BOARD, TROUSERS)
    assert not accept_second_look(on_board, BOARD, only_a_print)


def test_the_remover_looks_again_and_returns_the_garment(monkeypatch: pytest.MonkeyPatch) -> None:
    # The model's answers, given in place of running it: the board, then the
    # trousers with the piece of board still between the legs.
    answers = [BOARD, (TROUSERS | GAP)[10:230, 20:180]]
    monkeypatch.setattr(LearnedRemover, "_infer", lambda self, rgb: rgb)
    monkeypatch.setattr(learned, "_refine", lambda rgb, probability: answers.pop(0))
    rgb = Image.fromarray(photo((TROUSERS, cloth(40)), carpet()))

    out = LearnedRemover()._off_the_board(rgb, answers.pop(0))

    assert answers == []
    assert out[TROUSERS].all()
    assert out[GAP].mean() < 0.02
    assert not out[~(TROUSERS | GAP)].any()
