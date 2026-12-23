"""原创田园配乐与音效合成（不依赖任何第三方音频素材）。

生成 assets/audio/*.ogg：
- pastoral.ogg：约 3 分钟（72 BPM，54 小节 = 180 秒）的田园风情纯音乐（D 大调，长笛旋律 + 分解和弦 + 弦垫 + 贝斯）
- click / plant / drop / harvest / feed / chime / deny / door.ogg：短音效
"""
from pathlib import Path
import numpy as np
import soundfile as sf

RATE = 22050
OUT = Path(__file__).resolve().parents[1] / "assets" / "audio"
OUT.mkdir(parents=True, exist_ok=True)
RNG = np.random.default_rng(20261223)


def tone(buf, start, dur, f0, f1, amp, decay=10.0, harmonic2=0.0):
    """带滑音/包络的加法音（直接累加到 buf）。"""
    i0 = int(start * RATE)
    m = max(1, int(dur * RATE))
    t = np.arange(m) / RATE
    u = np.linspace(0.0, 1.0, m)
    f = f0 + (f1 - f0) * u
    phase = 2.0 * np.pi * np.cumsum(f) / RATE
    env = np.exp(-t * decay) * np.minimum(1.0, t / 0.004)
    wave = np.sin(phase) + harmonic2 * np.sin(2.0 * phase)
    n = min(m, buf.size - i0)
    if n <= 0:
        return
    buf[i0:i0 + n] += (wave[:n] * env[:n] * amp).astype(np.float32)


def write(name, buf, peak=0.85):
    buf = buf.astype(np.float32)
    buf = buf / max(float(np.abs(buf).max()), 1e-6) * peak
    # 分块写入：libsndfile 的 OGG 编码在一次性写几百万帧时会栈溢出
    with sf.SoundFile(OUT / f"{name}.ogg", mode="w", samplerate=RATE, channels=1,
                      format="OGG", subtype="VORBIS") as f:
        for i in range(0, buf.size, 65536):
            f.write(buf[i:i + 65536])
    print(name, f"{buf.size / RATE:.2f}s", (OUT / f"{name}.ogg").stat().st_size, "bytes")


# ------------------------------------------------------------------ 音效

def sfx_click():
    b = np.zeros(int(RATE * 0.07), np.float32)
    tone(b, 0, 0.07, 1250, 850, 0.35, 65)
    write("click", b)


def sfx_plant():
    b = np.zeros(int(RATE * 0.16), np.float32)
    tone(b, 0, 0.16, 200, 110, 0.5, 26)
    tone(b, 0, 0.05, 520, 300, 0.16, 50)
    write("plant", b)


def sfx_drop():
    b = np.zeros(int(RATE * 0.24), np.float32)
    tone(b, 0, 0.24, 980, 380, 0.34, 11)
    tone(b, 0.05, 0.16, 1400, 700, 0.12, 22)
    write("drop", b)


def sfx_harvest():
    b = np.zeros(int(RATE * 0.62), np.float32)
    tone(b, 0.00, 0.22, 523.25, 523.25, 0.32, 10, 0.2)
    tone(b, 0.07, 0.22, 659.25, 659.25, 0.32, 10, 0.2)
    tone(b, 0.14, 0.42, 783.99, 783.99, 0.36, 8, 0.25)
    tone(b, 0.14, 0.42, 1567.98, 1567.98, 0.10, 12)
    write("harvest", b)


def sfx_feed():
    b = np.zeros(int(RATE * 0.34), np.float32)
    tone(b, 0.00, 0.09, 380, 780, 0.30, 8)
    tone(b, 0.08, 0.09, 460, 920, 0.27, 8)
    tone(b, 0.17, 0.12, 520, 1040, 0.25, 8)
    write("feed", b)


def sfx_chime():
    b = np.zeros(int(RATE * 0.9), np.float32)
    tone(b, 0.0, 0.9, 880.0, 880.0, 0.26, 4.5, 0.15)
    tone(b, 0.0, 0.9, 1318.5, 1318.5, 0.12, 5.5)
    tone(b, 0.22, 0.5, 1174.7, 1174.7, 0.12, 6.0)
    write("chime", b)


