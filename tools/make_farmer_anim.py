"""用 AI 侧面/正面/背面跑姿精灵生成农夫四方向逐帧跑动表。

源图：assets/raw_gen/sprite_farmer_run_side.png、sprite_farmer_run_front.png、
sprite_farmer_run_back.png（洋红底，16-bit JRPG 像素风，与基准图一致）。
产出：
  assets/sprites/farmer_sheet.png        8 帧侧面（左右朝向由水平镜像实现）
  assets/sprites/farmer_front_sheet.png  8 帧正面（朝屏幕下方跑）
  assets/sprites/farmer_back_sheet.png   4 帧背面（朝屏幕上方跑）

动画采用「髋部固定 + 脚端前后剪切与抬升」的 2D 像素跑动形变：
保留 AI 原始像素块与上半身轮廓，髋部零位移与围裙无缝衔接，脚底不越出画布，
避免刚体旋转造成的关节断裂与碎片。
"""
from pathlib import Path
import math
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
    x0, x1, y0, y1 = int(xs.min()), int(xs.max()), int(ys.min()), int(ys.max())
    crop = im.crop((x0, y0, x1 + 1, y1 + 1))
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


def split_legs(base: Image.Image, hip_y: int, split_x: int):
    """按位置与绿色围裙判据把双腿从完整精灵中分离，保持原始像素。"""
    a = np.array(base)
    alpha = a[..., 3] > 0
    green = is_apron_green(a[..., :3])
    yy = np.arange(FH)[:, None]
    xx = np.arange(FW)[None, :]
    leg_zone = alpha & (yy >= hip_y) & ~green
    back = leg_zone & (xx < split_x)
    front = leg_zone & (xx >= split_x)

    def to_img(mask):
        p = np.zeros_like(a)
        p[mask] = a[mask]
        return Image.fromarray(p, "RGBA")

    torso = np.zeros_like(a)
    torso[alpha & ~leg_zone] = a[alpha & ~leg_zone]
    return to_img(back), to_img(front), Image.fromarray(torso, "RGBA")


def shear_leg(leg: Image.Image, hip_y: int, dx_amp: float, lift: float, s: float) -> Image.Image:
    """髋部固定，脚端水平摆动 dx_amp*s 并抬升 lift*max(0,s)；最近邻保硬边。"""
    src = np.array(leg)
    dst = np.zeros_like(src)
    ys, xs = np.where(src[..., 3] > 0)
    if len(xs) == 0:
        return leg
    t = np.clip((ys - hip_y) / float(FH - hip_y), 0.0, 1.0)
    dx = np.rint(dx_amp * s * t).astype(np.int32)
    dy = -np.rint(lift * max(0.0, s) * (t ** 2)).astype(np.int32)
    nx = np.clip(xs + dx, 0, FW - 1)
    ny = np.clip(ys + dy, 0, FH - 1)
    dst[ny, nx] = src[ys, xs]
    return Image.fromarray(dst, "RGBA")


def shade(patch: Image.Image, factor: float) -> Image.Image:
    a = np.array(patch)
    a[..., :3] = np.clip(a[..., :3].astype(np.float32) * factor, 0, 255).astype(np.uint8)
    return Image.fromarray(a, "RGBA")


def make_frame(parts, cfg: dict, k: int, frames: int) -> Image.Image:
    phase = 2.0 * math.pi * k / frames
    s = math.sin(phase)
    hip_y = cfg["hip_y"]
    dx = cfg["dx"]
    lift = cfg["lift"]
    bounce = int(round(abs(s) * 2.0))

    leg_back = shear_leg(parts["back"], hip_y, -dx, lift, s)
    leg_front = shear_leg(parts["front"], hip_y, dx, lift, -s)
    # 后腿背光压暗，交替前后层次随跨步相位切换
    if s >= 0:
        leg_back = shade(leg_back, 0.82)
        layers = [leg_back, parts["torso"], leg_front]
    else:
        leg_front = shade(leg_front, 0.82)
        layers = [leg_front, parts["torso"], leg_back]

    canvas = Image.new("RGBA", (FW, FH), (0, 0, 0, 0))
    for p in layers:
        canvas.alpha_composite(p)
    if bounce:
        shifted = Image.new("RGBA", (FW, FH), (0, 0, 0, 0))
        shifted.alpha_composite(canvas, (0, -bounce))
        canvas = shifted
    return canvas


SIDE_CFG = {"hip_y": 128, "split_x": 56, "dx": 9.0, "lift": 4.0}
FRONT_CFG = {"hip_y": 132, "split_x": 54, "dx": 8.0, "lift": 4.0}
BACK_CFG = {"hip_y": 140, "split_x": 54, "dx": 8.0, "lift": 4.0}


def main():
    side = load_base("sprite_farmer_run_side.png")
    front = load_base("sprite_farmer_run_front.png")
    back = load_base("sprite_farmer_run_back.png")
    def as_parts(triple):
        b, f, t = triple
        return {"back": b, "front": f, "torso": t}

    side_parts = as_parts(split_legs(side, SIDE_CFG["hip_y"], SIDE_CFG["split_x"]))
    front_parts = as_parts(split_legs(front, FRONT_CFG["hip_y"], FRONT_CFG["split_x"]))
    back_parts = as_parts(split_legs(back, BACK_CFG["hip_y"], BACK_CFG["split_x"]))

    frames = [make_frame(side_parts, SIDE_CFG, k, 8) for k in range(8)]
    sheet = Image.new("RGBA", (FW * 8, FH), (0, 0, 0, 0))
    for k, fr in enumerate(frames):
        sheet.alpha_composite(fr, (k * FW, 0))
    sheet.save(SPR / "farmer_sheet.png", optimize=True)

    fframes = [make_frame(front_parts, FRONT_CFG, k, 8) for k in range(8)]
    fsheet = Image.new("RGBA", (FW * 8, FH), (0, 0, 0, 0))
    for k, fr in enumerate(fframes):
        fsheet.alpha_composite(fr, (k * FW, 0))
    fsheet.save(SPR / "farmer_front_sheet.png", optimize=True)

    bframes = [make_frame(back_parts, BACK_CFG, k, 4) for k in range(4)]
    bsheet = Image.new("RGBA", (FW * 4, FH), (0, 0, 0, 0))
    for k, fr in enumerate(bframes):
        bsheet.alpha_composite(fr, (k * FW, 0))
    bsheet.save(SPR / "farmer_back_sheet.png", optimize=True)

    pv = Image.new("RGBA", (FW * 8 + 40, FH * 3 + 80), (128, 200, 56, 255))
    for k, fr in enumerate(frames):
        pv.alpha_composite(fr, (20 + k * FW, 20))
    for k, fr in enumerate(fframes):
        pv.alpha_composite(fr, (20 + k * FW, FH + 40))
    for k, fr in enumerate(bframes):
        pv.alpha_composite(fr, (20 + k * FW, FH * 2 + 60))
    pv.convert("RGB").save(SHOTS / "_pv_farmer_anim.jpg", quality=92)
    print("farmer sheet", sheet.size, "front", fsheet.size, "back", bsheet.size)


if __name__ == "__main__":
    main()
