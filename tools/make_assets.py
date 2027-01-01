"""Vẽ icon, icon tab và ảnh khởi động. Chỉ dùng thư viện chuẩn: python make_assets.py"""
import math, os, struct, zlib

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Resources")
BG, AMBER = (15, 15, 15), (242, 169, 59)

def png(name, w, h, pixel, alpha=False):
    n = 4 if alpha else 3
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        for x in range(w):
            raw += bytes(pixel(x, y)[:n])
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    with open(os.path.join(OUT, name), "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6 if alpha else 2, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b""))

def cover(inside, x, y, size, ss=4):
    hit = sum(inside((x + (i + .5) / ss) / size, (y + (j + .5) / ss) / size) for i in range(ss) for j in range(ss))
    return hit / (ss * ss)

def clamp(t):
    return max(0., min(1., t))

def segment(x, y, ax, ay, bx, by):
    dx, dy = bx - ax, by - ay
    t = clamp(((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy))
    return math.hypot(x - ax - t * dx, y - ay - t * dy)

# Các hàm dưới trả khoảng cách tới mép hình (âm là bên trong), đơn vị là cạnh ảnh.
def letter(x, y):
    """Chữ V nét tròn."""
    return min(segment(x, y, .2, .29, .5, .77), segment(x, y, .8, .29, .5, .77)) - .075

def play(x, y):
    """Tam giác phát nằm trong lòng chữ V."""
    p = ((.44, .23), (.60, .33), (.44, .43))
    edges = [(p[i], p[(i + 1) % 3]) for i in range(3)]
    d = min(segment(x, y, *a, *b) for a, b in edges)
    inside = all((b[0] - a[0]) * (y - a[1]) - (b[1] - a[1]) * (x - a[0]) >= 0 for a, b in edges)
    return (-d if inside else d) - .018

def rounded(x, y, r=10 / 57):
    """Khung bo góc đúng tỉ lệ icon iOS 6."""
    qx, qy = abs(x - .5) - .5 + r, abs(y - .5) - .5 + r
    return math.hypot(max(qx, 0), max(qy, 0)) + min(max(qx, qy), 0) - r

def mix(a, b, t):
    return tuple(round(p + (q - p) * t) for p, q in zip(a, b))

def icon(name, s):
    def pixel(px, py):
        x, y = (px + .5) / s, (py + .5) / s
        fill = lambda d: clamp(.5 - d * s)
        edge = rounded(x, y)
        c = mix((58, 150, 170), (14, 52, 72), y)
        for shape, top, bottom in ((letter, (255, 255, 255), (208, 224, 230)), (play, (255, 205, 92), (240, 140, 30))):
            c = mix(c, (4, 22, 32), .5 * clamp(1 - shape(x, y - .022) / .045))    # bóng đổ
            c = mix(c, mix(top, bottom, clamp((y - .2) / .6)), fill(shape(x, y)))
        gloss = fill(math.hypot(x - .5, y + .62) - 1.1)                          # mảng bóng cong kiểu iOS 6
        c = mix(c, (255, 255, 255), gloss * (.36 - .5 * y))
        rim = clamp(1 - abs(edge + 1 / s) * s)                                   # viền sáng trên, tối dưới
        c = mix(c, (255, 255, 255) if y < .5 else (0, 0, 0), rim * abs(y - .5) * .8)
        return c + (round(255 * fill(edge)),)
    png(name, s, s, pixel, True)

def splash(name, w, h):
    m = w * 2 // 5
    ox, oy = (w - m) // 2, (h - m) // 2
    def pixel(px, py):
        x, y = (px + .5 - ox) / m, (py + .5 - oy) / m
        if not (0 <= x < 1 and 0 <= y < 1):
            return BG
        return mix(mix(BG, (243, 241, 234), clamp(.5 - letter(x, y) * m)), AMBER, clamp(.5 - play(x, y) * m))
    png(name, w, h, pixel)

def home(u, v):
    roof = .12 <= v <= .5 and abs(u - .5) <= (v - .12) * 1.08
    return roof or (.5 <= v <= .88 and .2 <= u <= .8 and not (.42 <= u <= .58 and v > .62))

def search(u, v):
    d = math.hypot(u - .42, v - .42)
    a, b = (u - .42 + v - .42) / 2 ** .5, (u - v) / 2 ** .5
    return .2 <= d <= .31 or (.28 <= a <= .62 and abs(b) <= .065)

def subs(u, v):
    if .44 <= v <= .88:
        return .1 <= u <= .9
    return (.28 <= v <= .36 and .18 <= u <= .82) or (.12 <= v <= .2 and .28 <= u <= .72)

def account(u, v):
    return math.hypot(u - .5, v - .32) <= .19 or (v <= .88 and ((u - .5) / .38) ** 2 + ((v - .9) / .32) ** 2 <= 1)

for n, s in (("Icon.png", 57), ("Icon@2x.png", 114), ("Icon-72.png", 72), ("Icon-72@2x.png", 144)):
    icon(n, s)
for n, w, h in (("Default.png", 320, 480), ("Default@2x.png", 640, 960), ("Default-568h@2x.png", 640, 1136)):
    splash(n, w, h)
for n, f in (("tab-home", home), ("tab-search", search), ("tab-subs", subs), ("tab-account", account)):
    for suffix, s in (("", 30), ("@2x", 60)):
        png(n + suffix + ".png", s, s, lambda x, y: (255, 255, 255, round(255 * cover(f, x, y, s))), True)