def sfx_deny():
    b = np.zeros(int(RATE * 0.2), np.float32)
    tone(b, 0.0, 0.09, 190, 150, 0.30, 18)
    tone(b, 0.1, 0.1, 160, 120, 0.26, 18)
    write("deny", b)


def sfx_door():
    n = int(RATE * 0.42)
    t = np.arange(n) / RATE
    u = np.linspace(0.0, 1.0, n)
    f = 190.0 - 95.0 * u + 14.0 * np.sin(t * 34.0)
    phase = 2.0 * np.pi * np.cumsum(f) / RATE
    noise = RNG.uniform(-1, 1, n).astype(np.float32)
    noise = np.convolve(noise, np.ones(9) / 9, mode="same")
    env = np.sin(np.pi * u)
    b = (np.sin(phase) * 0.28 + noise * 0.5) * env * 0.7
    write("door", b.astype(np.float32))


# ------------------------------------------------------------------ 配乐（田园）

def midi(n):
    return 440.0 * (2.0 ** ((n - 69) / 12.0))


CHORDS = {
    "D": [62, 66, 69], "Bm": [59, 62, 66], "G": [55, 59, 62],
    "A": [57, 61, 64], "Em": [52, 55, 59],
}
ROOT = {"D": 50, "Bm": 47, "G": 43, "A": 45, "Em": 40}


def flute(buf, start, dur, note, amp=0.115):
    """长笛：基波 + 二次谐波 + 揉弦，慢起音与收尾。"""
    i0 = int(start * RATE)
    m = int(dur * RATE)
    t = np.arange(m) / RATE
    f = midi(note)
    vib = 1.0 + 0.0035 * np.sin(2 * np.pi * 5.0 * t)
    phase = 2 * np.pi * np.cumsum(f * vib) / RATE
    env = np.minimum(1.0, t / 0.07) * np.minimum(1.0, (dur - t) / max(0.12, dur * 0.4))
    env = env ** 1.4
    wave = np.sin(phase) + 0.28 * np.sin(2 * phase) + 0.06 * np.sin(3 * phase)
    n = min(m, buf.size - i0)
    if n > 0:
        buf[i0:i0 + n] += (wave[:n] * env[:n] * amp).astype(np.float32)


def pad(buf, start, dur, notes, amp=0.034):
    """柔弦垫：三和弦长音 + 慢起音。"""
    i0 = int(start * RATE)
    m = int(dur * RATE)
    t = np.arange(m) / RATE
    env = np.minimum(1.0, t / 0.7) * np.minimum(1.0, (dur - t) / 1.1)
    n = min(m, buf.size - i0)
    if n <= 0:
        return
    for note in notes:
        f = midi(note)
        wave = np.sin(2 * np.pi * f * t) + 0.18 * np.sin(2 * np.pi * f * 2 * t) + 0.05 * np.sin(2 * np.pi * f * 3 * t)
        # 微小失谐，制造厚度
        wave2 = np.sin(2 * np.pi * f * 1.003 * t)
        buf[i0:i0 + n] += ((wave + wave2 * 0.5)[:n] * env[:n] * amp).astype(np.float32)


def bass(buf, start, dur, note, amp=0.12):
    i0 = int(start * RATE)
    m = int(dur * RATE)
    t = np.arange(m) / RATE
    env = np.minimum(1.0, t / 0.02) * np.exp(-t * 1.8) * np.minimum(1.0, (dur - t) / 0.1)
    wave = np.sin(2 * np.pi * midi(note) * t) + 0.25 * np.sin(2 * np.pi * midi(note) * 2 * t)
    n = min(m, buf.size - i0)
    if n > 0:
        buf[i0:i0 + n] += (wave[:n] * env[:n] * amp).astype(np.float32)


def harp(buf, start, dur, note, amp=0.075):
    """分解和弦（拨弦）：快速衰减 + 泛音列。"""
    i0 = int(start * RATE)
    m = int(dur * RATE)
    t = np.arange(m) / RATE
    f = midi(note)
    wave = (np.sin(2 * np.pi * f * t) * np.exp(-t * 7.0)
            + 0.5 * np.sin(2 * np.pi * f * 2 * t) * np.exp(-t * 11.0)
            + 0.22 * np.sin(2 * np.pi * f * 3 * t) * np.exp(-t * 16.0))
    env = np.minimum(1.0, t / 0.004) * np.minimum(1.0, (dur - t) / 0.08)
    n = min(m, buf.size - i0)
    if n > 0:
        buf[i0:i0 + n] += (wave[:n] * env[:n] * amp).astype(np.float32)


