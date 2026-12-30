#!/usr/bin/env python3
"""Procedurally generate the demo GAF assets (test / hero / cover / text).

Everything is drawn from code and written as GAF v5.9 + a single PNG atlas, so the
demo ships no third-party art and needs no GAF Converter.

    python tools/make_demo_assets.py [--out demo/assets]

Outputs: <out>/test.gaf + test.png, hero.gaf + hero.png, cover.gaf + cover.png,
text.gaf + text.png (dynamic text fields; the font comes from <out>/fonts/Cubic_11.ttf).
Only the Python standard library is used.
"""
import math
import struct
import sys
import zlib
from pathlib import Path

TAU = math.pi * 2.0


# --------------------------------------------------------------------------- #
# Rasterizer (RGBA canvas, anti-aliased analytic shapes, PNG out)
# --------------------------------------------------------------------------- #
class Canvas:
    def __init__(self, w, h):
        self.w = w
        self.h = h
        self.buf = bytearray(w * h * 4)

    def blend(self, x, y, color, cov):
        if cov <= 0.0 or x < 0 or y < 0 or x >= self.w or y >= self.h:
            return
        sr, sg, sb = color[0] / 255.0, color[1] / 255.0, color[2] / 255.0
        sa = color[3] / 255.0 * cov
        i = (y * self.w + x) * 4
        dr, dg, db, da = self.buf[i] / 255.0, self.buf[i + 1] / 255.0, self.buf[i + 2] / 255.0, self.buf[i + 3] / 255.0
        oa = sa + da * (1.0 - sa)
        if oa <= 1e-6:
            return
        inv = da * (1.0 - sa)
        self.buf[i] = int(round((sr * sa + dr * inv) / oa * 255.0))
        self.buf[i + 1] = int(round((sg * sa + dg * inv) / oa * 255.0))
        self.buf[i + 2] = int(round((sb * sa + db * inv) / oa * 255.0))
        self.buf[i + 3] = int(round(oa * 255.0))

    def paint(self, inside, bbox, color, ss=3):
        x0 = max(int(math.floor(bbox[0])), 0)
        y0 = max(int(math.floor(bbox[1])), 0)
        x1 = min(int(math.ceil(bbox[2])), self.w)
        y1 = min(int(math.ceil(bbox[3])), self.h)
        steps = [(i + 0.5) / ss for i in range(ss)]
        total = float(ss * ss)
        for y in range(y0, y1):
            for x in range(x0, x1):
                hits = 0
                for sy in steps:
                    for sx in steps:
                        if inside(x + sx, y + sy):
                            hits += 1
                if hits:
                    self.blend(x, y, color, hits / total)


def rect(c, x0, y0, x1, y1, color):
    c.paint(lambda x, y: x0 <= x <= x1 and y0 <= y <= y1, (x0, y0, x1, y1), color)


def rrect(c, x0, y0, x1, y1, r, color):
    r = min(r, (x1 - x0) * 0.5, (y1 - y0) * 0.5)

    def inside(x, y):
        if not (x0 <= x <= x1 and y0 <= y <= y1):
            return False
        cx = min(max(x, x0 + r), x1 - r)
        cy = min(max(y, y0 + r), y1 - r)
        dx = x - cx
        dy = y - cy
        return dx * dx + dy * dy <= r * r

    c.paint(inside, (x0, y0, x1, y1), color)


def ellipse(c, cx, cy, rx, ry, color):
    c.paint(lambda x, y: ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1.0,
            (cx - rx, cy - ry, cx + rx, cy + ry), color)


def circle(c, cx, cy, r, color):
    ellipse(c, cx, cy, r, r, color)


def ring(c, cx, cy, r_out, r_in, color):
    def inside(x, y):
        d = (x - cx) ** 2 + (y - cy) ** 2
        return r_in * r_in <= d <= r_out * r_out
    c.paint(inside, (cx - r_out, cy - r_out, cx + r_out, cy + r_out), color)


def capsule(c, x0, y0, x1, y1, r, color):
    dx = x1 - x0
    dy = y1 - y0
    length2 = dx * dx + dy * dy

    def inside(x, y):
        if length2 <= 1e-9:
            t = 0.0
        else:
            t = max(0.0, min(1.0, ((x - x0) * dx + (y - y0) * dy) / length2))
        px = x0 + dx * t
        py = y0 + dy * t
        return (x - px) ** 2 + (y - py) ** 2 <= r * r

    c.paint(inside, (min(x0, x1) - r, min(y0, y1) - r, max(x0, x1) + r, max(y0, y1) + r), color)


def poly(c, points, color):
    xs = [p[0] for p in points]
    ys = [p[1] for p in points]
    n = len(points)

    def inside(x, y):
        hit = False
        j = n - 1
        for i in range(n):
            xi, yi = points[i]
            xj, yj = points[j]
            if (yi > y) != (yj > y):
                if x < (xj - xi) * (y - yi) / (yj - yi) + xi:
                    hit = not hit
            j = i
        return hit

    c.paint(inside, (min(xs), min(ys), max(xs), max(ys)), color)


