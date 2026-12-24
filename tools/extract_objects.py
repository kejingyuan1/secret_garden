"""从四季底图拆出可移动物件精灵，并生成回填草地后的干净底图（零积分、纯本地图像处理）。

产出：
  assets/objects/<season>_bed.png / _pond.png / _tree.png  —— 带透明通道的独立物件
  assets/art/base_<season>.jpg                            —— 物件原位已回填草地的基础层
  assets/objects/manifest.json                            —— 物件世界尺寸与锚点

默认布局下，把物件放回原位可 100% 还原原始画面；移动物件后露出的洞是同图采样的草地纹理。
"""
import json
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage

ROOT = Path(__file__).resolve().parent.parent
ART = ROOT / "assets/art"
OBJ = ROOT / "assets/objects"
OBJ.mkdir(parents=True, exist_ok=True)

GARDEN_X, GARDEN_Y, GARDEN_W, GARDEN_H = 392.0, 42.0, 1492.0, 995.0
TEX_W, TEX_H = 2496, 1664
SX, SY = TEX_W / GARDEN_W, TEX_H / GARDEN_H

def w2t(x, y):
    return (x - GARDEN_X) * SX, (y - GARDEN_Y) * SY

def t2w(x, y):
    return x / SX + GARDEN_X, y / SY + GARDEN_Y

def rect_w2t(x0, y0, x1, y1):
    a, b = w2t(x0, y0), w2t(x1, y1)
    return int(round(a[0])), int(round(a[1])), int(round(b[0])), int(round(b[1]))

def feather_mask(mask: np.ndarray, radius: float = 3.0) -> np.ndarray:
    m = mask.astype(np.float32)
    return np.clip(ndimage.gaussian_filter(m, radius), 0.0, 1.0)

def rounded_rect_mask(h: int, w: int, pad: int = 3, feather: float = 2.0) -> np.ndarray:
    yy, xx = np.mgrid[0:h, 0:w]
    m = ((xx >= pad) & (xx < w - pad) & (yy >= pad) & (yy < h - pad)).astype(float)
    return feather_mask(m, feather)