def melody_notes(total_bars):
    """D 大调五声/自然音阶随机游走，4 小节一句、8 小节一换气。"""
    scale = [0, 2, 4, 5, 7, 9, 11]
    base = 74  # D5
    deg = 3
    out = []
    for bar in range(total_bars):
        phrase_pos = bar % 8
        if phrase_pos == 7:
            # 乐句尾：一个长音 + 留白
            note = base + scale[deg % 7] + 12 * (deg // 7)
            out.append((bar, 0.0, 3.0, note, 0.12))
            continue
        patterns = [[1, 1, 1, 1], [0.5, 0.5, 1, 1, 1], [1, 1, 2], [2, 1, 1], [1, 0.5, 0.5, 2]]
        pat = patterns[int(RNG.integers(len(patterns)))]
        beat = 0.0
        for d in pat:
            if RNG.random() > 0.10:
                out.append((bar, beat, d, base + scale[deg % 7] + 12 * (deg // 7), 0.115))
            deg += int(RNG.choice([-2, -1, 0, 1, 1, 2]))
            deg = max(-2, min(11, deg))
            beat += d
    return out


def pastoral():
    bpm = 72.0
    beat = 60.0 / bpm
    bar = 4.0 * beat
    total_bars = 54  # 180 秒
    total_s = total_bars * bar
    mix = np.zeros(int(total_s * RATE), np.float32)
    prog = (["D", "D", "Bm", "Bm", "G", "G", "A", "A"]
            + ["G", "G", "D", "D", "Em", "Em", "A", "A"]
            + ["D", "D", "Bm", "Bm", "G", "G", "D", "A"]
            + ["G", "G", "A", "A"])
    # 每段和弦占 2 小节；共 27 段 × 2 = 54 小节
    for ci, ch in enumerate(prog):
        t0 = ci * 2.0 * bar
        notes = CHORDS[ch]
        # 弦垫（长音）
        pad(mix, t0 + 0.03, 2.0 * bar - 0.12, notes)
        pad(mix, t0 + 0.03, 2.0 * bar - 0.12, [notes[0] + 12], amp=0.022)
        # 贝斯与分解和弦（逐小节）
        for bi in range(2):
            bstart = t0 + bi * bar
            bass(mix, bstart + 0.02, 1.4 * beat, ROOT[ch])
            bass(mix, bstart + 2.0 * beat + 0.02, 1.3 * beat, ROOT[ch] + 7)
            arp = [notes[0] + 12, notes[2] + 12, notes[1] + 12, notes[2] + 12,
                   notes[0] + 12, notes[2] + 12, notes[1] + 24, notes[2] + 12]
            for k, note in enumerate(arp):
                harp(mix, bstart + k * 0.5 * beat, 0.9 * beat, note)
    # 长笛旋律
    for bar_i, beat_i, beats, note, amp in melody_notes(total_bars):
        flute(mix, bar_i * bar + beat_i * beat + 0.01, beats * beat * 0.94, note, amp)
    # 轻延迟回声（田园空间感）
    d = int(0.22 * RATE)
    mix[d:] += mix[:-d] * 0.20
    d2 = int(0.44 * RATE)
    mix[d2:] += mix[:-d2] * 0.10
    # 首尾淡入淡出 + 归一化
    fi = int(1.4 * RATE)
    fo = int(2.6 * RATE)
    mix[:fi] *= np.linspace(0.0, 1.0, fi)
    mix[-fo:] *= np.linspace(1.0, 0.0, fo)
    write("pastoral", mix, peak=0.86)


if __name__ == "__main__":
    for fn in [sfx_click, sfx_plant, sfx_drop, sfx_harvest, sfx_feed, sfx_chime, sfx_deny, sfx_door]:
        fn()
    pastoral()
    print("ALL AUDIO DONE")
