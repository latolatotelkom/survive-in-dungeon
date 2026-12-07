import os
import wave
import numpy as np

SR = 44100

BGM_DIR = os.path.join("assets", "audio", "bgm")
SFX_DIR = os.path.join("assets", "audio", "sfx")
os.makedirs(BGM_DIR, exist_ok=True)
os.makedirs(SFX_DIR, exist_ok=True)


def save_wav(path: str, samples: np.ndarray, normalize_peak: float = 0.88) -> None:
    """Save float32/float64 mono or stereo array to 16-bit PCM WAV."""
    data = np.asarray(samples, dtype=np.float64)
    peak = np.max(np.abs(data))
    if peak > 1e-9:
        data = data * (normalize_peak / peak)
    data = np.clip(data, -1.0, 1.0)
    pcm = (data * 32767.0).astype(np.int16)

    channels = 1 if pcm.ndim == 1 else pcm.shape[1]
    with wave.open(path, "wb") as wf:
        wf.setnchannels(channels)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())
    dur = len(pcm) / SR
    print(f"Saved {path} ({dur:.2f}s, {channels}ch, {os.path.getsize(path)} bytes)")


def midi_to_hz(note: float) -> float:
    return 440.0 * (2.0 ** ((note - 69.0) / 12.0))


def simple_lowpass(x: np.ndarray, cutoff_hz: float) -> np.ndarray:
    """Fast FFT brickwall/smooth low-pass filter (also naturally circular for seamless loops!)."""
    n = len(x)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    spec = np.fft.rfft(x)
    # Smooth 2nd-order Butterworth-like rolloff
    gain = 1.0 / np.sqrt(1.0 + (freqs / max(cutoff_hz, 1.0)) ** 4)
    return np.fft.irfft(spec * gain, n=n)


def simple_bandpass(x: np.ndarray, low_hz: float, high_hz: float) -> np.ndarray:
    n = len(x)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    spec = np.fft.rfft(x)
    lp = 1.0 / np.sqrt(1.0 + (freqs / max(high_hz, 1.0)) ** 4)
    hp = 1.0 / np.sqrt(1.0 + (max(low_hz, 1.0) / np.maximum(freqs, 1e-3)) ** 4)
    return np.fft.irfft(spec * lp * hp, n=n)


def circular_reverb(x: np.ndarray, decay: float = 0.45, wet: float = 0.35) -> np.ndarray:
    """Wrap-around multi-tap reverb so the tail loops seamlessly with zero click."""
    out = x.copy()
    taps_ms = [37, 73, 119, 179, 251, 347]
    for i, ms in enumerate(taps_ms):
        shift = int(SR * ms / 1000.0) % len(x)
        g = wet * (decay ** (i * 0.65))
        out += g * np.roll(x, shift)
    return out


def place_circular(buf: np.ndarray, seg: np.ndarray, start_idx: int) -> None:
    """Add segment into loop buffer with circular wrap-around for seamless looping."""
    n = len(buf)
    m = len(seg)
    idx = (start_idx + np.arange(m)) % n
    buf[idx] += seg


def synth_note(freq: float, dur: float, wave_type: str = "saw",
               attack: float = 0.01, release: float = 0.08, cutoff: float = 2800.0) -> np.ndarray:
    n = max(1, int(dur * SR))
    t = np.arange(n) / SR
    phase = 2.0 * np.pi * freq * t
    if wave_type == "sine":
        sig = np.sin(phase)
    elif wave_type == "tri":
        sig = 2.0 * np.abs(2.0 * ((freq * t) % 1.0) - 1.0) - 1.0
    elif wave_type == "square":
        sig = np.sign(np.sin(phase)) * 0.6 + np.sin(phase) * 0.4
    elif wave_type == "saw":
        # Detuned dual saw for rich fantasy synth
        s1 = 2.0 * ((freq * t) % 1.0) - 1.0
        s2 = 2.0 * ((freq * 1.004 * t) % 1.0) - 1.0
        sig = 0.5 * (s1 + s2)
    elif wave_type == "brass":
        s1 = 2.0 * ((freq * t) % 1.0) - 1.0
        s2 = 2.0 * ((freq * 0.995 * t) % 1.0) - 1.0
        s3 = 2.0 * ((freq * 2.0 * t) % 1.0) - 1.0
        sig = 0.45 * s1 + 0.45 * s2 + 0.25 * s3
    elif wave_type == "bell":
        sig = (np.sin(phase) * np.exp(-3.5 * t)
               + 0.45 * np.sin(2.756 * phase) * np.exp(-5.0 * t)
               + 0.25 * np.sin(5.404 * phase) * np.exp(-7.0 * t))
    else:
        sig = np.sin(phase)

    if cutoff < 15000.0:
        sig = simple_lowpass(sig, cutoff)

    # ADSR-like envelope
    env = np.ones(n)
    a_n = min(n, max(1, int(attack * SR)))
    r_n = min(n, max(1, int(release * SR)))
    env[:a_n] = np.linspace(0.0, 1.0, a_n)
    env[-r_n:] *= np.linspace(1.0, 0.0, r_n)
    return sig * env


