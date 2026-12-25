"""生成农夫四方向真逐帧跑动表（AI 多相位 + 四肢镜像重排）。

源图（assets/raw_gen/，洋红底 16-bit JRPG 像素风）：
  侧面跨步 sprite_farmer_run_side.png、侧面腾空 sprite_farmer_run_side_c.png
  正面跨步/反相 sprite_farmer_run_front.png / sprite_farmer_run_front_b.png
  背面跨步/反相 sprite_farmer_run_back.png / sprite_farmer_run_back_b.png

侧面反相跨步由 AI 跨步原图的四肢像素块水平镜像互换得到：不旋转、不切割斜线，
保留 AI 原始像素块，靴尖与拳头方向随镜像自然反转，髋/肩接缝被围裙与袖口覆盖。
产出：
  assets/sprites/farmer_sheet.png        8 帧侧面（跨步A → 腾空 → 反相跨步B → 腾空）
  assets/sprites/farmer_front_sheet.png  8 帧正面（跨步A ↔ 反相跨步B，含抬脚）
  assets/sprites/farmer_back_sheet.png   8 帧背面（跨步A ↔ 反相跨步B）
每帧 108x180，靴底锚点统一，与 world.gd 的 FARMER_FW/FARMER_FH 对应。
"""
from pathlib import Path
import sys
import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from process_pending_assets import key_magenta, normalize

ROOT = Path(__file__).resolve().parent.parent
RAW = ROOT / "assets" / "raw_gen"
SPR = ROOT / "assets" / "sprites"
SHOTS = ROOT / "shots"
FW, FH = 108, 180


