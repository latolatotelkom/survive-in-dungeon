import os
import wave
import subprocess
import numpy as np
import cv2
from PIL import Image, ImageDraw, ImageFont, ImageFilter

W, H = 1280, 720
FPS = 30
TOTAL_DUR = 30.0
TOTAL_FRAMES = int(TOTAL_DUR * FPS)
SR = 44100

os.makedirs("build", exist_ok=True)


def get_font(size: int, bold: bool = True) -> ImageFont.FreeTypeFont:
    candidates = [
        r"C:\Windows\Fonts\segoeuib.ttf" if bold else r"C:\Windows\Fonts\segoeui.ttf",
        r"C:\Windows\Fonts\arialbd.ttf" if bold else r"C:\Windows\Fonts\arial.ttf",
        r"C:\Windows\Fonts\impact.ttf",
    ]
    for p in candidates:
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


FONT_HUGE = get_font(56, True)
FONT_TITLE = get_font(40, True)
FONT_SUB = get_font(26, True)
FONT_BODY = get_font(22, False)
FONT_SMALL = get_font(18, True)
FONT_BADGE = get_font(20, True)


def load_rgba(path: str) -> Image.Image:
    return Image.open(path).convert("RGBA")


def load_tight(path: str, target_h: int, flip_x: bool = False) -> Image.Image:
    im = load_rgba(path)
    arr = np.array(im)
    ys, xs = np.where(arr[:, :, 3] > 15)
    if len(xs) > 0:
        im = im.crop((int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1))
    if flip_x:
        im = im.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    nw = max(1, int(im.width * (target_h / max(1, im.height))))
    return im.resize((nw, int(target_h)), Image.Resampling.LANCZOS)


def make_tiled_floor(w: int, h: int) -> Image.Image:
    tile = load_rgba("sprites/environment/floor_tile.png")
    tw, th = 128, 128
    tile = tile.resize((tw, th), Image.Resampling.NEAREST)
    floor = Image.new("RGBA", (w, h), (18, 20, 28, 255))
    for y in range(0, h, th):
        for x in range(0, w, tw):
            floor.paste(tile, (x, y))
    # Dark moody dungeon vignette over floor
    yy, xx = np.mgrid[0:h, 0:w]
    d = np.sqrt(((xx - w / 2) / (w * 0.58)) ** 2 + ((yy - h / 2) / (h * 0.58)) ** 2)
    vig = np.clip((d - 0.45) / 0.70, 0.0, 1.0) ** 1.4
    ov = np.zeros((h, w, 4), dtype=np.uint8)
    ov[:, :, 3] = np.clip(vig * 175 + 40, 0, 255).astype(np.uint8)
    return Image.alpha_composite(floor, Image.fromarray(ov))


def make_menu_bg(w: int, h: int) -> Image.Image:
    bg = load_rgba("sprites/ui/main_menu_bg.jpg")
    sc = max(w / bg.width, h / bg.height)
    bg = bg.resize((int(bg.width * sc), int(bg.height * sc)), Image.Resampling.LANCZOS)
    lx = (bg.width - w) // 2
    ly = (bg.height - h) // 2
    return bg.crop((lx, ly, lx + w, ly + h))


