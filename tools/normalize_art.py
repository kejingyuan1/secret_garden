"""美术基调规范化：把 AI 精灵统一到基准图的像素密度与色阶粒度。
零积分、不重画，仅做 2px 硬边像素块化 + 16 级色阶收敛，保持原构图与色彩。
"""
from pathlib import Path
import sys
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OBJ = ROOT / "assets" / "objects"
SHOTS = ROOT / "shots"
BLOCK = 2
LEVELS = 16


def normalize(im: Image.Image) -> Image.Image:
    a = np.array(im.convert("RGBA"))
    rgb = a[..., :3].astype(np.float32)
    alpha = a[..., 3]
    # 16 级色阶收敛（保留色相与明暗层次，消除平滑高频渐变）
    q = (np.round(rgb / LEVELS) * LEVELS).clip(0, 255).astype(np.uint8)
    # 2px 硬边像素块：块内取众数近似（均值后量化），再放大回原尺寸
    h, w = q.shape[:2]
    bh, bw = h // BLOCK, w // BLOCK
    small = q[:bh * BLOCK, :bw * BLOCK].reshape(bh, BLOCK, bw, BLOCK, 3).mean(axis=(1, 3))
    small = (np.round(small / LEVELS) * LEVELS).clip(0, 255).astype(np.uint8)
    out = np.repeat(np.repeat(small, BLOCK, axis=0), BLOCK, axis=1)
    # alpha 同步块化，保持硬边
    sa = alpha[:bh * BLOCK, :bw * BLOCK].reshape(bh, BLOCK, bw, BLOCK).mean(axis=(1, 3))
    sa = np.where(sa > 110, 255, 0).astype(np.uint8)
    outa = np.repeat(np.repeat(sa, BLOCK, axis=0), BLOCK, axis=1)
    res = np.dstack([out, outa])
    return Image.fromarray(res)


def main() -> None:
    names = ["b_bed.png", "b_pond.png", "b_pond_winter.png", "b_cottage.png",
             "b_tree_spring.png", "b_tree_summer.png", "b_tree_autumn.png", "b_tree_winter.png"]
    # 先出对照图（不覆盖）
    mont = Image.new("RGBA", (1040, 560), (128, 200, 56, 255))
    for i, n in enumerate(names[:4]):
        im = Image.open(OBJ / n).convert("RGBA")
        im.thumbnail((220, 220))
        mont.alpha_composite(im, (20 + (i % 2) * 500, 20 + (i // 2) * 260))
        nm = normalize(Image.open(OBJ / n))
        nm.thumbnail((220, 220))
        mont.alpha_composite(nm, (260 + (i % 2) * 500, 20 + (i // 2) * 260))
    mont.convert("RGB").save(SHOTS / "_pv_art_norm.jpg", quality=92)
    print("compare saved (left=原始, right=规范化)")
    if "--apply" not in sys.argv:
        return
    for n in names:
        im = Image.open(OBJ / n)
        normalize(im).save(OBJ / n, optimize=True)
        print("normalized", n)


if __name__ == "__main__":
    main()
