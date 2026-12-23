import json
import os
from collections import deque
from PIL import Image

ARTIFACT_DIR = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/0015a31e-006b-4fe1-855f-538531c42a5c"
OUT_DIR = "assets/sprites/fish"
META_PATH = "assets/sprites/sprites.json"

SHEETS = [
    ("w3_sheet_1_1797695121730.jpg", [
        "gobie_soufre", "crevette_braise", "blennie_cendre",
        "hippocampe_pyro", "perche_basalte", "crabe_fumeur",
        "poisson_scorie", "rascasse_braise", "anguille_vapeur",
    ]),
    ("w3_sheet_2_1797695123618.jpg", [
        "ver_pompei", "raie_obsidienne", "meduse_lanterne_feu",
        "carpe_orichalque", "nautile_cuivre", "murene_solaire",
        "tortue_forge", "barracuda_lave", "requin_charbon",
    ]),
    ("w3_sheet_3_1797695127428.jpg", [
        "baudroie_fournaise", "salamandre_abyssale", "dragonnet_magma",
        "pieuvre_basalte", "serpent_soufre", "phenix_abysses",
        "boss_crabe_volcan", "boss_homard_braise", "boss_murene_fumeuse",
    ]),
    ("w3_sheet_4_1797695135942.jpg", [
        "boss_tortue_caldeira", "boss_raie_cendre", "boss_golem_orichalque",
        "boss_requin_obsidienne", "boss_hydre_soufre", "boss_kraken_lave",
        "boss_ignis_leviathan", None, None,
    ]),
    ("w4_sheet_1_1797695153371.jpg", [
        "vairon_etoile", "anchois_aurore", "papillon_lune",
        "hippocampe_comete", "exocet_meteore", "crabe_cratere",
        "etoile_filante", "poisson_saturne", "meduse_nebuleuse",
    ]),
    ("w4_sheet_2_1797695162025.jpg", [
        "calmar_prisme", "raie_voile", "ange_astral",
        "carpe_zodiaque", "espadon_lyre", "murene_voie_lactee",
        "tortue_astrolabe", "requin_croissant", "pieuvre_ombre",
    ]),
    ("w4_sheet_3_1797695158735.jpg", [
        "narval_eclipse", "manta_solstice", "anguille_vortex",
        "nautile_temps", "dragon_pulsar", "koi_celeste",
        "boss_meduse_aurore", "boss_crabe_cancer", "boss_narval_comete",
    ]),
]


def remove_white_bg(img: Image.Image) -> Image.Image:
    rgba = img.convert("RGBA")
    w, h = rgba.size
    px = rgba.load()

    def is_bg(r, g, b):
        return r >= 236 and g >= 236 and b >= 236 and max(r, g, b) - min(r, g, b) <= 18

    visited = bytearray(w * h)
    q = deque()

    for x in range(w):
        for y in (0, h - 1):
            idx = y * w + x
            if not visited[idx]:
                r, g, b, _ = px[x, y]
                if is_bg(r, g, b):
                    visited[idx] = 1
                    q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            idx = y * w + x
            if not visited[idx]:
                r, g, b, _ = px[x, y]
                if is_bg(r, g, b):
                    visited[idx] = 1
                    q.append((x, y))

    while q:
        x, y = q.popleft()
        px[x, y] = (0, 0, 0, 0)
        if x > 0:
            idx = y * w + (x - 1)
            if not visited[idx]:
                r, g, b, _ = px[x - 1, y]
                if is_bg(r, g, b):
                    visited[idx] = 1
                    q.append((x - 1, y))
        if x < w - 1:
            idx = y * w + (x + 1)
            if not visited[idx]:
                r, g, b, _ = px[x + 1, y]
                if is_bg(r, g, b):
                    visited[idx] = 1
                    q.append((x + 1, y))
        if y > 0:
            idx = (y - 1) * w + x
            if not visited[idx]:
                r, g, b, _ = px[x, y - 1]
                if is_bg(r, g, b):
                    visited[idx] = 1
                    q.append((x, y - 1))
        if y < h - 1:
            idx = (y + 1) * w + x
            if not visited[idx]:
                r, g, b, _ = px[x, y + 1]
                if is_bg(r, g, b):
                    visited[idx] = 1
                    q.append((x, y + 1))

    # Feather immediate border pixels slightly so there is no harsh white halo.
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            if px[x - 1, y][3] == 0 or px[x + 1, y][3] == 0 or px[x, y - 1][3] == 0 or px[x, y + 1][3] == 0:
                lum = (r + g + b) / 3.0
                if lum > 220 and max(r, g, b) - min(r, g, b) <= 24:
                    na = int(max(0, min(255, (255 - lum) * 7.2)))
                    px[x, y] = (r, g, b, na)

    return rgba