def synth_kick(dur: float = 0.16, punch: float = 1.0) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = 46.0 + 135.0 * np.exp(-36.0 * t)
    phase = 2.0 * np.pi * np.cumsum(f) / SR
    body = np.sin(phase) * np.exp(-15.0 * t)
    click = np.sin(2.0 * np.pi * 1200.0 * t) * np.exp(-160.0 * t) * 0.25
    return np.tanh((body + click) * 1.4 * punch)


def synth_snare(dur: float = 0.15) -> np.ndarray:
    rng = np.random.default_rng(42)
    n = int(dur * SR)
    t = np.arange(n) / SR
    noise = simple_bandpass(rng.standard_normal(n), 900.0, 7500.0) * np.exp(-22.0 * t)
    tone = np.sin(2.0 * np.pi * (190.0 + 60.0 * np.exp(-40.0 * t)) * t) * np.exp(-28.0 * t)
    return 0.75 * noise + 0.45 * tone


def synth_hihat(dur: float = 0.055, open_hat: bool = False) -> np.ndarray:
    rng = np.random.default_rng(99)
    n = int(dur * SR)
    t = np.arange(n) / SR
    decay = 24.0 if open_hat else 85.0
    noise = simple_bandpass(rng.standard_normal(n), 6000.0, 14000.0) * np.exp(-decay * t)
    return noise * 0.35


# =====================================================================
# 1. BGM: MENU (Dark Fantasy Dungeon Ambient - Seamless 16s loop)
# =====================================================================
def generate_bgm_menu() -> None:
    dur = 16.0
    n = int(dur * SR)
    t = np.arange(n) / SR
    rng = np.random.default_rng(101)

    # Integer-cycle frequencies so drone wraps seamlessly at t=16.0
    def exact_hz(target_hz: float) -> float:
        return round(target_hz * dur) / dur

    # Deep subterranean D-minor drone (D1, A1, D2, F2)
    f_d1 = exact_hz(36.71)
    f_a1 = exact_hz(55.00)
    f_d2 = exact_hz(73.42)
    f_f2 = exact_hz(87.31)

    lfo1 = 0.7 + 0.3 * np.sin(2.0 * np.pi * (2.0 / dur) * t)
    lfo2 = 0.6 + 0.4 * np.sin(2.0 * np.pi * (1.0 / dur) * t + 1.2)

    drone = (
        0.55 * np.sin(2.0 * np.pi * f_d1 * t)
        + 0.35 * np.sin(2.0 * np.pi * f_a1 * t) * lfo1
        + 0.25 * np.sin(2.0 * np.pi * f_d2 * t)
        + 0.16 * np.sin(2.0 * np.pi * f_f2 * t) * lfo2
        + 0.10 * np.sin(2.0 * np.pi * exact_hz(110.0) * t) * lfo1
    )

    # Cave wind / eerie breath (circular filtered noise)
    wind = simple_bandpass(rng.standard_normal(n), 180.0, 520.0)
    wind *= (0.12 + 0.08 * np.sin(2.0 * np.pi * (1.0 / dur) * t))

    buf = drone * 0.48 + wind

    # Mysterious slow haunting bells & harp notes in D Phrygian/Minor
    # (time_sec, midi_note, duration, gain)
    melody = [
        (0.5, 62, 2.8, 0.22),   # D4
        (2.5, 65, 2.5, 0.20),   # F4
        (4.5, 69, 3.0, 0.24),   # A4
        (6.5, 63, 2.6, 0.18),   # Eb4 (mysterious!)
        (8.5, 62, 3.0, 0.22),   # D4
        (10.5, 60, 2.4, 0.18),  # C4
        (12.2, 65, 2.6, 0.20),  # F4
        (14.0, 64, 2.4, 0.17),  # E4
    ]
    for start_s, midi, ndur, gain in melody:
        note_sig = synth_note(midi_to_hz(midi), ndur, wave_type="bell", attack=0.03, release=1.2, cutoff=2400.0)
        place_circular(buf, note_sig * gain, int(start_s * SR))

    # Distant subterranean water drops / echoes
    for drop_t, drop_f in [(3.4, 980.0), (9.8, 840.0), (13.3, 1120.0)]:
        dn = int(0.18 * SR)
        dt = np.arange(dn) / SR
        drop = np.sin(2.0 * np.pi * (drop_f + 420.0 * dt) * dt) * np.exp(-26.0 * dt) * 0.10
        place_circular(buf, drop, int(drop_t * SR))

    buf = circular_reverb(buf, decay=0.55, wet=0.42)
    buf = simple_lowpass(buf, 4200.0)
    save_wav(os.path.join(BGM_DIR, "bgm_menu.wav"), buf, normalize_peak=0.80)


