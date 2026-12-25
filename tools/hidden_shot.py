"""后台截图自检：main.gd 会把窗口移到屏幕外 (4200, 4200)，不会出现在可视区域。

用法：python tools/hidden_shot.py <shot_mode> <output_png> [WxH]
"""
import os
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = r"D:/GODOT/Godot_v4.6.3-stable_win64_console.exe"


def main() -> None:
    mode = sys.argv[1]
    out = os.path.abspath(sys.argv[2])
    res = sys.argv[3] if len(sys.argv) > 3 else "2430x1080"
    if os.path.exists(out):
        os.remove(out)
    cmd = [GODOT, "--path", ROOT, f"--resolution={res}", "--", f"--shot={mode}", f"--shot-out={out}"]
    t0 = time.time()
    proc = subprocess.Popen(
        cmd, cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        text=True, encoding="utf-8", errors="replace",
    )
    try:
        log, _ = proc.communicate(timeout=45)
    except subprocess.TimeoutExpired:
        proc.terminate()
        log, _ = proc.communicate(timeout=5)
        log += "\nTIMEOUT"
    with open(os.path.join(ROOT, "shots", "_hidden_shot.log"), "w", encoding="utf-8") as f:
        f.write(log)
    for line in log.splitlines():
        if any(k in line for k in ("SHOT_", "SCRIPT ERROR", "parse error", "TIMEOUT")):
            print(line)
    print("OK" if os.path.exists(out) else "FAILED", out, "rc=", proc.returncode, "elapsed=", round(time.time() - t0, 1))


if __name__ == "__main__":
    main()