def paste_centered(base: Image.Image, sprite: Image.Image, cx: float, cy: float,
                   scale: float = 1.0, alpha: float = 1.0, angle: float = 0.0) -> None:
    if alpha <= 0.01 or scale <= 0.01:
        return
    sp = sprite
    if abs(scale - 1.0) > 0.01:
        sp = sp.resize((max(1, int(sp.width * scale)), max(1, int(sp.height * scale))), Image.Resampling.LANCZOS)
    if abs(angle) > 0.5:
        sp = sp.rotate(angle, resample=Image.Resampling.BICUBIC, expand=True)
    if alpha < 0.99:
        arr = np.array(sp)
        arr[:, :, 3] = (arr[:, :, 3].astype(float) * alpha).astype(np.uint8)
        sp = Image.fromarray(arr)
    px = int(cx - sp.width // 2)
    py = int(cy - sp.height // 2)
    # Clip safely to base bounds
    x0, y0 = max(0, px), max(0, py)
    x1, y1 = min(base.width, px + sp.width), min(base.height, py + sp.height)
    if x1 <= x0 or y1 <= y0:
        return
    sub = sp.crop((x0 - px, y0 - py, x1 - px, y1 - py))
    base.alpha_composite(sub, (x0, y0))


def draw_text_outline(draw: ImageDraw.ImageDraw, pos, text: str, font, fill=(255, 255, 255, 255),
                      outline=(0, 0, 0, 230), ow: int = 3, anchor: str = "mm") -> None:
    x, y = pos
    for dx in (-ow, 0, ow):
        for dy in (-ow, 0, ow):
            if dx != 0 or dy != 0:
                draw.text((x + dx, y + dy), text, font=font, fill=outline, anchor=anchor)
    draw.text((x, y), text, font=font, fill=fill, anchor=anchor)


def draw_pill_badge(img: Image.Image, cx: int, cy: int, w: int, h: int, text: str,
                    bg_col=(14, 24, 38, 220), border_col=(65, 225, 245, 230), text_col=(245, 250, 255, 255),
                    font=FONT_BADGE) -> None:
    ov = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    d.rounded_rectangle([cx - w // 2, cy - h // 2, cx + w // 2, cy + h // 2],
                        radius=12, fill=bg_col, outline=border_col, width=3)
    draw_text_outline(d, (cx, cy), text, font, fill=text_col, ow=2)
    img.alpha_composite(ov)


def draw_hud_overlay(img: Image.Image, hp_pct: float, en_pct: float, gold: int, kills: int,
                     hp_under, hp_fill, hp_over, en_under, en_fill, en_over, boss_hp_pct: float = -1.0) -> None:
    # Top-left Health & Energy bars
    def draw_bar(x, y, under, fill, over, pct, label_txt):
        img.alpha_composite(under, (x, y))
        fw = int(fill.width * np.clip(pct, 0.0, 1.0))
        if fw > 2:
            img.alpha_composite(fill.crop((0, 0, fw, fill.height)), (x + 53, y + 11))
        img.alpha_composite(over, (x, y))
        d = ImageDraw.Draw(img)
        draw_text_outline(d, (x + 142, y + 49), label_txt, get_font(13, True), fill=(255, 255, 255, 255), ow=1)

    draw_bar(24, 20, hp_under, hp_fill, hp_over, hp_pct, f"health  {int(hp_pct*100)} / 100")
    draw_bar(24, 86, en_under, en_fill, en_over, en_pct, f"energy  {int(en_pct*100)} / 100")

    # Top-right mini stats pill
    draw_pill_badge(img, W - 155, 44, 260, 42, f"GOLD: {gold}   |   KILLS: {kills}",
                    bg_col=(12, 16, 26, 210), border_col=(250, 205, 60, 200), font=FONT_SMALL)

    # Optional Boss HP bar at top center
    if boss_hp_pct >= 0.0:
        ov = Image.new("RGBA", img.size, (0, 0, 0, 0))
        d = ImageDraw.Draw(ov)
        bx, by, bw, bh = W // 2 - 220, 24, 440, 56
        d.rounded_rectangle([bx, by, bx + bw, by + bh], radius=8,
                            fill=(16, 10, 16, 225), outline=(235, 190, 60, 220), width=2)
        draw_text_outline(d, (W // 2, by + 16), "LORD REAPER (BOSS)", get_font(15, True),
                          fill=(255, 220, 90, 255), ow=2)
        bar_x, bar_y, bar_w, bar_h = bx + 16, by + 30, bw - 32, 16
        d.rounded_rectangle([bar_x, bar_y, bar_x + bar_w, bar_y + bar_h], radius=4, fill=(35, 12, 14, 240))
        fill_w = int(bar_w * np.clip(boss_hp_pct, 0.0, 1.0))
        if fill_w > 2:
            d.rounded_rectangle([bar_x, bar_y, bar_x + fill_w, bar_y + bar_h], radius=4, fill=(220, 38, 50, 255))
        draw_text_outline(d, (W // 2, bar_y + 8), f"HP: {int(boss_hp_pct*70)} / 70", get_font(12, True), ow=1)
        img.alpha_composite(ov)


def build_audio_track(wav_out: str) -> None:
    total_samples = int(TOTAL_DUR * SR)
    mix = np.zeros(total_samples, dtype=np.float64)

    def read_wav(path: str) -> np.ndarray:
        with wave.open(path, "rb") as wf:
            raw = wf.readframes(wf.getnframes())
            arr = np.frombuffer(raw, dtype=np.int16).astype(np.float64) / 32767.0
            if wf.getnchannels() == 2:
                arr = arr.reshape(-1, 2).mean(axis=1)
            return arr

    def add_loop_bgm(path: str, t0: float, t1: float, gain: float, fade_in: float = 0.5, fade_out: float = 0.6):
        src = read_wav(path)
        s0, s1 = int(t0 * SR), min(total_samples, int(t1 * SR))
        length = s1 - s0
        if length <= 0:
            return
        reps = (length // len(src)) + 2
        tiled = np.tile(src, reps)[:length]
        env = np.ones(length)
        fi = min(length, int(fade_in * SR))
        fo = min(length, int(fade_out * SR))
        if fi > 0:
            env[:fi] = np.linspace(0.0, 1.0, fi)
        if fo > 0:
            env[-fo:] *= np.linspace(1.0, 0.0, fo)
        mix[s0:s1] += tiled * env * gain

    def add_sfx(path: str, t_sec: float, gain: float = 0.75):
        src = read_wav(path)
        s0 = int(t_sec * SR)
        s1 = min(total_samples, s0 + len(src))
        if s1 > s0:
            mix[s0:s1] += src[:s1 - s0] * gain

    # BGM progression across the 30s trailer
    add_loop_bgm("assets/audio/bgm/bgm_menu.wav", 0.0, 5.2, 0.58, fade_in=0.3, fade_out=0.7)
    add_loop_bgm("assets/audio/bgm/bgm_gameplay.wav", 4.6, 18.2, 0.55, fade_in=0.6, fade_out=0.8)
    add_loop_bgm("assets/audio/bgm/bgm_boss.wav", 17.5, 30.0, 0.60, fade_in=0.6, fade_out=1.2)

    # Synced SFX hits
    for t_s in [5.8, 6.7, 7.6]:
        add_sfx("assets/audio/sfx/sfx_sword_slash.wav", t_s, 0.75)
        add_sfx("assets/audio/sfx/sfx_hit_armor.wav", t_s + 0.08, 0.72)
    add_sfx("assets/audio/sfx/sfx_enemy_die.wav", 8.1, 0.80)

    # Dash & Collect scene
    add_sfx("assets/audio/sfx/sfx_dash.wav", 10.2, 0.80)
    add_sfx("assets/audio/sfx/sfx_pickup_gold.wav", 11.2, 0.80)
    add_sfx("assets/audio/sfx/sfx_pickup_hp.wav", 12.6, 0.80)

    # Energy Full + Skill Q scene
    add_sfx("assets/audio/sfx/sfx_energy_full.wav", 14.3, 0.85)
    add_sfx("assets/audio/sfx/sfx_skill_q.wav", 15.2, 0.90)
    add_sfx("assets/audio/sfx/sfx_hit_armor.wav", 15.7, 0.70)
    add_sfx("assets/audio/sfx/sfx_enemy_die.wav", 16.4, 0.80)

    # Boss Spawn + Battle scene
    add_sfx("assets/audio/sfx/sfx_boss_spawn.wav", 17.8, 0.95)
    add_sfx("assets/audio/sfx/sfx_sword_slash.wav", 20.4, 0.80)
    add_sfx("assets/audio/sfx/sfx_hit_armor.wav", 20.6, 0.85)
    add_sfx("assets/audio/sfx/sfx_player_hurt.wav", 22.0, 0.75)

    peak = np.max(np.abs(mix))
    if peak > 1e-6:
        mix = mix * (0.90 / peak)
    pcm = (np.clip(mix, -1.0, 1.0) * 32767.0).astype(np.int16)
    with wave.open(wav_out, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())
    print(f"Built trailer audio mix: {wav_out}")


def render_trailer() -> None:
    print("Loading assets for trailer...")
    menu_bg = make_menu_bg(W, H)
    floor_bg = make_tiled_floor(W, H)
    logo = load_rgba("sprites/ui/game_logo.png")
    logo_lg = logo.resize((760, int(logo.height * 760 / logo.width)), Image.Resampling.LANCZOS)
    logo_sm = logo.resize((580, int(logo.height * 580 / logo.width)), Image.Resampling.LANCZOS)

    # HUD bar pieces (210x61)
    hp_under = load_rgba("sprites/ui/hp_bar_under.png").resize((210, 61), Image.Resampling.LANCZOS)
    hp_fill = load_rgba("sprites/ui/hp_bar_fill.png").resize((142, 16), Image.Resampling.LANCZOS)
    hp_over = load_rgba("sprites/ui/hp_bar_over.png").resize((210, 61), Image.Resampling.LANCZOS)
    en_under = load_rgba("sprites/ui/energy_bar_under.png").resize((210, 61), Image.Resampling.LANCZOS)
    en_fill = load_rgba("sprites/ui/energy_bar_fill.png").resize((142, 16), Image.Resampling.LANCZOS)
    en_over = load_rgba("sprites/ui/energy_bar_over.png").resize((210, 61), Image.Resampling.LANCZOS)

    # Player sprites
    p_walk_r = [load_tight(f"sprites/player/walk_right/walk_right_{i}.png", 140) for i in range(4)]
    p_atk_r = [load_tight(f"sprites/player/attack_right/frame_{i}.png", 150) for i in range(6)]
    p_spin = [
        load_tight("sprites/player/player_right.png", 145),
        load_tight("sprites/player/player_down.png", 145),
        load_tight("sprites/player/player_left.png", 145),
        load_tight("sprites/player/player_up.png", 145),
    ]
    dash_fx = [load_tight(f"sprites/effects/dash/dash_frame_{i}.png", 90) for i in range(4)]

    # Enemy sprites
    e_walk_l = [load_tight(f"sprites/enemy/walk_left/walk_left_{i}.png", 122) for i in range(4)]
    e_atk_l = [load_tight(f"sprites/enemy/attack_left/attack_left_{i}.png", 132) for i in range(6)]

    # Boss sprites
    b_walk = [load_tight(f"sprites/boss/walk/walk_{i}.png", 265, flip_x=True) for i in range(7)]
    b_cleave = [load_tight(f"sprites/boss/cleave/cleave_{i}.png", 320, flip_x=False) for i in range(6)]
    b_whirl = [load_tight(f"sprites/boss/whirlwind/whirlwind_{i}.png", 285) for i in range(4)]
    b_ring = load_tight("sprites/boss/projectile/boss_ring.png", 86)

    # Items
    item_gold = load_tight("sprites/ui/item_gold.png", 72)
    item_hp = load_tight("sprites/ui/item_health.png", 72)

    raw_video = os.path.join("build", "_trailer_video_only.mp4")
    raw_audio = os.path.join("build", "_trailer_audio.wav")
    final_mp4 = os.path.join("build", "SurviveInDungeon_Trailer.mp4")

    build_audio_track(raw_audio)

    fourcc = cv2.VideoWriter_fourcc(*"mp4v")
    writer = cv2.VideoWriter(raw_video, fourcc, FPS, (W, H))

    print(f"Rendering {TOTAL_FRAMES} frames ({TOTAL_DUR:.0f}s @ {FPS}fps)...")
    for f in range(TOTAL_FRAMES):
        t = f / FPS

        # ==============================================================
        # SCENE 1 (0.0 - 4.8s): INTRO + TITLE + PLATFORM CALLOUT
        # ==============================================================
        if t < 4.8:
            frame = menu_bg.copy()
            d = ImageDraw.Draw(frame)
            fade = min(1.0, t / 0.7)
            logo_scale = 0.88 + 0.12 * min(1.0, t / 0.8) + 0.015 * np.sin(t * 2.5)
            paste_centered(frame, logo_lg, W / 2, 240 + np.sin(t * 2.2) * 6, scale=logo_scale, alpha=fade)

            if t > 1.0:
                a2 = min(1.0, (t - 1.0) / 0.5)
                draw_text_outline(d, (W / 2, 415), "2D ACTION SURVIVAL ARCADE", FONT_SUB,
                                  fill=(110, 235, 255, int(255 * a2)), ow=3)
            if t > 1.8:
                draw_pill_badge(frame, W // 2 - 220, 515, 390, 56, "WEB BROWSER (HTML5 - NO DOWNLOAD)",
                                border_col=(60, 230, 255, 240))
                draw_pill_badge(frame, W // 2 + 220, 515, 360, 56, "PC / WINDOWS (KEYBOARD & MOUSE)",
                                border_col=(255, 200, 70, 240))
            if t > 2.6:
                draw_text_outline(d, (W / 2, 610), "PLAY FREE ON ITCH.IO  •  HEIN-FLOIDWELL.ITCH.IO",
                                  FONT_SMALL, fill=(255, 225, 120, 255), ow=2)

        # ==============================================================
        # SCENE 2 (4.8 - 9.5s): CORE LOOP 1 — FIGHT THE SKELETON HORDE
        # ==============================================================
        elif t < 9.5:
            lt = t - 4.8
            frame = floor_bg.copy()
            d = ImageDraw.Draw(frame)

            # Animated knight moving right and slashing skeletons
            px = 260 + min(260, lt * 95)
            py = 420
            slash_window = (0.9 <= lt <= 1.5) or (1.8 <= lt <= 2.4) or (2.7 <= lt <= 3.3)
            if slash_window:
                idx = int(((lt * 11) % 6))
                paste_centered(frame, p_atk_r[idx], px, py)
            else:
                paste_centered(frame, p_walk_r[int(lt * 8.5) % 4], px, py)

            # 2 Skeleton enemies approaching from right
            ex1 = 760 - min(145, lt * 65)
            if lt < 3.35:
                e_sp = e_atk_l[int(lt * 10) % 6] if lt > 2.0 else e_walk_l[int(lt * 7.5) % 4]
                paste_centered(frame, e_sp, ex1, 420)
                if slash_window and lt > 1.0:
                    # Hit flash spark
                    ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
                    od = ImageDraw.Draw(ov)
                    od.ellipse([ex1 - 45, 375, ex1 + 45, 465], fill=(255, 255, 255, 140))
                    frame.alpha_composite(ov)
            ex2 = 960 - min(180, lt * 55)
            paste_centered(frame, e_walk_l[int(lt * 7.5 + 2) % 4], ex2, 470)

            draw_hud_overlay(frame, 0.92, 0.45 + lt * 0.08, 20, 12 if lt > 3.3 else 11,
                             hp_under, hp_fill, hp_over, en_under, en_fill, en_over)

            # Core loop banner at bottom
            draw_pill_badge(frame, W // 2, 638, 860, 62,
                            "CORE LOOP 1/4:  LAWANI GELOMBANG TENGKORAK BERZIRAH (WASD + SPACE)",
                            bg_col=(10, 14, 24, 230), border_col=(70, 225, 255, 235), font=FONT_BADGE)

        # ==============================================================
        # SCENE 3 (9.5 - 14.0s): CORE LOOP 2 — DASH & COLLECT GOLD / HP
        # ==============================================================
        elif t < 14.0:
            lt = t - 9.5
            frame = floor_bg.copy()

            # Dash burst between lt = 0.6..1.2
            px = 230 + min(640, lt * 165)
            py = 420
            if 0.6 <= lt <= 1.2:
                df_i = min(3, int((lt - 0.6) / 0.15))
                paste_centered(frame, dash_fx[df_i], px - 75, py + 35, scale=1.35)
                paste_centered(frame, p_walk_r[0], px - 45, py, alpha=0.35)

            paste_centered(frame, p_walk_r[int(lt * 9.5) % 4], px, py)

            # Gold pickup at x=540, collected around lt=1.8
            if lt < 1.85:
                paste_centered(frame, item_gold, 540, 410 + np.sin(lt * 6) * 8)
            # HP pickup at x=760, collected around lt=3.1
            if lt < 3.15:
                paste_centered(frame, item_hp, 760, 410 + np.sin(lt * 6 + 1.5) * 8)

            hp_val = 0.65 if lt < 3.15 else 0.95
            gold_val = 20 if lt < 1.85 else 30
            draw_hud_overlay(frame, hp_val, 0.72 + min(0.25, lt * 0.06), gold_val, 14,
                             hp_under, hp_fill, hp_over, en_under, en_fill, en_over)

            draw_pill_badge(frame, W // 2, 638, 920, 62,
                            "CORE LOOP 2/4:  DASH [SHIFT]  •  AMBIL GOLD & HEALTH [E] LEWAT RADAR",
                            bg_col=(10, 14, 24, 230), border_col=(255, 205, 65, 240), font=FONT_BADGE)

        # ==============================================================
        # SCENE 4 (14.0 - 17.6s): CORE LOOP 3 — ENERGY 100% -> SKILL Q!
        # ==============================================================
        elif t < 17.6:
            lt = t - 14.0
            frame = floor_bg.copy()
            cx, cy = W / 2, 395

            if lt >= 1.1:
                # Spinning whirlwind aura
                ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
                od = ImageDraw.Draw(ov)
                r1 = 155 + int(15 * np.sin(lt * 20))
                od.ellipse([cx - r1, cy - r1, cx + r1, cy + r1],
                           fill=(40, 210, 255, 75), outline=(140, 245, 255, 210), width=6)
                r2 = 105 + int(10 * np.cos(lt * 25))
                od.ellipse([cx - r2, cy - r2, cx + r2, cy + r2],
                           outline=(255, 255, 255, 190), width=4)
                frame.alpha_composite(ov)
                paste_centered(frame, p_spin[int(lt * 16) % 4], cx, cy, scale=1.08)
            else:
                paste_centered(frame, p_walk_r[int(lt * 8) % 4], cx, cy)

            # Surrounding enemies getting blown back after lt=1.2
            for idx, (ang, base_d) in enumerate([(0.3, 190), (2.2, 200), (3.8, 185), (5.5, 210)]):
                dist = base_d + max(0.0, (lt - 1.2) * 180)
                ex = cx + np.cos(ang) * dist
                ey = cy + np.sin(ang) * dist * 0.65
                alpha_e = max(0.0, 1.0 - max(0.0, (lt - 1.8) / 0.8))
                paste_centered(frame, e_walk_l[idx % 4], ex, ey, alpha=alpha_e)

            en_val = 1.0 if lt < 1.1 else max(0.0, 1.0 - (lt - 1.1) * 0.4)
            draw_hud_overlay(frame, 0.95, en_val, 40, 18 if lt > 2.3 else 14,
                             hp_under, hp_fill, hp_over, en_under, en_fill, en_over)

            draw_pill_badge(frame, W // 2, 638, 920, 62,
                            "CORE LOOP 3/4:  ENERGI 100%  ->  LEPASKAN SKILL BERPUTAR 360° [Q]",
                            bg_col=(10, 20, 34, 235), border_col=(60, 235, 255, 245), font=FONT_BADGE)

        # ==============================================================
        # SCENE 5 (17.6 - 24.8s): CORE LOOP 4 + OBJECTIVE — LORD REAPER BOSS!
        # ==============================================================
        elif t < 24.8:
            lt = t - 17.6
            frame = floor_bg.copy()
            d = ImageDraw.Draw(frame)

            # Boss on right, Knight on left
            px, py = 360 + int(np.sin(lt * 2.5) * 40), 430
            bx, by = 860 - min(90, lt * 22), 400

            # Boss animation cycles: walk -> cleave -> whirlwind
            if lt < 2.2:
                paste_centered(frame, b_walk[int(lt * 8) % 7], bx, by)
            elif lt < 4.5:
                paste_centered(frame, b_cleave[int((lt - 2.2) * 5) % 6], bx - 25, by - 10)
            else:
                paste_centered(frame, b_whirl[int((lt - 4.5) * 10) % 4], bx, by)

            # Spinning Golden Chakram flying toward knight
            if 1.4 < lt < 4.2:
                ring_x = bx - 80 - (lt - 1.4) * 230
                paste_centered(frame, b_ring, ring_x, 415, angle=lt * 540)

            # Knight attacking back
            if 2.6 < lt < 3.6:
                paste_centered(frame, p_atk_r[int((lt - 2.6) * 12) % 6], px + 40, py)
            else:
                paste_centered(frame, p_walk_r[int(lt * 9) % 4], px, py)

            # Red damage vignette flash at lt = 4.3..4.9
            if 4.3 <= lt <= 4.9:
                vig_i = (1.0 - (lt - 4.3) / 0.6) * 0.65
                yy, xx = np.mgrid[0:H, 0:W]
                dist_v = np.sqrt(((xx - W / 2) / (W * 0.5)) ** 2 + ((yy - H / 2) / (H * 0.5)) ** 2)
                vm = np.clip((dist_v - 0.45) / 0.65, 0.0, 1.0) * vig_i
                v_arr = np.zeros((H, W, 4), dtype=np.uint8)
                v_arr[:, :, 0] = 225
                v_arr[:, :, 1] = 15
                v_arr[:, :, 2] = 25
                v_arr[:, :, 3] = (vm * 255).astype(np.uint8)
                frame.alpha_composite(Image.fromarray(v_arr))

            boss_hp = max(0.35, 1.0 - lt * 0.08)
            draw_hud_overlay(frame, 0.70 if lt > 4.4 else 0.90, 0.85, 50, 22,
                             hp_under, hp_fill, hp_over, en_under, en_fill, en_over, boss_hp_pct=boss_hp)

            # Warning banner during first 1.8s, then Objective callout
            if lt < 2.0:
                draw_pill_badge(frame, W // 2, 130, 680, 50,
                                "PERINGATAN: LORD REAPER MUNCUL TIAP 1 MENIT!",
                                bg_col=(45, 8, 12, 235), border_col=(255, 65, 75, 255),
                                text_col=(255, 225, 110, 255), font=FONT_BADGE)

            draw_pill_badge(frame, W // 2, 638, 1020, 62,
                            "OBJEKTIF:  BERTAHAN HIDUP  •  KUMPULKAN GOLD  •  KALAHKAN LORD REAPER!",
                            bg_col=(24, 10, 14, 235), border_col=(255, 80, 80, 245),
                            text_col=(255, 235, 180, 255), font=FONT_BADGE)

        # ==============================================================
        # SCENE 6 (24.8 - 30.0s): OUTRO — PLATFORM + OBJECTIVE RECAP + ITCH.IO CTA
        # ==============================================================
        else:
            lt = t - 24.8
            frame = menu_bg.copy()
            d = ImageDraw.Draw(frame)

            paste_centered(frame, logo_sm, W / 2, 145 + np.sin(lt * 2.5) * 4)

            # Objective card
            ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
            od = ImageDraw.Draw(ov)
            od.rounded_rectangle([160, 260, W - 160, 470], radius=16,
                                 fill=(10, 14, 24, 220), outline=(80, 215, 240, 210), width=3)
            draw_text_outline(od, (W / 2, 298), "OBJEKTIF & PLATFORM", FONT_SUB,
                              fill=(255, 215, 95, 255), ow=2)
            draw_text_outline(od, (W / 2, 348), "Bertahan hidup di dungeon, kumpulkan Gold, & taklukkan Lord Reaper!",
                              FONT_BODY, fill=(235, 242, 250, 255), ow=2)
            draw_text_outline(od, (W / 2, 396), "PLATFORM:  Web Browser (HTML5 - Tanpa Download)  &  PC Windows",
                              FONT_BODY, fill=(100, 235, 255, 255), ow=2)
            draw_text_outline(od, (W / 2, 440), "Dummy Project Tugas Akhir  •  100% AI-Assisted (Godot 4)",
                              FONT_SMALL, fill=(185, 200, 220, 255), ow=1)
            frame.alpha_composite(ov)

            # Glowing itch.io CTA pill
            pulse = 1.0 + 0.03 * np.sin(lt * 6.0)
            draw_pill_badge(frame, W // 2, 560, int(680 * pulse), 68,
                            "MAIN SEKARANG GRATIS:  HEIN-FLOIDWELL.ITCH.IO",
                            bg_col=(185, 32, 55, 245), border_col=(255, 220, 100, 255),
                            text_col=(255, 255, 255, 255), font=FONT_SUB)

            # Fade out final 0.7s
            if lt > 4.5:
                fade_out = np.clip((lt - 4.5) / 0.7, 0.0, 1.0)
                black = Image.new("RGBA", (W, H), (0, 0, 0, int(fade_out * 255)))
                frame.alpha_composite(black)

        # Write BGR frame to OpenCV VideoWriter
        bgr = cv2.cvtColor(np.array(frame.convert("RGB")), cv2.COLOR_RGB2BGR)
        writer.write(bgr)

    writer.release()
    print("Raw video written! Muxing H.264 + AAC audio with ffmpeg...")

    import imageio_ffmpeg
    ffmpeg_exe = imageio_ffmpeg.get_ffmpeg_exe()
    cmd = [
        ffmpeg_exe, "-y",
        "-i", raw_video,
        "-i", raw_audio,
        "-c:v", "libx264",
        "-preset", "medium",
        "-crf", "20",
        "-pix_fmt", "yuv420p",
        "-c:a", "aac",
        "-b:a", "192k",
        "-shortest",
        final_mp4,
    ]
    subprocess.run(cmd, check=True)

    # Clean up temp files
    for tmp in (raw_video, raw_audio):
        if os.path.exists(tmp):
            os.remove(tmp)

    size_mb = os.path.getsize(final_mp4) / (1024 * 1024)
    print(f"=== TRAILER READY: {final_mp4} ({size_mb:.2f} MB) ===")


if __name__ == "__main__":
    render_trailer()