# =====================================================================
# 2. BGM: GAMEPLAY (Action Survival Arcade - 136 BPM, 8 bars = 14.118s)
# =====================================================================
def generate_bgm_gameplay() -> None:
    bpm = 136.0
    beat = 60.0 / bpm
    sixteenth = beat / 4.0
    bars = 8
    total_steps = bars * 16
    n = int(round(total_steps * sixteenth * SR))
    buf = np.zeros(n, dtype=np.float64)

    kick = synth_kick(0.14, punch=1.0)
    snare = synth_snare(0.13)
    hat_c = synth_hihat(0.045, False)
    hat_o = synth_hihat(0.11, True)

    # Chord roots per bar (E minor arcade dungeon progression: Em - Em - C - D - Em - G - C - B7)
    bar_roots = [40, 40, 36, 38, 40, 43, 36, 35]  # E2, E2, C2, D2, E2, G2, C2, B1

    # Energetic lead motif (16th-note grid over 4 bars, repeated with variation)
    lead_pattern_a = [
        (0, 64, 2), (2, 67, 2), (4, 71, 2), (6, 69, 2), (8, 67, 2), (10, 64, 2), (12, 62, 2), (14, 64, 2),
        (16, 64, 2), (18, 67, 2), (20, 71, 2), (22, 74, 2), (24, 72, 4), (28, 71, 4),
        (32, 67, 2), (34, 72, 2), (36, 71, 2), (38, 67, 2), (40, 69, 2), (42, 66, 2), (44, 62, 2), (46, 66, 2),
        (48, 64, 2), (50, 67, 2), (52, 71, 2), (54, 76, 2), (56, 74, 2), (58, 71, 2), (60, 69, 2), (62, 66, 2),
    ]
    lead_pattern_b = [
        (64, 76, 2), (66, 74, 2), (68, 71, 2), (70, 67, 2), (72, 71, 2), (74, 74, 2), (76, 76, 4),
        (80, 79, 2), (82, 76, 2), (84, 74, 2), (86, 71, 2), (88, 72, 2), (90, 71, 2), (92, 69, 4),
        (96, 67, 2), (98, 72, 2), (100, 76, 2), (102, 74, 2), (104, 72, 2), (106, 71, 2), (108, 69, 2), (110, 67, 2),
        (112, 71, 2), (114, 69, 2), (116, 66, 2), (118, 63, 2), (120, 66, 2), (122, 69, 2), (124, 71, 4),
    ]

    for step in range(total_steps):
        pos = int(round(step * sixteenth * SR))
        s16 = step % 16
        bar = step // 16

        # Driving arcade drums
        if s16 in (0, 6, 8, 14):
            place_circular(buf, kick * 0.52, pos)
        if s16 in (4, 12):
            place_circular(buf, snare * 0.44, pos)
        if s16 % 2 == 0:
            place_circular(buf, hat_c * 0.28, pos)
        if s16 == 10:
            place_circular(buf, hat_o * 0.24, pos)

        # Driving 8th-note synth bass (octave pump)
        if s16 % 2 == 0:
            root = bar_roots[bar]
            note = root + (12 if (s16 % 4 == 2) else 0)
            bass = synth_note(midi_to_hz(note), sixteenth * 1.7, wave_type="saw",
                              attack=0.005, release=0.04, cutoff=900.0)
            place_circular(buf, bass * 0.36, pos)

        # Fast dungeon arpeggio sparkle
        arp_offsets = [0, 3, 7, 12] if bar not in (2, 3, 5, 6) else [0, 4, 7, 12]
        arp_note = bar_roots[bar] + 12 + arp_offsets[s16 % 4]
        arp = synth_note(midi_to_hz(arp_note), sixteenth * 0.85, wave_type="square",
                         attack=0.004, release=0.03, cutoff=2200.0)
        place_circular(buf, arp * 0.11, pos)

    # Lead melody
    for step, midi, length in (lead_pattern_a + lead_pattern_b):
        pos = int(round(step * sixteenth * SR))
        lead = synth_note(midi_to_hz(midi), length * sixteenth * 0.92, wave_type="saw",
                          attack=0.008, release=0.05, cutoff=3600.0)
        place_circular(buf, lead * 0.28, pos)

    buf = circular_reverb(buf, decay=0.32, wet=0.16)
    buf = np.tanh(buf * 1.15)
    save_wav(os.path.join(BGM_DIR, "bgm_gameplay.wav"), buf, normalize_peak=0.88)