def ellipse_mask(h: int, w: int, rx: float, ry: float, feather: float = 3.0) -> np.ndarray:
    yy, xx = np.mgrid[0:h, 0:w]
    cx, cy = w / 2.0, h / 2.0
    d = ((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2
    return feather_mask((d <= 1.0).astype(float), feather)

def tree_mask(rgb: np.ndarray, seed_xy: tuple) -> np.ndarray:
    """按颜色分割樱花树冠 + 中央树干，排除背景木篱笆与草地。"""
    h, w = rgb.shape[:2]
    r, g, b = rgb[..., 0].astype(int), rgb[..., 1].astype(int), rgb[..., 2].astype(int)
    pink = (r > 150) & (b > 105) & (r > g + 22) & (b > g + 5)
    yy, xx = np.mgrid[0:h, 0:w]
    cx = seed_xy[1]
    trunk = (r > 65) & (r < 175) & (g > 30) & (g < 115) & (b < 85) & (r > g + 18) \
        & (np.abs(xx - cx) < 62) & (yy > h * 0.52)
    foliage = pink | trunk
    lab, _ = ndimage.label(foliage)
    sy, sx = seed_xy
    window = lab[max(0, sy - 60):sy + 60, max(0, sx - 60):sx + 60]
    vals, cnts = np.unique(window[window > 0], return_counts=True)
    if len(vals) == 0:
        return np.zeros(rgb.shape[:2], float)
    target = int(vals[np.argmax(cnts)])
    core = (lab == target)
    core = ndimage.binary_dilation(core, iterations=2)
    core = ndimage.binary_fill_holes(core)
    return feather_mask(core.astype(float), 1.5)

def grass_tile_for(season: str) -> np.ndarray:
    """从该季底图自动挑最纯净的 128x128 草地纹理块。"""
    im = np.array(Image.open(ROOT / "art_src" / f"garden_{season}.png").convert("RGB")).astype(float)
    r, g, b = im[..., 0], im[..., 1], im[..., 2]
    green = (g > r * 1.15) & (g > b * 1.25) & (g > 100) & (g < 235) & (r < 180)
    best, bx, by = -1.0, 0, 0
    for y in range(0, TEX_H - 128, 64):
        for x in range(0, TEX_W - 128, 64):
            s = float(green[y:y + 128, x:x + 128].mean())
            if s > best:
                best, bx, by = s, x, y
    return im[by:by + 128, bx:bx + 128].astype(np.uint8)

def synthesize_grass(rgb: np.ndarray, tile: np.ndarray, holes: list, feather: float = 10.0) -> np.ndarray:
    """用同图采样的草地纹理块镜像平铺填充洞，边缘做羽化过渡。"""
    h, w = rgb.shape[:2]
    # 平铺草地纹理（镜像交替，减少重复感）
    th, tw = tile.shape[:2]
    big = np.empty((h, w, 3), np.uint8)
    for y in range(0, h, th):
        for x in range(0, w, tw):
            t = tile
            if (x // tw + y // th) % 2 == 1:
                t = t[:, ::-1]
            if (y // th) % 2 == 1:
                t = t[::-1]
            big[y:y + th, x:x + tw] = t[:min(th, h - y), :min(tw, w - x)]
    hole = np.zeros((h, w), np.float32)
    for (x0, y0, x1, y1, m) in holes:
        hh, ww = y1 - y0, x1 - x0
        hole[y0:y1, x0:x1] = np.maximum(hole[y0:y1, x0:x1], m)
    a = np.clip(ndimage.gaussian_filter(hole, feather), 0.0, 1.0)[..., None]
    out = rgb.astype(np.float32) * (1.0 - a) + big.astype(np.float32) * a
    return np.clip(out, 0, 255).astype(np.uint8)

def trim_rgba(rgba: np.ndarray, pad: int = 2):
    a = rgba[..., 3]
    ys, xs = np.where(a > 12)
    if len(xs) == 0:
        return rgba, 0, 0
    x0, x1 = max(0, int(xs.min()) - pad), min(rgba.shape[1], int(xs.max()) + pad)
    y0, y1 = max(0, int(ys.min()) - pad), min(rgba.shape[0], int(ys.max()) + pad)
    return rgba[y0:y1, x0:x1], x0, y0

def pond_raw_mask(roi: np.ndarray) -> np.ndarray:
    """池塘原始连通域（未做开运算），用于把基础层里的石边彻底清干净。"""
    r, g, b = roi[..., 0].astype(int), roi[..., 1].astype(int), roi[..., 2].astype(int)
    water = (b > r + 25) & (b >= g - 10)
    grey = (np.maximum(np.maximum(r, g), b) - np.minimum(np.minimum(r, g), b) < 55) & (r > 70) & (r < 230)
    tan_stone = (r > 120) & (r <= g + 45) & (r >= b + 20) & (g >= b + 10) & (r < 230)
    dark = (r < 95) & (g < 95) & (b < 95)
    mask = water | grey | tan_stone | dark
    lab, _ = ndimage.label(mask)
    seed = lab[roi.shape[0] // 2, roi.shape[1] // 2]
    if seed <= 0:
        return np.zeros(roi.shape[:2], bool)
    core = ndimage.binary_fill_holes(lab == seed)
    return ndimage.binary_dilation(core, iterations=4)


def pond_core_mask(roi: np.ndarray) -> np.ndarray:
    """精确分割池塘（水面 + 石围边 + 睡莲），排除草地/花丛/木栅栏。"""
    r, g, b = roi[..., 0].astype(int), roi[..., 1].astype(int), roi[..., 2].astype(int)
    water = (b > r + 25) & (b >= g - 10)
    grey = (np.maximum(np.maximum(r, g), b) - np.minimum(np.minimum(r, g), b) < 55) & (r > 70) & (r < 230)
    tan_stone = (r > 120) & (r <= g + 45) & (r >= b + 20) & (g >= b + 10) & (r < 230)
    dark = (r < 95) & (g < 95) & (b < 95)
    mask = water | grey | tan_stone | dark
    lab, _ = ndimage.label(mask)
    seed = lab[roi.shape[0] // 2, roi.shape[1] // 2]
    if seed <= 0:
        return np.zeros(roi.shape[:2], bool)
    core = ndimage.binary_fill_holes(lab == seed)
    core = ndimage.binary_opening(core, iterations=4)   # 去掉伸出的草叶毛刺
    core = ndimage.binary_closing(core, iterations=3)
    core = ndimage.binary_fill_holes(core)
    lab2, _ = ndimage.label(core)
    vals, cnts = np.unique(lab2[lab2 > 0], return_counts=True)
    if len(vals) == 0:
        return np.zeros(roi.shape[:2], bool)
    core = lab2 == vals[np.argmax(cnts)]
    return ndimage.binary_dilation(core, iterations=2)


def fence_front_mask(rgb: np.ndarray) -> np.ndarray:
    """从底图最下沿抠出木栅栏（只保留木桩/横栏与深色描边），其余透明。"""
    r, g, b = rgb[..., 0].astype(int), rgb[..., 1].astype(int), rgb[..., 2].astype(int)
    wood = (r > 115) & (g > 55) & (b < 110) & (r > g + 22) & (g > b + 8)
    outline = (r < 110) & (g < 80) & (b < 60) & (r > g + 8)
    core = ndimage.binary_dilation(wood | outline, iterations=1)
    core = ndimage.binary_fill_holes(core)
    return feather_mask(core.astype(float), 1.2)


def main():
    manifest = {"garden": {"x": GARDEN_X, "y": GARDEN_Y, "w": GARDEN_W, "h": GARDEN_H}, "seasons": {}}
    bed_cols = [958.7, 1142.8, 1326.9]
    bed_rows = [465.4, 610.1, 755.9]
    # 木框世界半宽/半高（从春景实测）
    BED_HW, BED_HH = 79.2, 55.0
    POND_CX, POND_CY, POND_HW, POND_HH = 1635.2, 795.2, 170.0, 125.0
    TREE_CX, TREE_X0, TREE_X1, TREE_Y0, TREE_Y1 = 1622.0, 1432.0, 1812.0, 42.0, 360.0

    tree_alpha_ref = None
    pond_alpha_ref = None
    for season in ["spring", "summer", "autumn", "winter"]:
        rgb = np.array(Image.open(ROOT / "art_src" / f"garden_{season}.png").convert("RGB"))
        tile = grass_tile_for(season)
        holes = []

        # 1) 菜畦精灵：裁第一块，四季各自取色
        bx0, by0, bx1, by1 = rect_w2t(bed_cols[0] - BED_HW, bed_rows[0] - BED_HH,
                                      bed_cols[0] + BED_HW, bed_rows[0] + BED_HH)
        bed_rgb = rgb[by0:by1, bx0:bx1]
        bed_a = (rounded_rect_mask(bed_rgb.shape[0], bed_rgb.shape[1], 3, 2.0) * 255).astype(np.uint8)
        bed_rgba = np.dstack([bed_rgb, bed_a])
        bed_rgba, bed_ox, bed_oy = trim_rgba(bed_rgba, 1)
        Image.fromarray(bed_rgba).save(OBJ / f"{season}_bed.png", optimize=True)
        bed_w = bed_rgba.shape[1] / SX
        bed_h = bed_rgba.shape[0] / SY

        # 每块菜畦在基础层里的洞
        for cx in bed_cols:
            for cy in bed_rows:
                hx0, hy0, hx1, hy1 = rect_w2t(cx - BED_HW - 3, cy - BED_HH - 3, cx + BED_HW + 3, cy + BED_HH + 3)
                m = rounded_rect_mask(hy1 - hy0, hx1 - hx0, 1, 1.0)
                holes.append((hx0, hy0, hx1, hy1, m))

        # 2) 鱼池精灵：精确连通域轮廓（四季共用春景轮廓，避免椭圆切边与残留）
        px0, py0, px1, py1 = rect_w2t(POND_CX - POND_HW, POND_CY - POND_HH,
                                      POND_CX + POND_HW, POND_CY + POND_HH)
        pond_rgb = rgb[py0:py1, px0:px1]
        if pond_alpha_ref is None:
            pond_alpha_ref = pond_core_mask(pond_rgb)
            pond_hole_ref = pond_raw_mask(pond_rgb)
        pond_core = pond_alpha_ref
        pond_a = (feather_mask(pond_core.astype(float), 1.2) * 255).astype(np.uint8)
        pond_rgba = np.dstack([pond_rgb, pond_a])
        pond_rgba, pond_ox, pond_oy = trim_rgba(pond_rgba, 1)
        Image.fromarray(pond_rgba).save(OBJ / f"{season}_pond.png", optimize=True)
        pond_w = pond_rgba.shape[1] / SX
        pond_h = pond_rgba.shape[0] / SY
        # 基础层回填范围比精灵再外扩 8px，彻底清掉石边残留
        hole_pond = ndimage.binary_dilation(pond_hole_ref, iterations=12).astype(np.float32)
        holes.append((px0, py0, px1, py1, hole_pond))

        # 3) 樱花树精灵：颜色连通域分割（含树干）
        tx0, ty0, tx1, ty1 = rect_w2t(TREE_X0, TREE_Y0, TREE_X1, TREE_Y1)
        tree_rgb = rgb[ty0:ty1, tx0:tx1]
        seed = (int((250 - TREE_Y0) * SY), int((TREE_CX - TREE_X0) * SX))
        if tree_alpha_ref is None:
            tree_alpha_ref = (tree_mask(tree_rgb, seed) * 255).astype(np.uint8)
        tree_a = tree_alpha_ref
        tree_rgba = np.dstack([tree_rgb, tree_a])
        tree_rgba, tree_ox, tree_oy = trim_rgba(tree_rgba, 2)
        Image.fromarray(tree_rgba).save(OBJ / f"{season}_tree.png", optimize=True)
        tree_w = tree_rgba.shape[1] / SX
        tree_h = tree_rgba.shape[0] / SY
        full_tree_a = np.zeros((ty1 - ty0, tx1 - tx0), np.float32)
        full_tree_a[tree_oy:tree_oy + tree_rgba.shape[0], tree_ox:tree_ox + tree_rgba.shape[1]] = tree_rgba[..., 3] / 255.0
        full_tree_a = ndimage.binary_dilation(full_tree_a > 0.3, iterations=6).astype(np.float32)
        holes.append((tx0, ty0, tx1, ty1, full_tree_a))

        # 4) 底部前景栅栏：单独抠出，供 Y 排序遮挡人物
        fx0, fy0, fx1, fy1 = rect_w2t(GARDEN_X, 915.0, GARDEN_X + GARDEN_W, 1005.0)
        fy1 = min(fy1, TEX_H)
        fence_rgb = rgb[fy0:fy1, fx0:fx1]
        fence_a = (fence_front_mask(fence_rgb) * 255).astype(np.uint8)
        Image.fromarray(np.dstack([fence_rgb, fence_a])).save(ART / f"fence_front_{season}.png", optimize=True)
        hole_f = np.ones((fy1 - fy0, fx1 - fx0), np.float32)
        gx0, _, gx1, _ = rect_w2t(1100.0, 0.0, 1208.0, 0.0)   # 保留南门石板通道
        hole_f[:, max(0, gx0 - fx0):max(0, gx1 - fx0)] = 0.0
        holes.append((fx0, fy0, fx1, fy1, hole_f))
        fence_world_y = fy0 / SY + GARDEN_Y

        # 5) 干净基础层
        base = synthesize_grass(rgb, tile, holes, 9.0)
        Image.fromarray(base).save(ART / f"base_{season}.jpg", quality=92, optimize=True)

        def off(ox, oy, cw, ch, tw_, th_):
            # 裁剪后精灵中心相对名义中心的偏移（世界坐标）
            return [round((ox + tw_ / 2 - cw / 2) / SX, 2), round((oy + th_ / 2 - ch / 2) / SY, 2)]
        manifest["seasons"][season] = {
            "bed": {"w": round(bed_w, 2), "h": round(bed_h, 2),
                    "offset": off(bed_ox, bed_oy, bx1 - bx0, by1 - by0, bed_rgba.shape[1], bed_rgba.shape[0])},
            "pond": {"w": round(pond_w, 2), "h": round(pond_h, 2),
                     "offset": off(pond_ox, pond_oy, px1 - px0, py1 - py0, pond_rgba.shape[1], pond_rgba.shape[0])},
            "tree": {"w": round(tree_w, 2), "h": round(tree_h, 2),
                     "offset": off(tree_ox, tree_oy, tx1 - tx0, ty1 - ty0, tree_rgba.shape[1], tree_rgba.shape[0])},
            "fence_front": {"y": round(fence_world_y, 2), "h": round((fy1 - fy0) / SY, 2)},
        }
        print(season, "bed", round(bed_w, 1), round(bed_h, 1),
              "pond", round(pond_w, 1), round(pond_h, 1),
              "tree", round(tree_w, 1), round(tree_h, 1))

    (OBJ / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    # 复原预览（默认布局：把精灵放回原位）
    spring = np.array(Image.open(ART / "base_spring.jpg").convert("RGB"))
    for cx in bed_cols:
        for cy in bed_rows:
            sp = np.array(Image.open(OBJ / "spring_bed.png").convert("RGBA"))
            x0, y0, _, _ = rect_w2t(cx - BED_HW, cy - BED_HH, cx + BED_HW, cy + BED_HH)
            x0, y0 = x0 + bed_ox, y0 + bed_oy
            h, w = sp.shape[:2]
            a = sp[..., 3:4].astype(float) / 255.0
            spring[y0:y0 + h, x0:x0 + w] = (spring[y0:y0 + h, x0:x0 + w] * (1 - a) + sp[..., :3] * a).astype(np.uint8)
    Image.fromarray(spring).resize((1000, 667)).save(ROOT / "shots/_pv_restore.jpg", quality=88)
    print("DONE")

if __name__ == "__main__":
    main()