def find_grid_seams(img: Image.Image, cols: int = 3, rows: int = 3):
    rgb = img.convert("RGB")
    w, h = rgb.size
    px = rgb.load()
    row_cnt = [sum(1 for x in range(w) if min(px[x, y]) < 232 or max(px[x, y]) - min(px[x, y]) > 18) for y in range(h)]
    col_cnt = [sum(1 for y in range(h) if min(px[x, y]) < 232 or max(px[x, y]) - min(px[x, y]) > 18) for x in range(w)]

    def best_seam(arr, frac):
        lo = int(len(arr) * (frac - 0.12))
        hi = int(len(arr) * (frac + 0.12))
        mn = min(arr[lo:hi])
        # Center inside the widest contiguous run of minimum-content rows/cols.
        best_start = best_len = 0
        cur_start = cur_len = 0
        for i in range(lo, hi):
            if arr[i] == mn:
                if cur_len == 0:
                    cur_start = i
                cur_len += 1
                if cur_len > best_len:
                    best_start, best_len = cur_start, cur_len
            else:
                cur_len = 0
        return best_start + best_len // 2

    xs = [0] + [best_seam(col_cnt, i / cols) for i in range(1, cols)] + [w]
    ys = [0] + [best_seam(row_cnt, i / rows) for i in range(1, rows)] + [h]
    return xs, ys


def slice_all():
    os.makedirs(OUT_DIR, exist_ok=True)
    with open(META_PATH, "r", encoding="utf-8") as f:
        meta = json.load(f)
    fish_meta = meta.setdefault("fish", {})

    count = 0
    for filename, ids in SHEETS:
        path = os.path.join(ARTIFACT_DIR, filename)
        sheet = Image.open(path).convert("RGBA")
        xs, ys = find_grid_seams(sheet, 3, 3)
        print(f"{filename}: X={xs} Y={ys}")
        for idx, fish_id in enumerate(ids):
            if not fish_id:
                continue
            col = idx % 3
            row = idx // 3
            cell = sheet.crop((xs[col], ys[row], xs[col + 1], ys[row + 1]))
            clean = remove_white_bg(cell)
            bbox = clean.getbbox()
            if not bbox:
                print(f"WARN empty bbox for {fish_id}")
                continue
            cropped = clean.crop(bbox)
            w, h = cropped.size
            max_dim = 360
            if max(w, h) > max_dim:
                scale = max_dim / max(w, h)
                cropped = cropped.resize((max(1, round(w * scale)), max(1, round(h * scale))), Image.Resampling.LANCZOS)
                w, h = cropped.size

            out_path = os.path.join(OUT_DIR, f"{fish_id}.webp")
            cropped.save(out_path, "WEBP", lossless=True, method=6)

            # Estimate mouth y near the rightmost opaque pixels.
            px = cropped.load()
            my_list = []
            for x in range(max(0, w - 8), w):
                for y in range(h):
                    if px[x, y][3] > 120:
                        my_list.append(y)
            mouth_y = round(sum(my_list) / len(my_list)) if my_list else h // 2
            fish_meta[fish_id] = {"w": w, "h": h, "mouth": [max(0, w - 3), mouth_y]}
            count += 1

    with open(META_PATH, "w", encoding="utf-8") as f:
        json.dump(meta, f, indent=1, ensure_ascii=False)
        f.write("\n")

    print(f"Sliced {count} sprites into {OUT_DIR} and updated {META_PATH}")


if __name__ == "__main__":
    slice_all()