def star_points(cx, cy, r_out, r_in, count, rot0=-math.pi / 2):
    pts = []
    for i in range(count * 2):
        r = r_out if i % 2 == 0 else r_in
        a = rot0 + i * math.pi / count
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    return pts


def write_png(path, canvas):
    w, h = canvas.w, canvas.h
    rows = bytearray()
    for y in range(h):
        rows.append(0)
        rows += canvas.buf[y * w * 4:(y + 1) * w * 4]

    def chunk(tag, data):
        out = struct.pack('>I', len(data)) + tag + data
        return out + struct.pack('>I', zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b'\x89PNG\r\n\x1a\n'
    png += chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0))
    png += chunk(b'IDAT', zlib.compress(bytes(rows), 9))
    png += chunk(b'IEND', b'')
    Path(path).write_bytes(png)


def blit(dst, src, dx, dy):
    for y in range(src.h):
        row = src.buf[y * src.w * 4:(y + 1) * src.w * 4]
        o = ((dy + y) * dst.w + dx) * 4
        dst.buf[o:o + src.w * 4] = row


# --------------------------------------------------------------------------- #
# GAF v5.9 writer
# --------------------------------------------------------------------------- #
def utf(s):
    b = s.encode('utf-8')
    return struct.pack('<H', len(b)) + b


def tag(tag_id, payload):
    return struct.pack('<HI', tag_id, len(payload)) + payload


def matrix(tx=0.0, ty=0.0, rot=0.0, sx=1.0, sy=None):
    sy = sx if sy is None else sy
    c = math.cos(rot)
    s = math.sin(rot)
    return (sx * c, sx * s, -sy * s, sy * c, tx, ty)


class Atlas:
    def __init__(self, w, h):
        self.canvas = Canvas(w, h)
        self.elements = []
        self._x = 4
        self._y = 4
        self._row_h = 0

    def add(self, element_id, sprite, pivot=None):
        w, h = sprite.w, sprite.h
        if self._x + w + 4 > self.canvas.w:
            self._x = 4
            self._y += self._row_h + 4
            self._row_h = 0
        if self._y + h + 4 > self.canvas.h:
            raise RuntimeError('atlas %dx%d is full' % (self.canvas.w, self.canvas.h))
        blit(self.canvas, sprite, self._x, self._y)
        pivot = pivot if pivot is not None else (0.0, 0.0)
        self.elements.append({'id': element_id, 'x': self._x, 'y': self._y, 'w': w, 'h': h,
                              'pivot': (float(pivot[0]), float(pivot[1]))})
        self._x += w + 4
        self._row_h = max(self._row_h, h)
        return element_id


class Timeline:
    def __init__(self, tid, frames_count, bounds, pivot=(0.0, 0.0), linkage=''):
        self.id = tid
        self.frames_count = frames_count
        self.bounds = bounds
        self.pivot = pivot
        self.linkage = linkage
        self.objects = []     # (object_id, region_id, type)  type 0 texture / 1 textfield / 2 timeline
        self.masks = []       # (object_id, region_id, type)
        self.frames = [[] for _ in range(frames_count)]
        self.parts = []       # (object_id, name)
        self.sequences = []   # (name, start, end)
        self.text_fields = []  # dicts written by _tag_text_fields

    def textfield(self, tid, text, font, size, width, height, color=0xFFFFFF, align=0,
                  pivot=(0.0, 0.0), multiline=False, word_wrap=False, restrict='',
                  embed_fonts=False, editable=False, selectable=False,
                  display_as_password=False, max_chars=0, block_indent=0, bold=False,
                  bullet=False, indent=0, italic=False, kerning=False, leading=0,
                  left_margin=0, letter_spacing=0.0, right_margin=0, tab_stops=(),
                  target='', underline=False, url=''):
        self.text_fields.append({
            'id': tid, 'pivot': (float(pivot[0]), float(pivot[1])), 'width': float(width),
            'height': float(height), 'text': text, 'embed_fonts': embed_fonts,
            'multiline': multiline, 'word_wrap': word_wrap, 'restrict': restrict,
            'editable': editable, 'selectable': selectable,
            'display_as_password': display_as_password, 'max_chars': max_chars,
            'align': align, 'block_indent': block_indent, 'bold': bold, 'bullet': bullet,
            'color': color, 'font': font, 'indent': indent, 'italic': italic,
            'kerning': kerning, 'leading': leading, 'left_margin': left_margin,
            'letter_spacing': letter_spacing, 'right_margin': right_margin, 'size': size,
            'tab_stops': tuple(tab_stops), 'target': target, 'underline': underline, 'url': url,
        })
        return tid

    def obj(self, oid, region_id, typ=0):
        self.objects.append((oid, region_id, typ))
        return oid

    def mask(self, oid, region_id, typ=0):
        self.masks.append((oid, region_id, typ))
        return oid

    def part(self, oid, name):
        self.parts.append((oid, name))
        return oid

    def sequence(self, name, start, end):
        self.sequences.append((name, start, end))
        return self

    def place(self, frame_index, oid, mat, z=0, alpha=1.0, mask=None, ct=None, filters=None):
        inst = {'id': oid, 'z': z, 'alpha': float(alpha), 'matrix': mat,
                'mask': mask, 'ct': ct, 'filters': filters}
        self.frames[frame_index].append(inst)
        return inst


