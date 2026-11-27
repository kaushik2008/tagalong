"""Draws the TagAlong icon (gold "TA" on a navy tile) and writes every copy
of it the app needs. Run it again after changing a colour or a shape:

    python tool/make_icons.py

It writes:
  android/app/src/main/res/mipmap-*/ic_launcher.png      home-screen icon (older Android)
  android/app/src/main/res/drawable/ic_launcher_foreground.xml   home-screen icon (Android 8+)
  android/app/src/main/res/drawable/ic_notification.xml  small white icon on notifications
  web/favicon.png, web/icons/Icon-*.png                  browser tab and "install app" icons

Only Python's standard library is used. The letters are drawn as plain
shapes (no font file needed) on a 100 x 100 grid, the same proportions as the
tile on the sign-in page.
"""
import math
import os
import struct
import zlib

NAVY = (0x0B, 0x1F, 0x3A)
GOLD = (0xFD, 0xB5, 0x15)

# ---- The letters, on a 100 x 100 tile ---------------------------------------
# Each shape is a list of corner points. Shapes may overlap; together they
# make the letters. Capital height runs from y = 35 to y = 65.
LETTERS = [
    # T: the bar, then the stem.
    [(24.5, 35), (48.5, 35), (48.5, 41.4), (24.5, 41.4)],
    [(33.3, 35), (39.7, 35), (39.7, 65), (33.3, 65)],
    # A: left leg, right leg, crossbar.
    [(46.5, 65), (53.4, 65), (64.1, 35), (57.2, 35)],
    [(75.5, 65), (68.6, 65), (57.9, 35), (64.8, 35)],
    [(52, 52.5), (70, 52.5), (70, 58), (52, 58)],
]
# Corner rounding of the tile, as a share of its side (22 of 76 on the
# sign-in page).
CORNER = 22 / 76


# ---- Drawing ----------------------------------------------------------------

def _row_spans(shape, y):
    """Where a horizontal line at height y is inside the shape."""
    xs = []
    for i, (x1, y1) in enumerate(shape):
        x2, y2 = shape[(i + 1) % len(shape)]
        if (y1 <= y < y2) or (y2 <= y < y1):
            xs.append(x1 + (y - y1) * (x2 - x1) / (y2 - y1))
    xs.sort()
    return list(zip(xs[0::2], xs[1::2]))


def _merge(spans):
    merged = []
    for a, b in sorted(spans):
        if merged and a <= merged[-1][1]:
            merged[-1] = (merged[-1][0], max(merged[-1][1], b))
        else:
            merged.append((a, b))
    return merged


def _tile_span(left, top, side, radius, y):
    """One row of a rounded square."""
    if y < top or y >= top + side:
        return []
    inset = 0.0
    if y < top + radius:
        dy = top + radius - y
        inset = radius - math.sqrt(max(radius * radius - dy * dy, 0))
    elif y > top + side - radius:
        dy = y - (top + side - radius)
        inset = radius - math.sqrt(max(radius * radius - dy * dy, 0))
    return [(left + inset, left + side - inset)]


def _add(row, spans, weight):
    """Adds each span's share of every pixel it touches to the row."""
    for a, b in spans:
        a, b = max(a, 0.0), min(b, float(len(row)))
        for i in range(int(a), int(math.ceil(b))):
            row[i] += (min(b, i + 1) - max(a, i)) * weight


def _over(top_rgb, top_a, under):
    """Puts a colour with the given strength on top of a pixel."""
    r, g, b, a = under
    out_a = top_a + a * (1 - top_a)
    if out_a <= 0:
        return (0, 0, 0, 0.0)
    mix = lambda t, u: (t * top_a + u * a * (1 - top_a)) / out_a
    return (mix(top_rgb[0], r), mix(top_rgb[1], g), mix(top_rgb[2], b), out_a)


def draw(size, margin=0.0, letter_scale=1.0, square=False):
    """The icon as rows of (r, g, b, a) pixels.

    margin        empty space around the tile, as a share of the picture
    letter_scale  1.0 = the sign-in page's proportions
    square        fill the whole picture with navy (no rounded corners)
    """
    side = size * (1 - 2 * margin)
    left = top = size * margin
    radius = 0 if square else side * CORNER
    unit = side / 100 * letter_scale
    shift = left + side * (1 - letter_scale) / 2
    letters = [[(shift + x * unit, shift + y * unit) for x, y in shape]
               for shape in LETTERS]

    steps = 8  # lines sampled per pixel row, for smooth edges
    pixels = []
    for j in range(size):
        tile = [0.0] * size
        ink = [0.0] * size
        for k in range(steps):
            y = j + (k + 0.5) / steps
            _add(tile, _tile_span(left, top, side, radius, y), 1 / steps)
            spans = [s for shape in letters for s in _row_spans(shape, y)]
            _add(ink, _merge(spans), 1 / steps)
        row = []
        for i in range(size):
            pixel = _over(NAVY, min(tile[i], 1.0), (0, 0, 0, 0.0))
            pixel = _over(GOLD, min(ink[i], 1.0) * min(tile[i], 1.0), pixel)
            row.append(pixel)
        pixels.append(row)
    return pixels