# =====================================================================
# 3. BGM: BOSS (Heavy, Dramatic, Tense - 144 BPM, 8 bars = 13.333s)
# =====================================================================
def generate_bgm_boss() -> None:
    bpm = 144.0
    beat = 60.0 / bpm
    sixteenth = beat / 4.0
    bars = 8
    total_steps = bars * 16
    n = int(round(total_steps * sixteenth * SR))
    buf = np.zeros(n, dtype=np.float64)

    heavy_kick = synth_kick(0.18, punch=1.35)
    war_snare = synth_snare(0.17)
    hat = synth_hihat(0.05, False)

    # C Phrygian / Diminished ominous progression: C - Db - C - Gb(tritone!) - C - Ab - G - G
    bar_roots = [36, 37, 36, 42, 36, 44, 43, 43]

    # Heavy dramatic brass stabs & menacing melody
    boss_lead = [
        (0, 60, 6), (6, 61, 2), (8, 60, 4), (12, 55, 4),
        (16, 61, 6), (22, 63, 2), (24, 61, 4), (28, 60, 4),
        (32, 60, 4), (36, 67, 4), (40, 66, 4), (44, 63, 4),
        (48, 66, 8), (56, 67, 4), (60, 61, 4),
        (64, 72, 4), (68, 73, 4), (72, 72, 4), (76, 67, 4),
        (80, 68, 4), (84, 72, 4), (88, 70, 4), (92, 68, 4),
        (96, 67, 6), (102, 66, 2), (104, 67, 4), (108, 71, 4),
        (112, 72, 2), (114, 71, 2), (116, 68, 2), (118, 67, 2), (120, 66, 2), (122, 63, 2), (124, 61, 4),
    ]

    for step in range(total_steps):
        pos = int(round(step * sixteenth * SR))
        s16 = step % 16
        bar = step // 16
        root = bar_roots[bar]

        # Pounding war drums (double-kick intensity)
        if s16 in (0, 2, 6, 8, 10, 14):
            place_circular(buf, heavy_kick * 0.56, pos)
        if s16 in (4, 12) or (bar in (3, 7) and s16 in (14, 15)):
            place_circular(buf, war_snare * 0.48, pos)
        if s16 % 2 == 0:
            place_circular(buf, hat * 0.22, pos)

        # Relentless chugging sub-bass (16th-note gallop)
        if s16 in (0, 2, 3, 4, 6, 7, 8, 10, 11, 12, 14, 15):
            chug = synth_note(midi_to_hz(root), sixteenth * 0.9, wave_type="brass",
                              attack=0.004, release=0.03, cutoff=750.0)
            place_circular(buf, chug * 0.40, pos)

        # Heavy brass power-chord hit on bar downbeats
        if s16 == 0:
            for iv in (0, 7, 12):
                stab = synth_note(midi_to_hz(root + 12 + iv), beat * 1.4, wave_type="brass",
                                  attack=0.012, release=0.18, cutoff=2400.0)
                place_circular(buf, stab * 0.16, pos)

    # Dramatic boss lead
    for step, midi, length in boss_lead:
        pos = int(round(step * sixteenth * SR))
        lead = synth_note(midi_to_hz(midi), length * sixteenth * 0.94, wave_type="brass",
                          attack=0.01, release=0.08, cutoff=3400.0)
        place_circular(buf, lead * 0.28, pos)

    buf = circular_reverb(buf, decay=0.40, wet=0.22)
    buf = np.tanh(buf * 1.25)
    save_wav(os.path.join(BGM_DIR, "bgm_boss.wav"), buf, normalize_peak=0.90)


