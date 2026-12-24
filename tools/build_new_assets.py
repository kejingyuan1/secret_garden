"""零积像素材构建管线：把 AI 生成的洋红底精灵抠成透明 PNG，
并派生四季纯草地底图、四季树/池塘/菜畦变体与可平铺道路瓦片。
所有产物写入 assets/art 与 assets/objects，彻底消除整图抠图残留。
"""
from pathlib import Path
import numpy as np
from scipy import ndimage
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
RAW = ROOT / "assets" / "raw_gen"
ART = ROOT / "assets" / "art"
OBJ = ROOT / "assets" / "objects"
SHOTS = ROOT / "shots"
ART.mkdir(parents=True, exist_ok=True)
OBJ.mkdir(parents=True, exist_ok=True)
SHOTS.mkdir(parents=True, exist_ok=True)


def key_magenta(path: Path, out: Path, max_w: int = 1024, max_h: int = 1024) -> Image.Image:
    im = Image.open(path).convert("RGBA")
    a = np.array(im)
    rgb = a[..., :3].astype(np.int32)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    # 生成模型的洋红底带噪点且偏粉紫，直接按色距会误伤樱花暗粉；
    # 只从画布四边做连通传播，确保仅抠掉与边缘相连的背景
    bg = (r > 210) & (g < 130) & (b > 150) & (r - g > 100) & (b - g > 50)
    seeds = np.zeros_like(bg, bool)
    seeds[0, :] = bg[0, :]
    seeds[-1, :] = bg[-1, :]
    seeds[:, 0] = bg[:, 0]
    seeds[:, -1] = bg[:, -1]
    bg_conn = ndimage.binary_propagation(seeds, mask=bg)
    bg_conn = ndimage.binary_dilation(bg_conn, iterations=2)
    alpha = 1.0 - ndimage.gaussian_filter(bg_conn.astype(np.float32), 0.9)
    a[..., 3] = (np.clip(alpha, 0.0, 1.0) * 255).astype(np.uint8)
    ys, xs = np.where(a[..., 3] > 10)
    pad = 4
    x0, x1 = max(0, int(xs.min()) - pad), min(a.shape[1], int(xs.max()) + pad)
    y0, y1 = max(0, int(ys.min()) - pad), min(a.shape[0], int(ys.max()) + pad)
    crop = Image.fromarray(a[y0:y1, x0:x1])
    scale = min(1.0, max_w / crop.width, max_h / crop.height)
    if scale < 1.0:
        crop = crop.resize((int(crop.width * scale), int(crop.height * scale)), Image.LANCZOS)
    crop.save(out, optimize=True)
    print("sprite", out.name, crop.size)
    return crop


def resize_rgba(im: Image.Image, w: int, h: int, out: Path) -> Image.Image:
    r = im.resize((w, h), Image.LANCZOS)
    r.save(out, optimize=True)
    print("sized", out.name, r.size)
    return r


def season_grass(base: Image.Image, season: str, out: Path) -> None:
    a = np.array(base.convert("RGB")).astype(np.float32)
    if season == "spring":
        # 春：新生成图偏亮荧光绿，略微压暗并加暖，贴近原画
        a[..., 0] *= 0.92
        a[..., 1] *= 0.90
        a[..., 2] *= 0.85
    elif season == "summer":
        a[..., 0] *= 0.86
        a[..., 1] *= 0.95
        a[..., 2] *= 0.72
    elif season == "autumn":
        # 秋：黄绿/金棕
        r, g, b = a[..., 0], a[..., 1], a[..., 2]
        a[..., 0] = np.clip(r * 1.40 + g * 0.22, 0, 245)
        a[..., 1] = np.clip(g * 0.98 + r * 0.10, 0, 225)
        a[..., 2] = np.clip(b * 0.68, 0, 150)
    elif season == "winter":
        # 冬：积雪白，保留细微草色噪点
        lum = a[..., 1] * 0.7 + a[..., 0] * 0.3
        a[..., 0] = np.clip(198 + lum * 0.22, 0, 248)
        a[..., 1] = np.clip(212 + lum * 0.18, 0, 252)
        a[..., 2] = np.clip(226 + lum * 0.12, 0, 255)
    Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).save(out, quality=92, optimize=True)
    print("grass", out.name)