def filter_blur(blur_x, blur_y):
    return (1, struct.pack('<ff', blur_x, blur_y))


def filter_drop_shadow(argb, blur_x, blur_y, angle, distance, strength, inner=False, knockout=False):
    return (0, struct.pack('<I5fBB', argb, blur_x, blur_y, angle, distance, strength,
                           1 if inner else 0, 1 if knockout else 0))


def filter_glow(argb, blur_x, blur_y, strength, inner=False, knockout=False):
    return (2, struct.pack('<I3fBB', argb, blur_x, blur_y, strength, 1 if inner else 0, 1 if knockout else 0))


def filter_color_matrix(rows):
    """rows: 4 x 5 floats, offsets in 0..255 (GAF stores them that way)."""
    flat = [v for row in rows for v in row]
    assert len(flat) == 20
    return (6, struct.pack('<20f', *flat))


def _tag_atlas(atlas, atlas_id, source_name):
    out = struct.pack('<f', 1.0)                  # scale
    out += struct.pack('<B', 1)                   # atlas count
    out += struct.pack('<I', atlas_id)
    out += struct.pack('<B', 1)                   # source count
    out += utf(source_name) + struct.pack('<f', 1.0)  # source + csf
    out += struct.pack('<I', len(atlas.elements))
    for e in atlas.elements:
        out += struct.pack('<ffff', e['pivot'][0], e['pivot'][1], e['x'], e['y'])
        out += struct.pack('<f', 1.0)             # uniform element scale
        out += struct.pack('<ff', float(e['w']), float(e['h']))
        out += struct.pack('<II', atlas_id, e['id'])
        out += struct.pack('<B', 0)               # no scale9
    return tag(8, out)


def _tag_objects(objects, tag_id):
    out = struct.pack('<I', len(objects))
    for oid, rid, typ in objects:
        out += struct.pack('<IIH', oid, rid, typ)
    return tag(tag_id, out)


def _tag_parts(parts):
    out = struct.pack('<I', len(parts))
    for oid, name in parts:
        out += struct.pack('<I', oid) + utf(name)
    return tag(5, out)


def _tag_sequences(sequences):
    out = struct.pack('<I', len(sequences))
    for name, start, end in sequences:
        out += utf(name) + struct.pack('<hh', start, end)
    return tag(6, out)


def _b(value):
    return struct.pack('<B', 1 if value else 0)


def _tag_text_fields(fields):
    """tag 7: dynamic text fields, field order matches GafParser._read_text_fields."""
    out = struct.pack('<I', len(fields))
    for f in fields:
        out += struct.pack('<I', f['id'])
        out += struct.pack('<ff', *f['pivot'])
        out += struct.pack('<ff', f['width'], f['height'])
        out += utf(f['text'])
        out += _b(f['embed_fonts']) + _b(f['multiline']) + _b(f['word_wrap'])
        out += _b(f['restrict'])
        if f['restrict']:
            out += utf(f['restrict'])
        out += _b(f['editable']) + _b(f['selectable']) + _b(f['display_as_password'])
        out += struct.pack('<I', f['max_chars'])
        out += struct.pack('<I', f['align'])
        out += struct.pack('<I', f['block_indent'])
        out += _b(f['bold']) + _b(f['bullet'])
        out += struct.pack('<I', f['color'])
        out += utf(f['font'])
        out += struct.pack('<I', f['indent'])
        out += _b(f['italic']) + _b(f['kerning'])
        out += struct.pack('<II', f['leading'], f['left_margin'])
        out += struct.pack('<f', float(f['letter_spacing']))
        out += struct.pack('<II', f['right_margin'], f['size'])
        out += struct.pack('<I', len(f['tab_stops']))
        for stop in f['tab_stops']:
            out += struct.pack('<I', stop)
        out += utf(f['target'])
        out += _b(f['underline'])
        out += utf(f['url'])
    return tag(7, out)


def _tag_frames(tl):
    out = struct.pack('<I', tl.frames_count)
    for i in range(tl.frames_count):
        insts = sorted(tl.frames[i], key=lambda a: a['z'])
        out += struct.pack('<IBB', i + 1, 1, 0)   # frame number, has_changes, has_actions
        out += struct.pack('<I', len(insts))
        for inst in insts:
            ct = inst['ct']
            filters = inst['filters'] or []
            out += struct.pack('<BBB', 1 if ct else 0, 1 if inst['mask'] else 0, 1 if filters else 0)
            out += struct.pack('<IIf', inst['id'], inst['z'], inst['alpha'])
            out += struct.pack('<6f', *inst['matrix'])
            if ct:
                out += struct.pack('<7f', *ct)
            if filters:
                out += struct.pack('<B', len(filters))
                for ftype, payload in filters:
                    out += struct.pack('<I', ftype) + payload
            if inst['mask']:
                out += struct.pack('<I', inst['mask'])
    return tag(12, out)


