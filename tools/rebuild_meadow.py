"""从原版四季底图提取纯草纹理块，随机镜像拼贴成零残留纯草地底图。
保持原画「大块平涂 + 稀疏草簇」质感，彻底替换高频颗粒的 AI 草地。
"""
from pathlib import Path
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "art_src"
ART = ROOT / "assets" / "art"
SHOTS = ROOT / "shots"
OUT_W, OUT_H = 2496, 1664


def grass_mask(a: np.ndarray, season: str) -> np.ndarray:
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    if season == "winter":
        # 纯白雪：严格排除落叶、树枝、花瓣等彩色杂物
        return (r > 200) & (g > 212) & (b > 222) & (np.abs(r - g) < 22) & (np.abs(g - b) < 22)
    if season == "autumn":
        # 金黄绿草：排除浅橙土路、落叶与高饱和橙块
        return (g > b * 1.30) & (r > b * 1.30) & (g > 125) & (r > 125) & (r - g < 75) & (g - r < 35)
    return (g > r * 1.12) & (g > b * 1.22) & (g > 90) & (g < 225) & (r < 185)


def collect_tiles(im: Image.Image, season: str, T: int) -> list:
    a = np.array(im).astype(int)
    mask = grass_mask(a, season)
    tiles = []
    for y in range(0, a.shape[0] - T, 8):
        for x in range(0, a.shape[1] - T, 8):
            score = float(mask[y:y + T, x:x + T].mean())
            if score > 0.97:
                tiles.append((score, x, y, im.crop((x, y, x + T, y + T))))
    tiles.sort(key=lambda t: -t[0])
    # 空间去重：候选至少相隔 48px，保留足够多草簇位置打散平铺接缝
    picked, centers = [], []
    for score, x, y, tile in tiles:
        if any(abs(x - cx) < 32 and abs(y - cy) < 32 for cx, cy in centers):
            continue
        picked.append(tile)
        centers.append((x, y))
        if len(picked) >= 120:
            break
    picked = picked if picked else [tiles[0][3]]
    # 底色归一化：把每块亮部（基色）统一到全季中位数，只保留草簇相对纹理，消除拼贴明暗棋盘格
    bgs = np.array([np.percentile(np.array(t).reshape(-1, 3), 75, axis=0) for t in picked])
    target = np.median(bgs, axis=0)
    out = []
    for t in picked:
        a = np.array(t).astype(np.float32)
        a = np.clip(a + (target - np.percentile(a.reshape(-1, 3), 75, axis=0)), 0, 255).astype(np.uint8)
        out.append(Image.fromarray(a))
    return out


def main() -> None:
    rng = np.random.default_rng(20261224)
    for season in ("spring", "summer", "autumn", "winter"):
        im = Image.open(SRC / f"garden_{season}.png").convert("RGB")
        T = 128 if season in ("spring", "summer") else 64
        tiles = collect_tiles(im, season, T)
        out = Image.new("RGB", (OUT_W, OUT_H))
        for y in range(0, OUT_H, T):
            for x in range(0, OUT_W, T):
                tile = tiles[int(rng.integers(0, len(tiles)))]
                if rng.random() < 0.5:
                    tile = tile.transpose(Image.FLIP_LEFT_RIGHT)
                if rng.random() < 0.5:
                    tile = tile.transpose(Image.FLIP_TOP_BOTTOM)
                out.paste(tile, (x, y))
        p = ART / f"meadow_{season}.jpg"
        out.save(p, quality=95, optimize=True)
        out.resize((1000, 667)).save(SHOTS / f"_pv_meadow_{season}.jpg", quality=90)
        print(season, "tiles", len(tiles), "->", p.name, p.stat().st_size)


if __name__ == "__main__":
    main()
