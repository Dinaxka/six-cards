"""生成纸牌游戏的原创音效（CC0，自行合成，无第三方授权问题）。

输出：six_cards/assets/sfx/*.wav
"""

import os
import wave

import numpy as np

SR = 44100
OUT_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "sfx")


def write_wav(name, data, gain=0.85):
    data = np.asarray(data, dtype=np.float64)
    peak = float(np.max(np.abs(data))) or 1.0
    data = data / peak * gain
    pcm = (data * 32767.0).astype(np.int16)
    path = os.path.join(OUT_DIR, name)
    with wave.open(path, "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(SR)
        handle.writeframes(pcm.tobytes())
    print("%-12s %5.2f s  %d bytes" % (name, len(pcm) / SR, os.path.getsize(path)))


def bandpass(signal, low, high):
    spectrum = np.fft.rfft(signal)
    freqs = np.fft.rfftfreq(len(signal), 1.0 / SR)
    spectrum[(freqs < low) | (freqs > high)] = 0.0
    return np.fft.irfft(spectrum, len(signal))


def noise_click(duration, low, high, decay, seed, tone=0.0, tone_amp=0.0):
    count = int(SR * duration)
    rng = np.random.default_rng(seed)
    burst = bandpass(rng.standard_normal(count), low, high)
    t = np.arange(count) / SR
    env = np.minimum(t / 0.0012, 1.0) * np.exp(-t / decay)
    burst = burst * env
    if tone_amp:
        burst = burst + np.sin(2.0 * np.pi * tone * t) * np.exp(-t / (decay * 0.6)) * tone_amp
    return burst


def make_deal():
    """发牌：短促的纸牌"嗒"声"""
    return noise_click(0.09, 2600, 13000, 0.016, seed=11, tone=3400.0, tone_amp=0.30)


def make_play():
    """出牌：比发牌更沉一点，带一点点滑动尾音"""
    head = noise_click(0.10, 1500, 9000, 0.022, seed=21, tone=2200.0, tone_amp=0.38)
    tail = noise_click(0.07, 900, 5000, 0.030, seed=22)
    out = np.zeros(int(SR * 0.16))
    out[: len(head)] += head
    out[int(SR * 0.045): int(SR * 0.045) + len(tail)] += tail * 0.45
    return out


def make_shuffle():
    """洗牌：一串快速交叠的短声，整体渐弱"""
    total = int(SR * 0.95)
    out = np.zeros(total)
    rng = np.random.default_rng(31)
    for i in range(34):
        offset = int(rng.uniform(0.0, 0.72) * SR)
        dur = int(rng.uniform(0.05, 0.11) * SR)
        low = rng.uniform(900, 2200)
        click = noise_click(dur / SR, low, low + rng.uniform(4000, 9000), rng.uniform(0.012, 0.03),
                            seed=100 + i)
        amp = rng.uniform(0.35, 1.0)
        end = min(total, offset + len(click))
        out[offset:end] += click[: end - offset] * amp
    t = np.arange(total) / SR
    out *= np.exp(-t * 1.1)
    return out


def make_tick():
    """倒计时滴答：干脆的高音"""
    count = int(SR * 0.055)
    t = np.arange(count) / SR
    tone = np.sin(2.0 * np.pi * 1500.0 * t) + 0.4 * np.sin(2.0 * np.pi * 3000.0 * t)
    return tone * np.exp(-t / 0.012)


def make_timeout():
    """超时：两声下行的低沉蜂鸣"""
    count = int(SR * 0.5)
    t = np.arange(count) / SR
    freq = np.where(t < 0.24, 232.0, 174.0)
    phase = np.cumsum(2.0 * np.pi * freq / SR)
    tone = np.sign(np.sin(phase)) * 0.5 + np.sin(phase) * 0.5
    env = np.minimum(t / 0.005, 1.0) * np.exp(-t / 0.22)
    return tone * env


def _note(freq, duration, decay, harmonics=3):
    count = int(SR * duration)
    t = np.arange(count) / SR
    tone = np.zeros(count)
    for h in range(1, harmonics + 1):
        tone += np.sin(2.0 * np.pi * freq * h * t) / (h * 1.6)
    env = np.minimum(t / 0.008, 1.0) * np.exp(-t / decay)
    return tone * env


def make_win():
    """过关：上行大三和弦琶音"""
    notes = [523.25, 659.25, 783.99, 1046.5]
    total = int(SR * 0.95)
    out = np.zeros(total)
    for i, freq in enumerate(notes):
        note = _note(freq, 0.55, 0.20)
        offset = int(SR * 0.11 * i)
        end = min(total, offset + len(note))
        out[offset:end] += note[: end - offset]
    return out


def make_lose():
    """失败：下行小三度"""
    notes = [440.0, 349.23, 261.63]
    total = int(SR * 0.9)
    out = np.zeros(total)
    for i, freq in enumerate(notes):
        note = _note(freq, 0.55, 0.22)
        offset = int(SR * 0.16 * i)
        end = min(total, offset + len(note))
        out[offset:end] += note[: end - offset]
    return out


def make_ding():
    """指针变化：清脆的「叮」（高音铃声，快速衰减）"""
    count = int(SR * 0.32)
    t = np.arange(count) / SR
    tone = np.sin(2.0 * np.pi * 1320.0 * t) + 0.5 * np.sin(2.0 * np.pi * 2640.0 * t) + 0.25 * np.sin(2.0 * np.pi * 3960.0 * t)
    env = np.minimum(t / 0.003, 1.0) * np.exp(-t / 0.085)
    return tone * env


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    write_wav("deal.wav", make_deal(), gain=0.55)
    write_wav("play.wav", make_play(), gain=0.62)
    write_wav("shuffle.wav", make_shuffle(), gain=0.5)
    write_wav("tick.wav", make_tick(), gain=0.35)
    write_wav("ding.wav", make_ding(), gain=0.40)
    write_wav("timeout.wav", make_timeout(), gain=0.55)
    write_wav("win.wav", make_win(), gain=0.5)
    write_wav("lose.wav", make_lose(), gain=0.5)


if __name__ == "__main__":
    main()