def write_png(path, pixels):
    size = len(pixels)
    raw = bytearray()
    for row in pixels:
        raw.append(0)
        for r, g, b, a in row:
            raw += bytes((round(r), round(g), round(b), round(a * 255)))

    def chunk(kind, data):
        body = kind + data
        return struct.pack('>I', len(data)) + body + struct.pack(
            '>I', zlib.crc32(body) & 0xFFFFFFFF)

    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'wb') as f:
        f.write(b'\x89PNG\r\n\x1a\n')
        f.write(chunk(b'IHDR', struct.pack('>IIBBBBB', size, size, 8, 6, 0, 0, 0)))
        f.write(chunk(b'IDAT', zlib.compress(bytes(raw), 9)))
        f.write(chunk(b'IEND', b''))
    print('wrote', path.replace('\\', '/'))


# ---- Android's drawn-from-shapes icons --------------------------------------

def _path_data(scale, dx, dy):
    parts = []
    for shape in LETTERS:
        points = ['%.2f,%.2f' % (dx + x * scale, dy + y * scale) for x, y in shape]
        parts.append('M' + ' L'.join(points) + ' Z')
    return ' '.join(parts)


def write_vector(path, size, color, scale, dx, dy, note):
    xml = '''<?xml version="1.0" encoding="utf-8"?>
<!-- %s
     Made by tool/make_icons.py; change the shapes there, not here. -->
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="%ddp"
    android:height="%ddp"
    android:viewportWidth="%d"
    android:viewportHeight="%d">
    <path
        android:fillColor="%s"
        android:pathData="%s" />
</vector>
''' % (note, size, size, size, size, color, _path_data(scale, dx, dy))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w', encoding='utf8', newline='\n') as f:
        f.write(xml)
    print('wrote', path.replace('\\', '/'))


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    res = os.path.join(root, 'android', 'app', 'src', 'main', 'res')
    web = os.path.join(root, 'web')

    # Home-screen icon for Android 7 and older: one picture per screen density.
    for folder, size in [('mipmap-mdpi', 48), ('mipmap-hdpi', 72),
                         ('mipmap-xhdpi', 96), ('mipmap-xxhdpi', 144),
                         ('mipmap-xxxhdpi', 192)]:
        write_png(os.path.join(res, folder, 'ic_launcher.png'),
                  draw(size, margin=0.06))

    # Android 8+ builds the icon from a navy background (values/colors.xml)
    # and these letters, and cuts it to the phone's own icon shape. The
    # picture is 108 wide, of which the middle 66 is always visible.
    write_vector(os.path.join(res, 'drawable', 'ic_launcher_foreground.xml'),
                 108, '#%02X%02X%02X' % GOLD, 0.66, 21, 21,
                 'The gold "TA" of the home-screen icon (Android 8 and later).')

    # Notifications show a small one-colour icon; Android tints it itself.
    scale = 20 / 51
    write_vector(os.path.join(res, 'drawable', 'ic_notification.xml'),
                 24, '#FFFFFF', scale, 2 - 24.5 * scale, 12 - 50 * scale,
                 'The small "TA" shown on phone notifications.')

    # The website: browser tab, and the icons used when it is installed.
    write_png(os.path.join(web, 'favicon.png'), draw(48))
    write_png(os.path.join(web, 'icons', 'Icon-192.png'), draw(192, margin=0.06))
    write_png(os.path.join(web, 'icons', 'Icon-512.png'), draw(512, margin=0.06))
    # "Maskable": the phone cuts its own shape out of a full square, so the
    # letters stay well inside.
    write_png(os.path.join(web, 'icons', 'Icon-maskable-192.png'),
              draw(192, letter_scale=0.8, square=True))
    write_png(os.path.join(web, 'icons', 'Icon-maskable-512.png'),
              draw(512, letter_scale=0.8, square=True))


if __name__ == '__main__':
    main()