def autumn_tree(src: Image.Image, out: Path) -> None:
    """把夏树绿叶变成橙红/金黄秋叶，保留树干与红苹果。"""
    a = np.array(src.convert("RGBA"))
    r, g, b = a[..., 0].astype(np.int32), a[..., 1].astype(np.int32), a[..., 2].astype(np.int32)
    mask = (a[..., 3] > 60) & (g > r + 8) & (g > b + 25)
    # 基础橙红 + 按像素抖动混入金黄
    h, w = a.shape[:2]
    yy, xx = np.indices((h, w))
    gold = ((xx // 6 + yy // 6) % 3 == 0)
    a[..., 0] = np.where(mask, np.where(gold, 244, 226), a[..., 0])
    a[..., 1] = np.where(mask, np.where(gold, 174, 112), a[..., 1])
    a[..., 2] = np.where(mask, np.where(gold, 46, 42), a[..., 2])
    Image.fromarray(a).save(out, optimize=True)
    print("derived", out.name)


def winter_tree(src: Image.Image, out: Path) -> None:
    """夏树 → 覆雪枯枝：绿色叶冠改为灰白/浅蓝雪团，树干保留并提亮积雪。"""
    a = np.array(src.convert("RGBA"))
    r, g, b = a[..., 0].astype(np.int32), a[..., 1].astype(np.int32), a[..., 2].astype(np.int32)
    leaf = (a[..., 3] > 60) & (g > r + 8) & (g > b + 25)
    h, w = a.shape[:2]
    yy, xx = np.indices((h, w))
    dither = ((xx // 5 + yy // 5) % 4)
    a[..., 0] = np.where(leaf, np.where(dither < 2, 224, 186), a[..., 0])
    a[..., 1] = np.where(leaf, np.where(dither < 2, 232, 198), a[..., 1])
    a[..., 2] = np.where(leaf, np.where(dither < 2, 240, 214), a[..., 2])
    # 苹果变雪白小点
    apple = (a[..., 3] > 60) & (r > 140) & (g < 90) & (b < 80)
    a[..., 0] = np.where(apple, 236, a[..., 0])
    a[..., 1] = np.where(apple, 242, a[..., 1])
    a[..., 2] = np.where(apple, 248, a[..., 2])
    Image.fromarray(a).save(out, optimize=True)
    print("derived", out.name)


def winter_pond(src: Image.Image, out: Path) -> None:
    """池塘叠加冰面与裂纹，保留石围边。"""
    a = np.array(src.convert("RGBA"))
    r, g, b = a[..., 0].astype(np.int32), a[..., 1].astype(np.int32), a[..., 2].astype(np.int32)
    water = (a[..., 3] > 60) & (b > r + 25) & (b >= g - 10)
    h, w = a.shape[:2]
    yy, xx = np.indices((h, w))
    ice = ((xx // 9 + yy // 7) % 5 == 0)
    a[..., 0] = np.where(water, np.where(ice, 224, 172), a[..., 0])
    a[..., 1] = np.where(water, np.where(ice, 240, 214), a[..., 1])
    a[..., 2] = np.where(water, np.where(ice, 250, 236), a[..., 2])
    Image.fromarray(a).save(out, optimize=True)
    print("derived", out.name)


def make_road_tiles() -> None:
    """程序化像素风道路瓦片（64x64 可无缝平铺），三档随庭院等级切换。"""
    T = 64
    for lv in (1, 2, 3):
        im = Image.new("RGBA", (T, T), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        rng = np.random.default_rng(1000 + lv)
        if lv == 1:
            # 土路：暖沙黄 + 细颗粒
            d.rectangle((0, 0, T - 1, T - 1), fill=(238, 196, 118, 255))
            for _ in range(130):
                x, y = int(rng.integers(0, T)), int(rng.integers(0, T))
                c = [(222, 176, 100, 255), (248, 214, 146, 255), (206, 158, 88, 255)][int(rng.integers(0, 3))]
                d.rectangle((x, y, x + int(rng.integers(1, 4)), y + int(rng.integers(1, 3))), fill=c)
        elif lv == 2:
            # 碎石路
            d.rectangle((0, 0, T - 1, T - 1), fill=(226, 190, 128, 255))
            for gy in range(0, T, 16):
                for gx in range(0, T, 16):
                    ox = 8 if (gy // 16) % 2 else 0
                    x, y = (gx + ox) % T, gy
                    d.rectangle((x + 1, y + 2, x + 14, y + 14), fill=(168, 132, 82, 255))
                    d.rectangle((x + 2, y + 1, x + 13, y + 12), fill=(244, 216, 158, 255))
                    d.rectangle((x + 3, y + 2, x + 6, y + 4), fill=(252, 232, 182, 255))
        else:
            # 石板铺装
            d.rectangle((0, 0, T - 1, T - 1), fill=(166, 130, 82, 255))
            for gy in range(0, T, 16):
                for gx in range(0, T, 16):
                    ox = 8 if (gy // 16) % 2 else 0
                    x, y = (gx + ox) % T, gy
                    d.rectangle((x + 1, y + 1, x + 14, y + 14), fill=(126, 98, 64, 255))
                    d.rectangle((x + 2, y + 2, x + 13, y + 13), fill=(224, 194, 136, 255))
                    d.rectangle((x + 3, y + 3, x + 6, y + 5), fill=(242, 220, 172, 255))
        im.save(OBJ / f"road_lv{lv}.png", optimize=True)
        print("road", f"road_lv{lv}.png")


def main() -> None:
    # 1) 纯草地四季底图（无任何道路/物件/栅栏，零残留）
    grass = Image.open(RAW / "clean_grass_v2.png").convert("RGB")
    for s in ("spring", "summer", "autumn", "winter"):
        season_grass(grass, s, ART / f"meadow_{s}.jpg")
    # 2) 主精灵抠图
    bed = key_magenta(RAW / "sprite_bed_v2.png", OBJ / "new_bed.png", 1024, 1024)
    pond = key_magenta(RAW / "sprite_pond.png", OBJ / "new_pond.png", 1024, 1024)
    cottage = key_magenta(RAW / "sprite_cottage.png", OBJ / "new_cottage.png", 1024, 1024)
    tree_sp = key_magenta(RAW / "sprite_tree_spring.png", OBJ / "new_tree_spring.png", 1024, 1024)
    tree_su = key_magenta(RAW / "sprite_tree_summer.png", OBJ / "new_tree_summer.png", 1024, 1024)
    # 3) 按世界尺寸定标（与既有 yard.items 尺寸一致）
    resize_rgba(bed, 158, 110, OBJ / "b_bed.png")
    resize_rgba(pond, 340, 250, OBJ / "b_pond.png")
    resize_rgba(cottage, 360, 330, OBJ / "b_cottage.png")
    for s, src in [("spring", tree_sp), ("summer", tree_su)]:
        resize_rgba(src, 318, 291, OBJ / f"b_tree_{s}.png")
    autumn_tree(Image.open(OBJ / "b_tree_summer.png"), OBJ / "b_tree_autumn.png")
    winter_tree(Image.open(OBJ / "b_tree_summer.png"), OBJ / "b_tree_winter.png")
    winter_pond(Image.open(OBJ / "b_pond.png"), OBJ / "b_pond_winter.png")
    # 4) 道路瓦片
    make_road_tiles()
    # 5) 合成预览（默认布局）
    preview = Image.open(ART / "meadow_spring.jpg").convert("RGBA")
    sx, sy = preview.width / 1492.0, preview.height / 995.0

    def pt(x: float, y: float) -> tuple:
        return (int(round((x - 392.0) * sx)), int(round((y - 42.0) * sy)))

    def paste(name: str, cx: float, cy: float) -> None:
        sp = Image.open(OBJ / name).convert("RGBA")
        px, py = pt(cx, cy)
        preview.alpha_composite(sp, (int(px - sp.width / 2), int(py - sp.height / 2)))

    for cx in (958.7, 1142.8, 1326.9):
        for cy in (465.4, 610.1, 755.9):
            paste("b_bed.png", cx, cy)
    paste("b_pond.png", 1635.2, 795.2)
    paste("b_tree_spring.png", 1622.0, 190.0)
    paste("b_cottage.png", 620.0, 250.0)
    fence = Image.open(ART / "fence_front_spring.png").convert("RGBA")
    preview.alpha_composite(fence, (0, pt(392.0, 915.0)[1]))
    preview.convert("RGB").resize((1000, 667)).save(SHOTS / "_pv_v11_preview.jpg", quality=90)
    print("preview saved")


if __name__ == "__main__":
    main()