def _tag_timeline(tl, extra=b''):
    body = struct.pack('<II', tl.id, tl.frames_count)
    body += struct.pack('<4f', *tl.bounds)
    body += struct.pack('<2f', *tl.pivot)
    body += struct.pack('<B', 1) + utf(tl.linkage) if tl.linkage else struct.pack('<B', 0)
    body += extra
    if tl.text_fields:
        body += _tag_text_fields(tl.text_fields)
    if tl.objects:
        body += _tag_objects(tl.objects, 10)
    if tl.masks:
        body += _tag_objects(tl.masks, 11)
    if tl.parts:
        body += _tag_parts(tl.parts)
    if tl.sequences:
        body += _tag_sequences(tl.sequences)
    body += _tag_frames(tl)
    body += tag(0, b'')
    return tag(13, body)


def build_gaf(stem, out_dir, stage, atlas, timelines):
    """timelines[0] is the root: it carries the atlas tag."""
    out = struct.pack('<I', 0x474146) + bytes([5, 9]) + struct.pack('<I', 0)
    out += struct.pack('<I', 1) + struct.pack('<f', 1.0)   # scales
    out += struct.pack('<I', 1) + struct.pack('<f', 1.0)   # csfs
    out += tag(9, struct.pack('<BfHH', stage['fps'], 0.0, stage['w'], stage['h']))
    for i, tl in enumerate(timelines):
        extra = _tag_atlas(atlas, 1, stem + '.png') if i == 0 else b''
        out += _tag_timeline(tl, extra)
    out += tag(0, b'')
    out = bytearray(out)
    struct.pack_into('<I', out, 6, len(out) - 10)          # file_length (same convention as GAF Converter)
    gaf_path = out_dir / (stem + '.gaf')
    png_path = out_dir / (stem + '.png')
    gaf_path.write_bytes(bytes(out))
    write_png(png_path, atlas.canvas)
    print('wrote %s (%d bytes), %s (%dx%d, %d elements, %d timelines)' % (
        gaf_path.name, len(out), png_path.name, atlas.canvas.w, atlas.canvas.h,
        len(atlas.elements), len(timelines)))


# --------------------------------------------------------------------------- #
# Shared sprite helpers
# --------------------------------------------------------------------------- #
OUTLINE = (26, 32, 46, 255)


def panel_sprite(w, h, fill, edge=None, r=12):
    s = Canvas(w, h)
    rrect(s, 1, 1, w - 1, h - 1, r, edge or OUTLINE)
    rrect(s, 3, 3, w - 3, h - 3, max(1, r - 2), fill)
    return s


# --------------------------------------------------------------------------- #
# test.gaf  -- lib_clip1: 15 frames, a pulsing square + a nested moving dot
# --------------------------------------------------------------------------- #
def make_test(out_dir):
    atlas = Atlas(64, 48)

    square = Canvas(32, 32)
    rrect(square, 1, 1, 31, 31, 7, OUTLINE)
    rrect(square, 3, 3, 29, 29, 5, (58, 190, 180, 255))
    rrect(square, 5, 5, 27, 15, 4, (128, 232, 222, 255))
    atlas.add(1, square, pivot=(16, 16))

    dot = Canvas(16, 16)
    circle(dot, 8, 8, 7, OUTLINE)
    circle(dot, 8, 8, 5, (250, 210, 80, 255))
    circle(dot, 6.5, 6.5, 1.6, (255, 255, 255, 255))
    atlas.add(2, dot, pivot=(8, 8))

    dot_clip = Timeline(5, 3, (-8, -8, 16, 16), linkage='')
    dot_clip.obj(8, 2)
    for i in range(3):
        dot_clip.place(i, 8, matrix(12.0 * i - 12.0, -4.0 * abs(i - 1) + 2.0), z=1)

    root = Timeline(7, 15, (-160, -90, 320, 180), linkage='lib_clip1')
    root.obj(6, 1)
    root.obj(7, 5, 2)
    for i in range(15):
        phase = TAU * i / 15.0
        root.place(i, 6, matrix(-40.0, 0.0, 0.0, 1.0 + 0.12 * math.sin(phase)), z=1)
        root.place(i, 7, matrix(-40.0, 44.0 + 5.0 * math.sin(phase + 1.0)), z=2)

    build_gaf('test', out_dir, {'fps': 15, 'w': 320, 'h': 180}, atlas, [root, dot_clip])


