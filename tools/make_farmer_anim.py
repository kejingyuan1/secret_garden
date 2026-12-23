"""零积分生成带迈腿、甩手、眨眼、背面视角的农夫动画精灵表。

保留 AI 农夫贴图的草帽/脸/围裙质感，拆掉静态手臂与腿，逐帧程序化绘制四肢：
  assets/sprites/farmer_sheet.png       8 帧跑步/站立/眨眼（每帧 99x177，脚底对齐 y=176）
  assets/sprites/farmer_back_sheet.png  4 帧背向跑（朝屏幕上方移动时使用）
"""
from pathlib import Path
import math
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SPR = ROOT / "assets/sprites"
FW, FH = 99, 177

src = Image.open(SPR / "farmer.png").convert("RGBA").crop((78, 45, 177, 222))
base = np.array(src).copy()

# 拆掉静态手臂与腿，仅保留草帽/头/围裙躯干
upper = base.copy()
upper[132:, :, 3] = 0                     # 腿与靴
upper[82:, 0:33, 3] = 0                   # 左臂
upper[82:, 66:, 3] = 0                    # 右臂

SKIN = (244, 207, 164, 255)
DARK = (44, 34, 26, 255)
SLEEVE = (75, 154, 214, 255)
SLEEVE_L = (112, 185, 236, 255)
PANTS = (122, 80, 46, 255)
PANTS_D = (88, 56, 30, 255)
BOOT = (78, 48, 28, 255)
BOOT_L = (112, 72, 40, 255)


def rect(img, x, y, w, h, col):
    x0, y0 = max(0, int(x)), max(0, int(y))
    x1, y1 = min(img.shape[1], int(x + w)), min(img.shape[0], int(y + h))
    if x1 > x0 and y1 > y0:
        img[y0:y1, x0:x1] = col


def draw_leg(img, x, y, dx, dy, shade=False, knee=0):
    """一条腿：大腿 + 屈膝小腿 + 靴子，脚底严格落在 y+dy+44"""
    p = PANTS_D if shade else PANTS
    b = BOOT if shade else BOOT_L
    lx, ly = x + dx, y + dy
    # 大腿
    rect(img, lx - 2, ly - 1, 14, 21, DARK)
    rect(img, lx, ly + 1, 10, 17, p)
    # 屈膝小腿（相对大腿偏移）
    kx = lx + knee
    rect(img, kx - 2, ly + 18, 14, 18, DARK)
    rect(img, kx, ly + 20, 10, 14, p)
    rect(img, kx + 1, ly + 21, 3, 12, (min(255, p[0] + 22), min(255, p[1] + 18), min(255, p[2] + 12), 255))
    # 靴子（带鞋头）
    rect(img, kx - 3, ly + 31, 17, 14, DARK)
    rect(img, kx - 1, ly + 33, 13, 10, b)
    rect(img, kx + 6, ly + 38, 8, 5, b)
    rect(img, kx - 1, ly + 42, 16, 3, (46, 30, 20, 255))
    rect(img, kx + 1, ly + 34, 4, 3, (150, 104, 62, 255))


def draw_arm(img, x, y, dx, dy, elbow=0):
    """一条手臂：上臂 + 屈肘前臂 + 手掌"""
    ax, ay = x + dx, y + dy
    rect(img, ax - 2, ay - 1, 12, 18, DARK)
    rect(img, ax, ay + 1, 8, 14, SLEEVE)
    rect(img, ax + 1, ay + 2, 3, 11, SLEEVE_L)
    ex = ax + elbow
    rect(img, ex - 2, ay + 16, 12, 14, DARK)
    rect(img, ex, ay + 18, 8, 10, SLEEVE)
    rect(img, ex - 1, ay + 28, 10, 9, DARK)
    rect(img, ex + 1, ay + 29, 6, 7, SKIN)


def make_frame(k: int, back: bool = False, blink: bool = False) -> np.ndarray:
    img = upper.copy()
    phase = 2.0 * math.pi * k / (4.0 if back else 8.0)
    s = math.sin(phase)
    # 一只脚前迈、一只脚后蹬，落地脚始终贴 y=176
    ldx, ldy = round(s * 7.0), round(max(0.0, -s) * 4.0)
    rdx, rdy = round(-s * 7.0), round(max(0.0, s) * 4.0)
    if s >= 0:
        draw_leg(img, 36, 132, rdx, rdy, True, round(-s * 3.0))
        draw_leg(img, 53, 132, ldx, ldy, False, round(s * 3.0))
    else:
        draw_leg(img, 36, 132, ldx, ldy, False, round(s * 3.0))
        draw_leg(img, 53, 132, rdx, rdy, True, round(-s * 3.0))
    # 手臂与腿反相摆动
    draw_arm(img, 22, 84, round(-s * 6.0), round(abs(s) * 2.0), round(-s * 3.0))
    draw_arm(img, 65, 84, round(s * 6.0), round(abs(s) * 2.0), round(s * 3.0))
    if blink:
        # 闭眼：盖住原眼睛像素，画一条闭眼线
        rect(img, 40, 46, 7, 7, SKIN)
        rect(img, 62, 46, 7, 7, SKIN)
        rect(img, 41, 49, 5, 2, DARK)
        rect(img, 63, 49, 5, 2, DARK)
    if back:
        # 背向：脸部用棕发覆盖，草帽保留，整体压暗
        rect(img, 36, 44, 28, 34, (104, 68, 38, 255))
        rect(img, 38, 46, 24, 28, (126, 84, 46, 255))
        rect(img, 42, 52, 16, 22, (92, 58, 30, 255))
        rgb = img[..., :3].astype(np.float32) * 0.86
        img[..., :3] = np.clip(rgb, 0, 255).astype(np.uint8)
    return img


def main():
    # 8 帧：0/2/4/6 为跑步关键帧，1 站立，3 眨眼，5/7 过渡
    frames = []
    for k in range(8):
        frames.append(make_frame(k, back=False, blink=(k == 3)))
    sheet = np.concatenate(frames, axis=1)
    Image.fromarray(sheet).save(SPR / "farmer_sheet.png", optimize=True)
    back_frames = [make_frame(k, back=True) for k in range(4)]
    Image.fromarray(np.concatenate(back_frames, axis=1)).save(SPR / "farmer_back_sheet.png", optimize=True)
    # 预览拼图
    pv = Image.new("RGBA", (FW * 4, FH * 2), (110, 170, 90, 255))
    for k in range(8):
        pv.alpha_composite(Image.fromarray(frames[k]), ((k % 4) * FW, (k // 4) * FH))
    pv.convert("RGB").save(ROOT / "shots/_pv_farmer_anim.jpg", quality=90)
    print("farmer sheet", sheet.shape, "back", (FW * 4, FH))


if __name__ == "__main__":
    main()