# =====================================================================
# 4. SFX (11 Gameplay Sound Effects)
# =====================================================================
def generate_all_sfx() -> None:
    rng = np.random.default_rng(2026)

    # 1. sfx_sword_slash.wav: Sharp sword whoosh + metallic sheen
    dur = 0.20
    n = int(dur * SR)
    t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    whoosh = simple_bandpass(noise, 1400.0, 6800.0) * (np.sin(np.pi * t / dur) ** 0.7) * np.exp(-9.0 * t)
    blade_f = 3400.0 * np.exp(-14.0 * t) + 750.0
    blade = np.sin(2.0 * np.pi * np.cumsum(blade_f) / SR) * np.exp(-18.0 * t) * 0.45
    save_wav(os.path.join(SFX_DIR, "sfx_sword_slash.wav"), whoosh * 0.85 + blade)

    # 2. sfx_hit_armor.wav: Metal clang + bone crunch impact
    dur = 0.24
    n = int(dur * SR)
    t = np.arange(n) / SR
    metal = (
        0.5 * np.sin(2.0 * np.pi * 880.0 * t) * np.exp(-18.0 * t)
        + 0.4 * np.sin(2.0 * np.pi * 1495.0 * t) * np.exp(-22.0 * t)
        + 0.35 * np.sin(2.0 * np.pi * 2340.0 * t) * np.exp(-26.0 * t)
    )
    crunch = simple_bandpass(rng.standard_normal(n), 700.0, 4200.0) * np.exp(-32.0 * t) * 0.7
    thud = np.sin(2.0 * np.pi * (140.0 * np.exp(-25.0 * t) + 55.0) * t) * np.exp(-20.0 * t) * 0.6
    save_wav(os.path.join(SFX_DIR, "sfx_hit_armor.wav"), np.tanh((metal + crunch + thud) * 1.4))

    # 3. sfx_dash.wav: Fast sweeping wind whoosh
    dur = 0.24
    n = int(dur * SR)
    t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    low_w = simple_bandpass(noise, 260.0, 1200.0) * np.exp(-9.0 * t)
    high_w = simple_bandpass(noise, 1200.0, 4800.0) * (np.sin(np.pi * t / dur) ** 1.2)
    env = np.sin(np.pi * (t / dur) ** 0.7)
    save_wav(os.path.join(SFX_DIR, "sfx_dash.wav"), (low_w * 0.7 + high_w * 0.85) * env)

    # 4. sfx_energy_full.wav: Bright crystalline power-up chime
    dur = 0.52
    n = int(dur * SR)
    buf = np.zeros(n)
    for idx, midi in enumerate([76, 81, 88, 93]):  # E5, A5, E6, A6
        st = int(idx * 0.065 * SR)
        seg = synth_note(midi_to_hz(midi), 0.30, wave_type="bell", attack=0.005, release=0.22, cutoff=12000.0)
        end = min(n, st + len(seg))
        buf[st:end] += seg[:end - st] * (0.45 + idx * 0.08)
    save_wav(os.path.join(SFX_DIR, "sfx_energy_full.wav"), buf)

    # 5. sfx_skill_q.wav: Massive whirlwind energy blast + spinning slash
    dur = 0.65
    n = int(dur * SR)
    t = np.arange(n) / SR
    boom_f = 180.0 * np.exp(-9.0 * t) + 38.0
    boom = np.sin(2.0 * np.pi * np.cumsum(boom_f) / SR) * np.exp(-4.5 * t) * 0.9
    swirl_mod = 0.55 + 0.45 * np.sin(2.0 * np.pi * 14.0 * t)
    swirl = simple_bandpass(rng.standard_normal(n), 800.0, 6200.0) * swirl_mod * np.exp(-3.8 * t) * 0.85
    energy_sweep = np.sin(2.0 * np.pi * np.cumsum(300.0 + 1800.0 * np.exp(-6.0 * t)) / SR) * np.exp(-5.0 * t) * 0.45
    save_wav(os.path.join(SFX_DIR, "sfx_skill_q.wav"), np.tanh((boom + swirl + energy_sweep) * 1.3))

    # 6. sfx_pickup_gold.wav: Crisp double gold coin clink
    dur = 0.34
    n = int(dur * SR)
    buf = np.zeros(n)
    for st_s, f_base in [(0.0, 1975.5), (0.075, 2637.0)]:  # B6 -> E7
        st = int(st_s * SR)
        m = min(n - st, int(0.24 * SR))
        tt = np.arange(m) / SR
        coin = (
            np.sin(2.0 * np.pi * f_base * tt) * np.exp(-15.0 * tt)
            + 0.45 * np.sin(2.0 * np.pi * f_base * 2.02 * tt) * np.exp(-24.0 * tt)
            + 0.20 * np.sin(2.0 * np.pi * f_base * 3.1 * tt) * np.exp(-35.0 * tt)
        )
        buf[st:st + m] += coin * 0.65
    save_wav(os.path.join(SFX_DIR, "sfx_pickup_gold.wav"), buf)

    # 7. sfx_pickup_hp.wav: Warm magical ascending heal chime
    dur = 0.55
    n = int(dur * SR)
    buf = np.zeros(n)
    for idx, midi in enumerate([60, 64, 67, 72, 76]):  # C major warm chord
        st = int(idx * 0.055 * SR)
        seg = synth_note(midi_to_hz(midi), 0.34, wave_type="sine", attack=0.015, release=0.25, cutoff=6000.0)
        harm = synth_note(midi_to_hz(midi + 12), 0.25, wave_type="tri", attack=0.01, release=0.20, cutoff=5000.0) * 0.25
        m = min(len(seg), len(harm))
        seg[:m] += harm[:m]
        end = min(n, st + len(seg))
        buf[st:end] += seg[:end - st] * 0.42
    save_wav(os.path.join(SFX_DIR, "sfx_pickup_hp.wav"), buf)

    # 8. sfx_player_hurt.wav: Heavy impact thud + grunt/armor crunch
    dur = 0.28
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = 165.0 * np.exp(-18.0 * t) + 45.0
    thud = np.sin(2.0 * np.pi * np.cumsum(f) / SR) * np.exp(-12.0 * t)
    crunch = simple_bandpass(rng.standard_normal(n), 220.0, 1800.0) * np.exp(-20.0 * t) * 0.75
    save_wav(os.path.join(SFX_DIR, "sfx_player_hurt.wav"), np.tanh((thud * 1.1 + crunch) * 1.6))

    # 9. sfx_enemy_die.wav: Shattering bones + collapsing armor clatter
    dur = 0.45
    n = int(dur * SR)
    buf = np.zeros(n)
    for i, (st_s, f_bone) in enumerate([(0.0, 520.0), (0.04, 860.0), (0.09, 410.0), (0.15, 1180.0), (0.22, 680.0)]):
        st = int(st_s * SR)
        m = min(n - st, int(0.14 * SR))
        tt = np.arange(m) / SR
        clack = (
            np.sin(2.0 * np.pi * f_bone * tt) * np.exp(-32.0 * tt) * 0.5
            + simple_bandpass(rng.standard_normal(m), 900.0, 5500.0) * np.exp(-28.0 * tt) * 0.65
        )
        buf[st:st + m] += clack * (1.0 - i * 0.12)
    save_wav(os.path.join(SFX_DIR, "sfx_enemy_die.wav"), np.tanh(buf * 1.3))

    # 10. sfx_boss_spawn.wav: Deep monster roar + ominous brass war horn
    dur = 1.35
    n = int(dur * SR)
    t = np.arange(n) / SR
    # War horn (low C2 + tritone F#2)
    horn = (
        synth_note(midi_to_hz(36), dur, wave_type="brass", attack=0.08, release=0.35, cutoff=1100.0) * 0.65
        + synth_note(midi_to_hz(42), dur, wave_type="brass", attack=0.12, release=0.40, cutoff=900.0) * 0.38
    )
    # Guttural monster roar (FM-modulated low growl + dark noise)
    growl_mod = 28.0 + 14.0 * np.sin(2.0 * np.pi * 6.0 * t)
    roar_f = 92.0 * np.exp(-0.6 * t) + 18.0 * np.sin(2.0 * np.pi * growl_mod * t)
    roar = np.sin(2.0 * np.pi * np.cumsum(roar_f) / SR) * 0.65
    roar_noise = simple_bandpass(rng.standard_normal(n), 140.0, 950.0) * 0.65
    roar_env = np.minimum(1.0, t / 0.12) * np.exp(-1.5 * np.maximum(0.0, t - 0.35))
    mix = horn + (roar + roar_noise) * roar_env
    save_wav(os.path.join(SFX_DIR, "sfx_boss_spawn.wav"), np.tanh(mix * 1.35))

    # 11. sfx_game_over.wav: Short melancholic descending defeat jingle
    dur = 1.65
    n = int(dur * SR)
    buf = np.zeros(n)
    notes = [
        (0.00, 62, 0.36, 0.45),  # D4
        (0.32, 60, 0.36, 0.45),  # C4
        (0.64, 58, 0.38, 0.45),  # Bb3
        (0.98, 57, 0.65, 0.55),  # A3 (long tragic resolve)
        (0.98, 45, 0.65, 0.45),  # A2 bass
    ]
    for st_s, midi, ndur, gain in notes:
        st = int(st_s * SR)
        seg = synth_note(midi_to_hz(midi), ndur, wave_type="brass", attack=0.015, release=0.22, cutoff=1500.0)
        end = min(n, st + len(seg))
        buf[st:end] += seg[:end - st] * gain
    buf = circular_reverb(buf, decay=0.40, wet=0.28)
    save_wav(os.path.join(SFX_DIR, "sfx_game_over.wav"), buf)