# --------------------------------------------------------------------------- #
# hero.gaf  -- 'player': a small procedural robot, 7 timelines, 59 frames
# --------------------------------------------------------------------------- #
def hero_sprites(atlas):
    # head: 56x56, pivot at the neck (28, 52)
    head = Canvas(56, 56)
    rrect(head, 26, 6, 30, 22, 1, OUTLINE)
    rrect(head, 27, 6, 29, 22, 0.5, (92, 106, 126, 255))
    circle(head, 28, 7, 5.5, OUTLINE)
    circle(head, 28, 7, 3.6, (250, 210, 80, 255))
    rrect(head, 4, 18, 52, 54, 12, OUTLINE)
    rrect(head, 6, 20, 50, 52, 10, (196, 208, 222, 255))
    rrect(head, 12, 27, 44, 47, 6, (24, 34, 48, 255))
    circle(head, 21, 37, 5, OUTLINE)
    circle(head, 35, 37, 5, OUTLINE)
    circle(head, 21, 37, 3.4, (120, 230, 255, 255))
    circle(head, 35, 37, 3.4, (120, 230, 255, 255))
    rrect(head, 22, 50, 34, 56, 2, (92, 106, 126, 255))
    atlas.add(7, head, pivot=(28, 54))

    # body: 64x56, pivot at the neck top-centre (32, 8)
    body = Canvas(64, 56)
    rrect(body, 4, 4, 60, 54, 10, OUTLINE)
    rrect(body, 6, 6, 58, 52, 8, (164, 178, 196, 255))
    rrect(body, 14, 16, 50, 40, 6, (24, 34, 48, 255))
    circle(body, 24, 28, 5, (120, 230, 255, 255))
    circle(body, 24, 28, 2.2, (230, 250, 255, 255))
    circle(body, 42, 28, 4.5, (250, 210, 80, 255))
    rrect(body, 18, 44, 46, 48, 2, (92, 106, 126, 255))
    atlas.add(8, body, pivot=(32, 8))

    # arm: 20x48, pivot at the shoulder (10, 10)
    arm = Canvas(20, 48)
    capsule(arm, 10, 11, 10, 40, 4.5, OUTLINE)
    capsule(arm, 10, 11, 10, 40, 3.0, (164, 178, 196, 255))
    circle(arm, 10, 10, 8, OUTLINE)
    circle(arm, 10, 10, 6, (92, 106, 126, 255))
    circle(arm, 10, 42, 6.5, OUTLINE)
    circle(arm, 10, 42, 4.8, (250, 210, 80, 255))
    atlas.add(9, arm, pivot=(10, 10))
    atlas.add(10, arm, pivot=(10, 10))

    # leg: 28x52, pivot at the hip (10, 8)
    leg = Canvas(28, 52)
    capsule(leg, 10, 10, 10, 40, 5.0, OUTLINE)
    capsule(leg, 10, 10, 10, 40, 3.4, (148, 162, 180, 255))
    circle(leg, 10, 8, 8, OUTLINE)
    circle(leg, 10, 8, 6, (92, 106, 126, 255))
    rrect(leg, 3, 38, 25, 50, 5, OUTLINE)
    rrect(leg, 5, 40, 23, 48, 3.5, (92, 106, 126, 255))
    atlas.add(11, leg, pivot=(10, 8))
    atlas.add(12, leg, pivot=(10, 8))


