"""处理待办素材：边缘连通域抠洋红 → 统一像素密度与色阶 → 并排对照验收。"""
from pathlib import Path
import numpy as np
from scipy import ndimage
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
RAW = ROOT / "assets" / "raw_gen"
OBJ = ROOT / "assets" / "objects"
SHOTS = ROOT / "shots"
BLOCK = 2
LEVELS = 16


def key_magenta(path: Path) -> Image.Image:
    im = Image.open(path).convert("RGBA")
    a = np.array(im)
    rgb = a[..., :3].astype(np.int32)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    bg = (r > 210) & (g < 130) & (b > 150) & (r - g > 100) & (b - g > 50)
    seeds = np.zeros_like(bg, bool)
    seeds[0, :] = bg[0, :]; seeds[-1, :] = bg[-1, :]
    seeds[:, 0] = bg[:, 0]; seeds[:, -1] = bg[:, -1]
    bg_conn = ndimage.binary_dilation(ndimage.binary_propagation(seeds, mask=bg), iterations=2)
    alpha = np.clip(1.0 - ndimage.gaussian_filter(bg_conn.astype(np.float32), 0.9), 0.0, 1.0)
    a[..., 3] = (alpha * 255).astype(np.uint8)
    ys, xs = np.where(a[..., 3] > 10)
    pad = 4
    x0, x1 = max(0, int(xs.min()) - pad), min(a.shape[1], int(xs.max()) + pad)
    y0, y1 = max(0, int(ys.min()) - pad), min(a.shape[0], int(ys.max()) + pad)
    return Image.fromarray(a[y0:y1, x0:x1])


def normalize(im: Image.Image) -> Image.Image:
    a = np.array(im.convert("RGBA"))
    rgb = a[..., :3].astype(np.float32)
    alpha = a[..., 3]
    q = (np.round(rgb / LEVELS) * LEVELS).clip(0, 255).astype(np.uint8)
    h, w = q.shape[:2]
    bh, bw = h // BLOCK, w // BLOCK
    if bh < 1 or bw < 1:
        return im
    small = q[:bh * BLOCK, :bw * BLOCK].reshape(bh, BLOCK, bw, BLOCK, 3).mean(axis=(1, 3))
    small = (np.round(small / LEVELS) * LEVELS).clip(0, 255).astype(np.uint8)
    out = np.repeat(np.repeat(small, BLOCK, axis=0), BLOCK, axis=1)
    sa = alpha[:bh * BLOCK, :bw * BLOCK].reshape(bh, BLOCK, bw, BLOCK).mean(axis=(1, 3))
    sa = np.where(sa > 110, 255, 0).astype(np.uint8)
    outa = np.repeat(np.repeat(sa, BLOCK, axis=0), BLOCK, axis=1)
    return Image.fromarray(np.dstack([out, outa]))


TARGETS = {
    "sprite_tree_autumn": ("b_tree_autumn.png", (318, 291)),
    "sprite_tree_winter": ("b_tree_winter.png", (318, 291)),
    "sprite_pond_winter": ("b_pond_winter.png", (340, 250)),
    "sprite_decor_bush": ("b_bush.png", (72, 64)),
    "sprite_decor_flowers": ("b_flowers.png", (56, 48)),
    "sprite_bunny": ("b_bunny.png", (48, 42)),
    "sprite_sparrow": ("b_sparrow.png", (36, 32)),
    "sprite_fruit_apple": ("b_apple.png", (24, 24)),
    "sprite_fruit_pear": ("b_pear.png", (24, 24)),
    "sprite_fence": ("b_fence_seg.png", (96, 48)),
    "sprite_road_tile": ("b_road_tile.png", (64, 64)),
}


def strip_pink_residue(im: Image.Image) -> Image.Image:
    """清除秋/冬树编辑时残留的春樱花瓣与洋红痕，避免与季节不符。"""
    a = np.array(im.convert("RGBA"))
    r, g, b = a[..., 0].astype(int), a[..., 1].astype(int), a[..., 2].astype(int)
    pink = (r > 155) & (b > 115) & (r > g + 45) & (b > g + 15)
    a[..., 3] = np.where(pink, 0, a[..., 3]).astype(np.uint8)
    return Image.fromarray(a)


def main() -> None:
    mont = Image.new("RGBA", (1200, 780), (128, 200, 56, 255))
    for idx, (src, (dst, size)) in enumerate(TARGETS.items()):
        p = RAW / f"{src}.png"
        if not p.exists():
            print("MISSING", p.name)
            continue
        im = key_magenta(p)
        if src in ("sprite_tree_autumn", "sprite_tree_winter"):
            im = strip_pink_residue(im)
        im = normalize(im.resize(size, Image.LANCZOS))
        im.save(OBJ / dst, optimize=True)
        print("sprite", dst, im.size)
        col, row = idx % 4, idx // 4
        preview = im.copy()
        preview.thumbnail((220, 200))
        mont.alpha_composite(preview, (20 + col * 290, 20 + row * 250))
    mont.convert("RGB").save(SHOTS / "_pv_pending_assets.jpg", quality=92)
    print("montage saved")


if __name__ == "__main__":
    main()