def write_bgm_loop_imports() -> None:
    """Create Godot 4 .wav.import files with edit/loop_mode=1 (LOOP_FORWARD) for all BGM files."""
    for fname in ["bgm_menu.wav", "bgm_gameplay.wav", "bgm_boss.wav"]:
        import_path = os.path.join(BGM_DIR, f"{fname}.import")
        res_path = f"res://assets/audio/bgm/{fname}"
        content = f"""[remap]

importer="wav"
type="AudioStreamWAV"

[deps]

source_file="{res_path}"

[params]

force/8_bit=false
force/mono=false
force/max_rate=false
force/max_rate_hz=44100
edit/trim=false
edit/normalize=false
edit/loop_mode=1
edit/loop_begin=0
edit/loop_end=-1
compress/mode=0
"""
        with open(import_path, "w", encoding="utf-8") as fp:
            fp.write(content)
        print(f"Created Godot loop import: {import_path}")


if __name__ == "__main__":
    print("=== Generating BGM tracks ===")
    generate_bgm_menu()
    generate_bgm_gameplay()
    generate_bgm_boss()
    print("\n=== Generating SFX tracks ===")
    generate_all_sfx()
    print("\n=== Writing Godot Loop Import configs ===")
    write_bgm_loop_imports()
    print("\nALL 14 AUDIO ASSETS GENERATED SUCCESSFULLY!")