def make_hero(out_dir):
    atlas = Atlas(192, 128)
    hero_sprites(atlas)

    # --- part timelines (their own little loops) ---
    head = Timeline(2, 16, (-28, -52, 56, 56))
    head.obj(7, 7)
    for i in range(16):
        ph = TAU * i / 16.0
        head.place(i, 7, matrix(0.0, 1.5 * math.sin(ph), 0.05 * math.sin(ph)), z=1)

    body = Timeline(3, 24, (-32, -8, 64, 56))
    body.obj(8, 8)
    for i in range(24):
        ph = TAU * i / 24.0
        body.place(i, 8, matrix(0.0, 0.0, 0.0, 1.0 + 0.04 * math.sin(ph), 1.0 + 0.03 * math.sin(ph)), z=1)

    arm_left = Timeline(4, 12, (-10, -10, 20, 48))
    arm_left.obj(9, 9)
    for i in range(12):
        ph = TAU * i / 12.0
        arm_left.place(i, 9, matrix(0.0, 0.0, 0.14 * math.sin(ph)), z=1)

    arm_right = Timeline(5, 12, (-10, -10, 20, 48))
    arm_right.obj(10, 10)
    for i in range(12):
        ph = TAU * i / 12.0
        arm_right.place(i, 10, matrix(0.0, 0.0, -0.14 * math.sin(ph)), z=1)

    leg_left = Timeline(6, 16, (-10, -8, 28, 52))
    leg_left.obj(11, 11)
    for i in range(16):
        ph = TAU * i / 16.0
        leg_left.place(i, 11, matrix(0.0, 0.0, 0.09 * math.sin(ph)), z=1)

    leg_right = Timeline(7, 16, (-10, -8, 28, 52))
    leg_right.obj(12, 12)
    for i in range(16):
        ph = TAU * i / 16.0
        leg_right.place(i, 12, matrix(0.0, 0.0, -0.09 * math.sin(ph)), z=1)

    # --- player: 59 frames, sequences idle(1-20) / walk(21-44) / jump(45-59) ---
    frames = 59
    player = Timeline(1, frames, (-110, -140, 220, 230), linkage='player')
    p_head = player.obj(1, 2, 2)
    p_body = player.obj(2, 3, 2)
    p_arm_l = player.obj(3, 4, 2)
    p_arm_r = player.obj(4, 5, 2)
    p_leg_l = player.obj(5, 6, 2)
    p_leg_r = player.obj(6, 7, 2)
    player.part(p_head, 'head')
    player.part(p_body, 'body')
    player.part(p_arm_l, 'arm_left')
    player.part(p_arm_r, 'arm_right')
    player.part(p_leg_l, 'leg_left')
    player.part(p_leg_r, 'leg_right')
    player.sequence('idle', 1, 20).sequence('walk', 21, 44).sequence('jump', 45, 59)

    for i in range(frames):
        bob = 0.0
        body_lift = 0.0
        head_rot = 0.0
        arm_l = 0.0
        arm_r = 0.0
        leg_l = 0.0
        leg_r = 0.0
        if i < 20:                                   # idle
            ph = TAU * i / 20.0
            bob = 1.8 * math.sin(ph)
            arm_l = 0.10 * math.sin(ph)
            arm_r = -0.10 * math.sin(ph)
            leg_l = 0.03 * math.sin(ph)
            leg_r = -0.03 * math.sin(ph)
            head_rot = 0.04 * math.sin(ph + 0.8)
        elif i < 44:                                 # walk
            ph = TAU * (i - 20) / 12.0
            bob = -3.0 * abs(math.sin(ph))
            leg_l = 0.52 * math.sin(ph)
            leg_r = -0.52 * math.sin(ph)
            arm_l = -0.38 * math.sin(ph)
            arm_r = 0.38 * math.sin(ph)
            head_rot = 0.06 * math.sin(ph * 2.0)
        else:                                        # jump
            u = (i - 44) / 14.0
            lift = math.sin(math.pi * u)
            body_lift = -78.0 * lift
            tuck = 0.45 * lift
            leg_l = tuck
            leg_r = tuck
            arm_l = 2.1 * lift
            arm_r = -2.1 * lift
            head_rot = -0.12 * lift
        player.place(i, p_leg_l, matrix(-14.0, 40.0 + body_lift * 0.7, leg_l), z=1)
        player.place(i, p_leg_r, matrix(14.0, 40.0 + body_lift * 0.7, leg_r), z=2)
        player.place(i, p_arm_l, matrix(-27.0, 2.0 + bob + body_lift, arm_l), z=3)
        player.place(i, p_body, matrix(0.0, bob + body_lift), z=4)
        player.place(i, p_arm_r, matrix(27.0, 2.0 + bob + body_lift, arm_r), z=5)
        player.place(i, p_head, matrix(0.0, -6.0 + bob * 0.6 + body_lift, head_rot), z=6)

    build_gaf('hero', out_dir, {'fps': 24, 'w': 640, 'h': 360}, atlas,
              [player, head, body, arm_left, arm_right, leg_left, leg_right])


# --------------------------------------------------------------------------- #
# cover.gaf  -- showcase: mask, colorTransform, colorMatrix, blur, glow, shadow
# --------------------------------------------------------------------------- #
def cover_sprites(atlas):
    # panel 140x100 (pivot centre)
    panel = Canvas(140, 100)
    rrect(panel, 1, 1, 139, 99, 14, OUTLINE)
    rrect(panel, 3, 3, 137, 97, 12, (24, 30, 44, 255))
    rrect(panel, 6, 6, 134, 94, 10, (34, 42, 60, 255))
    atlas.add(1, panel, pivot=(70, 50))

    # tile 96x72 (pivot centre): an icon card the filters act on
    tile = Canvas(96, 72)
    rrect(tile, 1, 1, 95, 71, 10, OUTLINE)
    rrect(tile, 3, 3, 93, 69, 8, (236, 240, 246, 255))
    circle(tile, 48, 36, 22, (250, 120, 90, 255))
    circle(tile, 48, 36, 13, (250, 210, 80, 255))
    circle(tile, 48, 36, 6, (255, 255, 255, 255))
    rect(tile, 12, 56, 84, 62, (198, 206, 220, 255))
    atlas.add(2, tile, pivot=(48, 36))

    # stripes 192x96: scrolling background behind the star mask (pivot centre)
    stripes = Canvas(192, 96)
    for i in range(-6, 20):
        x = i * 24.0
        poly(stripes, [(x, 96), (x + 12, 96), (x + 60, 0), (x + 48, 0)], (96, 200, 255, 255))
    atlas.add(3, stripes, pivot=(96, 48))

    # badge mask 96x96: opaque star shape (pivot centre)
    star = Canvas(96, 96)
    poly(star, star_points(48, 48, 46, 20, 5), (255, 255, 255, 255))
    atlas.add(4, star, pivot=(48, 48))

    # ring 96x96 with a notch dot so rotation is visible (pivot centre)
    ringc = Canvas(96, 96)
    ring(ringc, 48, 48, 44, 30, OUTLINE)
    ring(ringc, 48, 48, 42, 33, (255, 255, 255, 255))
    circle(ringc, 48, 12, 7, (250, 120, 90, 255))
    atlas.add(5, ringc, pivot=(48, 48))

    # bar 16x96 (pivot bottom-centre)
    bar = Canvas(16, 96)
    rrect(bar, 1, 1, 15, 95, 6, OUTLINE)
    rrect(bar, 3, 3, 13, 93, 4, (96, 200, 255, 255))
    atlas.add(6, bar, pivot=(8, 96))


