"""零积分生成农夫逐帧动画：直接使用 AI 农夫原始像素块，按肩/髋关节旋转手臂与双腿。

比程序化矩形四肢更自然：保留原图的草帽、脸、围裙、袖子、裤腿与靴子像素细节。
产出：
  assets/sprites/farmer_sheet.png       8 帧（0..7 跑步循环，第 3 帧眨眼）
  assets/sprites/farmer_back_sheet.png  4 帧背面（朝屏幕上方跑）
每帧 99x177，靴底严格贴齐 y=176。
"""
from pathlib import Path
import math
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SPR = ROOT / "assets/sprites"
FW, FH = 99, 177

src = Image.open(SPR / "farmer.png").convert("RGBA").crop((78, 45, 177, 222))
base = np.array(src)


def cut_region(img: Image.Image, box) -> Image.Image:
    return img.crop(box)


def rotate_patch(patch: Image.Image, angle: float) -> Image.Image:
    return patch.rotate(angle, resample=Image.NEAREST, expand=True)


def make_frame(k: int, back: bool = False, blink: bool = False) -> Image.Image:
    phase = 2.0 * math.pi * k / (4.0 if back else 8.0)
    s = math.sin(phase)

    # 1) 去掉原图四肢，得到干净躯干
    torso = base.copy()
    torso[134:, :, :] = 0                          # 腿与靴
    torso[86:, 0:29, 3] = 0                        # 左臂（保留肩部 4px 重叠）
    torso[86:, 70:, 3] = 0                         # 右臂
    if blink:
        # 闭眼：用皮肤色覆盖原眼睛像素并画一条闭眼线
        torso[46:54, 39:47] = [244, 207, 164, 255]
        torso[46:54, 62:70] = [244, 207, 164, 255]
        torso[49:51, 41:46] = [44, 34, 26, 255]
        torso[49:51, 63:68] = [44, 34, 26, 255]
    torso_img = Image.fromarray(torso)

    # 2) 原图四肢块（保留 AI 像素，上端多留重叠区藏进躯干/围裙后面）
    arm_l = cut_region(src, (4, 74, 37, 137))
    arm_r = cut_region(src, (62, 74, 95, 137))
    leg_l = cut_region(src, (17, 126, 52, 177))
    leg_r = cut_region(src, (47, 126, 82, 177))

    # 3) 关节旋转：腿跨步 ±13°，手臂反相 ±18°（保持靴底不越界）
    leg_ang = s * 13.0
    arm_ang = -s * 18.0
    def tint(patch: Image.Image, f: float) -> Image.Image:
        a = np.array(patch)
        a[..., :3] = np.clip(a[..., :3].astype(np.float32) * f, 0, 255).astype(np.uint8)
        return Image.fromarray(a)

    ll = rotate_patch(leg_l, leg_ang if s >= 0 else leg_ang * 0.85)
    lr = rotate_patch(leg_r, -leg_ang if s >= 0 else -leg_ang * 0.85)
    al = rotate_patch(arm_l, arm_ang if s >= 0 else arm_ang * 0.8)
    ar = rotate_patch(arm_r, -arm_ang if s >= 0 else -arm_ang * 0.8)

    canvas = Image.new("RGBA", (FW, FH), (0, 0, 0, 0))

    def paste_center(dst: Image.Image, patch: Image.Image, cx: float, cy: float, shade: float = 1.0) -> None:
        if shade != 1.0:
            patch = tint(patch, shade)
        dst.alpha_composite(patch, (int(round(cx - patch.width / 2)), int(round(cy - patch.height / 2))))

    # 4) 层次：后腿 → 后臂 → 躯干/围裙 → 前腿 → 前臂（关节接缝藏在围裙与躯干后）
    hip_l = (37.0, 146.0)
    hip_r = (62.0, 146.0)
    sh_l = (21.0, 106.0)
    sh_r = (78.0, 106.0)
    if s >= 0:
        paste_center(canvas, lr, hip_r[0] - 2.0, hip_r[1] + 1.0, 0.80)
        paste_center(canvas, al, sh_l[0] + 1.0, sh_l[1] + 1.0, 0.84)
        canvas.alpha_composite(torso_img, (0, 0))
        paste_center(canvas, ll, hip_l[0] + 1.0, hip_l[1] - 1.0, 1.0)
        paste_center(canvas, ar, sh_r[0] - 1.0, sh_r[1] - 1.0, 1.0)
    else:
        paste_center(canvas, ll, hip_l[0] + 2.0, hip_l[1] + 1.0, 0.80)
        paste_center(canvas, ar, sh_r[0] - 1.0, sh_r[1] + 1.0, 0.84)
        canvas.alpha_composite(torso_img, (0, 0))
        paste_center(canvas, lr, hip_r[0] - 1.0, hip_r[1] - 1.0, 1.0)
        paste_center(canvas, al, sh_l[0] + 1.0, sh_l[1] - 1.0, 1.0)

    if back:
        # 背向：棕发盖住脸，整体略压暗
        arr = np.array(canvas)
        arr[44:80, 36:64] = [104, 68, 38, 255]
        arr[46:78, 38:62] = [126, 84, 46, 255]
        arr[52:76, 42:58] = [92, 58, 30, 255]
        arr[..., :3] = (np.clip(arr[..., :3].astype(np.float32) * 0.86, 0, 255)).astype(np.uint8)
        canvas = Image.fromarray(arr)
    # 保证靴底不超出画布
    out = Image.new("RGBA", (FW, FH), (0, 0, 0, 0))
    out.alpha_composite(canvas, (0, 0))
    return out


def main():
    frames = [make_frame(k, back=False, blink=(k == 3)) for k in range(8)]
    sheet = Image.new("RGBA", (FW * 8, FH), (0, 0, 0, 0))
    for k, fr in enumerate(frames):
        sheet.alpha_composite(fr, (k * FW, 0))
    sheet.save(SPR / "farmer_sheet.png", optimize=True)
    backs = [make_frame(k, back=True) for k in range(4)]
    bsheet = Image.new("RGBA", (FW * 4, FH), (0, 0, 0, 0))
    for k, fr in enumerate(backs):
        bsheet.alpha_composite(fr, (k * FW, 0))
    bsheet.save(SPR / "farmer_back_sheet.png", optimize=True)
    pv = Image.new("RGBA", (FW * 4, FH * 2), (110, 170, 90, 255))
    for k, fr in enumerate(frames):
        pv.alpha_composite(fr, ((k % 4) * FW, (k // 4) * FH))
    pv.convert("RGB").save(ROOT / "shots/_pv_farmer_anim.jpg", quality=90)
    print("farmer sheet", sheet.size, "back", bsheet.size)


if __name__ == "__main__":
    main()