def load_base(name: str) -> Image.Image:
    """抠洋红 → 等比缩放到统一高度 → 2px 硬边 + 16 级色阶 → 脚底贴齐画布底部。"""
    im = key_magenta(RAW / name)
    scale = (FH - 4) / im.height
    im = im.resize((max(1, int(round(im.width * scale))), FH - 4), Image.LANCZOS)
    im = normalize(im)
    a = np.array(im.convert("RGBA"))
    a[..., 3] = np.where(a[..., 3] > 100, 255, 0).astype(np.uint8)
    im = Image.fromarray(a, "RGBA")
    ys, xs = np.where(a[..., 3] > 0)
    crop = im.crop((int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1))
    s = min(FW / crop.width, FH / crop.height)
    nw, nh = int(round(crop.width * s)), int(round(crop.height * s))
    crop = crop.resize((nw, nh), Image.NEAREST)
    canvas = Image.new("RGBA", (FW, FH), (0, 0, 0, 0))
    canvas.alpha_composite(crop, ((FW - nw) // 2, FH - nh))
    return canvas


def is_apron_green(rgb: np.ndarray) -> np.ndarray:
    r = rgb[..., 0].astype(np.int16)
    g = rgb[..., 1].astype(np.int16)
    b = rgb[..., 2].astype(np.int16)
    return (g > r + 24) & (g > b + 24)


def _mask(a: np.ndarray, x0: int, y0: int, x1: int, y1: int, exclude_green: bool = False) -> np.ndarray:
    yy = np.arange(FH)[:, None]
    xx = np.arange(FW)[None, :]
    m = (xx >= x0) & (xx < x1) & (yy >= y0) & (yy < y1) & (a[..., 3] > 0)
    if exclude_green:
        m &= ~is_apron_green(a[..., :3])
    return m


def _layer(a: np.ndarray, mask: np.ndarray, flip: bool = False) -> Image.Image:
    out = np.zeros_like(a)
    out[mask] = a[mask]
    if flip:
        out = out[:, ::-1]
    return Image.fromarray(out, "RGBA")


def swap_limbs(base: Image.Image, hip_y: int, split_x: int,
               arm_y0: int, arm_y1: int, arm_x0: int, arm_x1: int) -> Image.Image:
    """把四肢像素块水平镜像后左右互换，生成反相跨步帧。"""
    a = np.array(base)
    torso_mask = (a[..., 3] > 0) & ~(
        _mask(a, 0, hip_y, FW, FH, True)
        | _mask(a, 0, arm_y0, arm_x0, arm_y1)
        | _mask(a, arm_x1, arm_y0, FW, arm_y1)
    )
    leg_l = _layer(a, _mask(a, 0, hip_y, split_x, FH, True), flip=True)
    leg_r = _layer(a, _mask(a, split_x, hip_y, FW, FH, True), flip=True)
    arm_l = _layer(a, _mask(a, 0, arm_y0, arm_x0, arm_y1), flip=True)
    arm_r = _layer(a, _mask(a, arm_x1, arm_y0, FW, arm_y1), flip=True)
    torso = _layer(a, torso_mask)

    out = Image.new("RGBA", (FW, FH), (0, 0, 0, 0))
    # 后腿 → 后臂 → 躯干（遮住髋/肩接缝）→ 前腿 → 前臂
    out.alpha_composite(leg_r)
    out.alpha_composite(arm_r)
    out.alpha_composite(torso)
    out.alpha_composite(leg_l)
    out.alpha_composite(arm_l)
    return out


def shift(img: Image.Image, dy: int) -> Image.Image:
    if dy == 0:
        return img
    out = Image.new("RGBA", (FW, FH), (0, 0, 0, 0))
    out.alpha_composite(img, (0, dy))
    return out


def build_sheet(keys: list, path: Path) -> Image.Image:
    sheet = Image.new("RGBA", (FW * len(keys), FH), (0, 0, 0, 0))
    for k, im in enumerate(keys):
        sheet.alpha_composite(im, (k * FW, 0))
    sheet.save(path, optimize=True)
    return sheet


def main():
    side = load_base("sprite_farmer_run_side.png")
    side_air = load_base("sprite_farmer_run_side_c.png")
    front = load_base("sprite_farmer_run_front.png")
    front_b = load_base("sprite_farmer_run_front_b.png")
    back = load_base("sprite_farmer_run_back.png")
    back_b = load_base("sprite_farmer_run_back_b.png")

    side_opp = swap_limbs(side, hip_y=126, split_x=56, arm_y0=80, arm_y1=132, arm_x0=36, arm_x1=72)
    # 8 帧侧面：跨步A(0,1) → 腾空(2,3) → 反相跨步B(4,5) → 腾空(6,7)
    side_frames = [
        shift(side, 0), shift(side, -2),
        shift(side_air, -2), shift(side_air, -4),
        shift(side_opp, 0), shift(side_opp, -2),
        shift(side_air, -2), shift(side_air, -4),
    ]
    # 8 帧正面 / 背面：真实 AI 不同跨步相位交替 + 腾空弹跳
    front_frames = [
        shift(front, 0), shift(front, -2), shift(front_b, -2), shift(front_b, -4),
        shift(front, 0), shift(front, -2), shift(front_b, -2), shift(front_b, -4),
    ]
    back_frames = [
        shift(back, 0), shift(back, -2), shift(back_b, -2), shift(back_b, -4),
        shift(back, 0), shift(back, -2), shift(back_b, -2), shift(back_b, -4),
    ]

    build_sheet(side_frames, SPR / "farmer_sheet.png")
    build_sheet(front_frames, SPR / "farmer_front_sheet.png")
    build_sheet(back_frames, SPR / "farmer_back_sheet.png")

    pv = Image.new("RGBA", (FW * 8 + 40, FH * 3 + 80), (128, 200, 56, 255))
    for row, frames in enumerate((side_frames, front_frames, back_frames)):
        for k, fr in enumerate(frames):
            pv.alpha_composite(fr, (20 + k * FW, 20 + row * (FH + 20)))
    pv.convert("RGB").save(SHOTS / "_pv_farmer_anim.jpg", quality=92)
    print("side/front/back sheets", (FW * 8, FH))


if __name__ == "__main__":
    main()