def make_cover(out_dir):
    atlas = Atlas(256, 448)
    cover_sprites(atlas)

    # timeline 2: mask_badge -- stripes scrolling under a star mask
    badge = Timeline(2, 10, (-48, -48, 96, 96))
    b_stripes = badge.obj(32, 3)
    b_mask = badge.mask(31, 4)
    b_ring = badge.obj(33, 5)
    for i in range(10):
        tx = -24.0 * i
        badge.place(i, b_mask, matrix(0.0, 0.0), z=0, alpha=1.0)
        badge.place(i, b_stripes, matrix(tx, 0.0), z=1, mask=b_mask)
        badge.place(i, b_ring, matrix(0.0, 0.0, TAU * i / 10.0, 0.92), z=2, alpha=0.0 if i == 0 else 1.0)

    # timeline 3: tint_card -- colorTransform (r,g,b multipliers + offsets)
    tint = Timeline(3, 20, (-48, -36, 96, 72))
    tint.obj(35, 2)
    for i in range(20):
        ph = TAU * i / 20.0
        ct = [1.0, 0.10 + 0.10 * math.sin(ph),
              1.0, 0.10 + 0.10 * math.sin(ph + TAU / 3.0),
              1.0, 0.10 + 0.10 * math.sin(ph + 2.0 * TAU / 3.0),
              1.0]
        tint.place(i, 35, matrix(0.0, 0.0, 0.02 * math.sin(ph), 0.9), z=1, ct=ct)

    # timeline 4: gray_card -- colorMatrix (luma grayscale)
    gray = Timeline(4, 20, (-48, -36, 96, 72))
    gray.obj(36, 2)
    luma = [0.299, 0.587, 0.114, 0.0, 0.0]
    cm = [luma, luma, luma, [0.0, 0.0, 0.0, 1.0, 0.0]]
    for i in range(20):
        gray.place(i, 36, matrix(0.0, 0.0, 0.0, 0.9), z=1,
                   filters=[filter_color_matrix(cm)])

    # timeline 5: blur_card -- blur filter (parsed, not rendered yet)
    blur = Timeline(5, 12, (-48, -36, 96, 72))
    blur.obj(37, 2)
    for i in range(12):
        amount = 2.0 + 2.0 * math.sin(TAU * i / 12.0)
        blur.place(i, 37, matrix(0.0, 0.0, 0.0, 0.9), z=1, filters=[filter_blur(amount, amount)])

    # timeline 6: shadow_card -- drop shadow filter (parsed, not rendered yet)
    shadow = Timeline(6, 12, (-48, -36, 96, 72))
    shadow.obj(38, 2)
    for i in range(12):
        dist = 4.0 + 3.0 * math.sin(TAU * i / 12.0)
        shadow.place(i, 38, matrix(0.0, 0.0, 0.0, 0.9), z=1,
                     filters=[filter_drop_shadow(0x99000000, 5.0, 5.0, 0.785, dist, 1.0),
                              filter_glow(0x66FFC864, 4.0, 4.0, 1.0)])

    # timeline 7: spin_ring -- rotation loop
    spin = Timeline(7, 36, (-48, -48, 96, 96))
    spin.obj(40, 5)
    for i in range(36):
        spin.place(i, 40, matrix(0.0, 0.0, TAU * i / 36.0, 0.92), z=1)

    # timeline 8: wave_bars -- 5 bars scaling from the bottom
    wave = Timeline(8, 30, (-70, -96, 140, 96))
    bar_ids = [wave.obj(41 + k, 6) for k in range(5)]
    for i in range(30):
        for k in range(5):
            ph = TAU * i / 30.0 + k * 0.7
            sy = 0.35 + 0.6 * (0.5 + 0.5 * math.sin(ph))
            wave.place(i, bar_ids[k], matrix(-52.0 + 26.0 * k, 44.0, 0.0, 0.85, sy), z=1 + k)

    # timeline 1: cover root, 1 frame -- 3x3 grid (last row centred) of the showcase clips
    root = Timeline(1, 1, (-260, -170, 520, 340), linkage='cover')
    cells = [
        (2, -172.0, -116.0), (3, 0.0, -116.0), (4, 172.0, -116.0),
        (5, -172.0, 0.0), (6, 0.0, 0.0), (7, 172.0, 0.0),
        (8, 0.0, 116.0),
    ]
    panel_oids = [root.obj(50 + k, 1) for k in range(len(cells))]
    cell_oids = []
    for k, (child_tid, x, y) in enumerate(cells):
        oid = root.obj(21 + k, child_tid, 2)
        root.part(oid, 'cell_%d' % k)
        cell_oids.append(oid)
    for k, (child_tid, x, y) in enumerate(cells):
        root.place(0, panel_oids[k], matrix(x, y, 0.0, 0.92), z=k * 2)
        root.place(0, cell_oids[k], matrix(x, y, 0.0, 0.92), z=k * 2 + 1)

    build_gaf('cover', out_dir, {'fps': 30, 'w': 800, 'h': 480}, atlas, [root, badge, tint, gray, blur, shadow, spin, wave])


# --------------------------------------------------------------------------- #
# text.gaf  -- 'text_demo': dynamic text fields rendered with Cubic_11.ttf
# --------------------------------------------------------------------------- #
TEXT_FONT = 'Cubic_11'   # resolved to demo/assets/fonts/Cubic_11.ttf by GafAsset.get_font


def text_sprites(atlas):
    # panel 440x250 (pivot centre) with a divider under the title and above the footer
    panel = Canvas(440, 250)
    rrect(panel, 1, 1, 439, 249, 18, OUTLINE)
    rrect(panel, 3, 3, 437, 247, 16, (28, 34, 52, 255))
    rrect(panel, 6, 6, 434, 244, 14, (17, 22, 35, 255))
    rect(panel, 22, 79, 418, 81, (58, 72, 100, 255))
    rect(panel, 22, 197, 418, 199, (58, 72, 100, 255))
    atlas.add(1, panel, pivot=(220, 125))

    # led 16x16 (pivot centre): blinks next to the title
    led = Canvas(16, 16)
    circle(led, 8, 8, 7, OUTLINE)
    circle(led, 8, 8, 5, (250, 210, 80, 255))
    circle(led, 6.5, 6.5, 1.6, (255, 255, 255, 255))
    atlas.add(2, led, pivot=(8, 8))


def make_text(out_dir):
    atlas = Atlas(448, 288)
    text_sprites(atlas)

    frames = 48
    root = Timeline(1, frames, (-220, -125, 440, 250), linkage='text_demo')
    o_panel = root.obj(1, 1)
    o_title = root.obj(2, 1, 1)   # text field 1
    o_body = root.obj(3, 2, 1)    # text field 2
    o_foot = root.obj(4, 3, 1)    # text field 3
    o_led = root.obj(5, 2)
    root.part(o_title, 'title')
    root.part(o_body, 'body')
    root.part(o_foot, 'footer')
    root.part(o_led, 'led')

    # text field 1: single line, centred, yellow
    root.textfield(1, 'Cubic 11 x GAF', TEXT_FONT, 32, 380, 44,
                   color=0xFFE680, align=2)
    # text field 2: multiline + word wrap, CJK + latin
    root.textfield(2, 'GAF 動態文字欄位示範\n字型：Cubic_11 / 大小 20\nwordWrap + 多行文字 mixed 123',
                   TEXT_FONT, 20, 380, 96, color=0xCFE6FF, align=0,
                   multiline=True, word_wrap=True, leading=24)
    # text field 3: single line, centred, slides left/right
    root.textfield(3, '▶ 文字會左右滑動 ◀', TEXT_FONT, 20, 380, 28,
                   color=0xFFFFFF, align=2)

    for i in range(frames):
        ph = TAU * i / frames
        blinks = 0.45 + 0.55 * (0.5 + 0.5 * math.sin(ph * 3.0))
        root.place(i, o_panel, matrix(0.0, 0.0), z=0)
        root.place(i, o_led, matrix(-198.0, -92.0, 0.0, 0.8 + 0.2 * blinks), z=1, alpha=blinks)
        # the title bobs and pulses, the body stays put, the footer slides
        root.place(i, o_title, matrix(-190.0, -100.0 + 2.0 * math.sin(ph)),
                   z=2, alpha=0.7 + 0.3 * (0.5 + 0.5 * math.sin(ph * 2.0)))
        root.place(i, o_body, matrix(-190.0, -34.0), z=3)
        root.place(i, o_foot, matrix(-190.0 + 24.0 * math.sin(ph), 80.0), z=4)

    build_gaf('text', out_dir, {'fps': 30, 'w': 640, 'h': 400}, atlas, [root])


def main():
    out_dir = Path('demo/assets')
    args = sys.argv[1:]
    if '--out' in args:
        out_dir = Path(args[args.index('--out') + 1])
    out_dir.mkdir(parents=True, exist_ok=True)
    make_test(out_dir)
    make_hero(out_dir)
    make_cover(out_dir)
    make_text(out_dir)



if __name__ == '__main__':
    main()
