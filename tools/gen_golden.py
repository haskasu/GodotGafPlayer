"""Independent Python GAF reference parser -> tests/golden/*.json.

This mirrors addons/gaf_player/core/gaf_parser.gd so the Godot port can be
verified against a second implementation. It is only used for tests.
"""
import json
import math
import struct
import sys
from pathlib import Path

TAG_END, TAG_ATLAS, TAG_MASKS, TAG_OBJECTS, TAG_FRAMES = 0, 1, 2, 3, 4
TAG_PARTS, TAG_SEQS, TAG_TEXT, TAG_ATLAS2, TAG_STAGE = 5, 6, 7, 8, 9
TAG_OBJECTS2, TAG_MASKS2, TAG_FRAMES2, TAG_TIMELINE = 10, 11, 12, 13
TAG_SOUNDS, TAG_ATLAS3 = 14, 15


class R:
    def __init__(self, data):
        self.b = data
        self.p = 0

    def take(self, n):
        v = self.b[self.p:self.p + n]
        self.p += n
        return v

    def u8(self):
        return self.take(1)[0]

    def u16(self):
        return struct.unpack('<H', self.take(2))[0]

    def s16(self):
        return struct.unpack('<h', self.take(2))[0]

    def u32(self):
        return struct.unpack('<I', self.take(4))[0]

    def f32(self):
        return struct.unpack('<f', self.take(4))[0]

    def boolean(self):
        return self.u8() != 0

    def utf(self):
        n = self.u16()
        if n == 0:
            return ''
        return self.take(n).decode('utf-8', errors='replace')


def new_frame(n):
    return {'n': n, 'instances': [], 'by_id': {}, 'actions': []}


def clone_frame(src, n):
    out = new_frame(n)
    for inst in src['instances']:
        add_instance(out, inst)
    return out


def add_instance(frame, inst):
    old = frame['by_id'].get(inst['id'])
    if old is not None:
        if inst['alpha'] != 0.0:
            idx = frame['instances'].index(old)
            frame['instances'][idx] = inst
            frame['by_id'][inst['id']] = inst
        else:
            idx = frame['instances'].index(old)
            if idx == len(frame['instances']) - 1:
                frame['instances'].pop()
            else:
                frame['instances'][idx] = frame['instances'].pop()
            del frame['by_id'][inst['id']]
    else:
        frame['instances'].append(inst)
        frame['by_id'][inst['id']] = inst


def sort_instances(frame):
    frame['instances'].sort(key=lambda i: i['z'])


def parse(path):
    data = Path(path).read_bytes()
    r = R(data)
    cfg = {'asset_id': Path(path).name, 'compression': r.u32(), 'version': [r.u8(), r.u8()], 'file_length': r.u32()}
    assert cfg['compression'] != 0x00474143, 'GAC unsupported'
    if cfg['version'][0] < 4:
        raise SystemExit('legacy v<4 not implemented in reference parser')
    cfg['scales'] = [r.f32() for _ in range(r.u32())]
    cfg['csfs'] = [r.f32() for _ in range(r.u32())]
    cfg['stage'] = None
    cfg['atlas'] = []
    cfg['timelines'] = []
    cfg['warnings'] = []

    def get_scale(scale):
        for s in cfg['atlas']:
            if abs(s['scale'] - scale) < 1e-5:
                return s
        s = {'scale': scale, 'csfs': []}
        cfg['atlas'].append(s)
        return s

    def get_csf(scale_obj, csf):
        for c in scale_obj['csfs']:
            if abs(c['csf'] - csf) < 1e-5:
                return c
        c = {'csf': csf, 'sources': [], 'source_by_id': {}, 'elements': [], 'elements_by_id': {}}
        scale_obj['csfs'].append(c)
        return c

    def read_atlas(tag):
        scale = r.f32()
        if not any(abs(x - scale) < 1e-5 for x in cfg['scales']):
            cfg['scales'].append(scale)
        scale_obj = get_scale(scale)
        elements, elements_by_id = [], {}
        if scale_obj['csfs'] and scale_obj['csfs'][0]['elements']:
            elements = scale_obj['csfs'][0]['elements']
            elements_by_id = scale_obj['csfs'][0]['elements_by_id']
        for _ in range(r.u8()):
            atlas_id = str(r.u32())
            for _ in range(r.u8()):
                source = r.utf()
                csf = r.f32()
                if not any(abs(x - csf) < 1e-5 for x in cfg['csfs']):
                    cfg['csfs'].append(csf)
                c = get_csf(scale_obj, csf)
                if atlas_id not in c['source_by_id']:
                    c['sources'].append([atlas_id, source])
                    c['source_by_id'][atlas_id] = source
                if not c['elements']:
                    c['elements'] = elements
                    c['elements_by_id'] = elements_by_id
        for _ in range(r.u32()):
            pivot = (r.f32(), r.f32())
            top_left = (r.f32(), r.f32())
            esx = esy = 1.0
            if tag in (TAG_ATLAS, TAG_ATLAS2):
                esx = esy = r.f32()
            width, height = r.f32(), r.f32()
            atlas_id = str(r.u32())
            element_id = str(r.u32())
            grid = None
            if tag in (TAG_ATLAS2, TAG_ATLAS3):
                if r.boolean():
                    grid = [r.f32(), r.f32(), r.f32(), r.f32()]
            rotated = False
            linkage = ''
            if tag == TAG_ATLAS3:
                esx, esy = r.f32(), r.f32()
                rotated = r.boolean()
                linkage = r.utf()
            if element_id in elements_by_id:
                continue
            e = {
                'id': element_id, 'atlas_id': atlas_id,
                'region': [int(top_left[0]), int(top_left[1]), width, height],
                'pivot': [pivot[0], pivot[1]], 'element_scale': [esx, esy],
                'rotated': rotated, 'scale9': grid, 'linkage': linkage,
            }
            elements.append(e)
            elements_by_id[element_id] = e

    def read_frames(t, tag, end):
        count = r.u32()
        prev = None
        for _ in range(count):
            n = r.u32()
            has_changes = True
            has_actions = False
            if tag == TAG_FRAMES2:
                has_changes, has_actions = r.boolean(), r.boolean()
            if prev is not None:
                frame = clone_frame(prev, n)
                missed = prev['n'] + 1
                while missed < n:
                    t['frames'].append(clone_frame(prev, missed))
                    missed += 1
            else:
                frame = new_frame(n)
                for missed in range(1, n):
                    t['frames'].append(new_frame(missed))
            if has_changes:
                for _ in range(r.u32()):
                    has_ct, has_mask, has_effect = r.boolean(), r.boolean(), r.boolean()
                    sid = str(r.u32())
                    z = r.u32()
                    alpha = r.f32()
                    matrix = [r.f32() for _ in range(6)]
                    filt = None
                    if has_ct:
                        filt = {'ct': [r.f32() for _ in range(7)], 'cm': [], 'u': []}
                    if has_effect:
                        if filt is None:
                            filt = {'ct': [], 'cm': [], 'u': []}
                        for _ in range(r.u8()):
                            ft = r.u32()
                            if ft == 0:
                                filt['u'].append(ft)
                                r.u32(); [r.f32() for _ in range(5)]; r.boolean(); r.boolean()
                            elif ft == 1:
                                filt['u'].append(ft)
                                r.f32(); r.f32()
                            elif ft == 2:
                                filt['u'].append(ft)
                                r.u32(); [r.f32() for _ in range(3)]; r.boolean(); r.boolean()
                            elif ft == 6:
                                cm = [r.f32() for _ in range(20)]
                                filt['cm'] = [v / 255.0 if i % 5 == 4 else v for i, v in enumerate(cm)]
                            else:
                                filt['u'].append(ft)
                    mask = str(r.u32()) if has_mask else ''
                    add_instance(frame, {'id': sid, 'z': z, 'alpha': alpha, 'matrix': matrix, 'mask': mask, 'filter': filt})
                sort_instances(frame)
            if has_actions:
                for _ in range(r.u32()):
                    typ = r.u32()
                    scope = r.utf()
                    plen = r.u32()
                    params = []
                    if plen:
                        sub = R(r.take(plen))
                        while sub.p < len(sub.b):
                            val = sub.utf()
                            params.append(int(val) if val.isdigit() else val)
                    frame['actions'].append({'type': typ, 'scope': scope, 'params': params})
            t['frames'].append(frame)
            prev = frame
        if prev is not None:
            missed = prev['n'] + 1
            while missed <= t['frames_count']:
                t['frames'].append(clone_frame(prev, missed))
                missed += 1
        if r.p != end:
            r.p = end

    def read_text_fields(t):
        for _ in range(r.u32()):
            tid = str(r.u32())
            px, py = r.f32(), r.f32()
            width, height = r.f32(), r.f32()
            text = r.utf()
            r.boolean(); r.boolean(); r.boolean()
            if r.boolean():
                r.utf()
            r.boolean(); r.boolean(); r.boolean()
            r.u32()
            r.u32(); r.u32(); r.boolean(); r.boolean(); r.u32()
            font = r.utf()
            r.u32(); r.boolean(); r.boolean(); r.u32(); r.u32(); r.f32(); r.u32(); r.u32()
            for _ in range(r.u32()):
                r.u32()
            r.utf(); r.boolean(); r.utf()
            t['text_fields'].append({'id': tid, 'text': text, 'pivot': [-px, -py], 'size': [width, height], 'font': font})

    def read_timeline():
        t = {'id': str(r.u32()), 'frames_count': r.u32(),
             'bounds': [r.f32(), r.f32(), r.f32(), r.f32()],
             'pivot': [r.f32(), r.f32()], 'linkage': '',
             'objects': [], 'object_by_id': {}, 'frames': [],
             'sequences': [], 'named_parts': {}, 'text_fields': []}
        if r.boolean():
            t['linkage'] = r.utf()
        cfg['timelines'].append(t)
        while True:
            tag = r.u16()
            length = r.u32()
            end = r.p + length
            if tag == TAG_END:
                r.p = end
                break
            if tag in (TAG_ATLAS, TAG_ATLAS2, TAG_ATLAS3):
                read_atlas(tag)
            elif tag in (TAG_OBJECTS, TAG_OBJECTS2):
                for _ in range(r.u32()):
                    oid, rid = str(r.u32()), str(r.u32())
                    typ = 0
                    if tag == TAG_OBJECTS2:
                        typ = {0: 0, 1: 1, 2: 2}.get(r.u16(), 0)
                    if oid not in t['object_by_id']:
                        obj = {'id': oid, 'region': rid, 'type': typ, 'mask': False}
                        t['objects'].append(obj)
                        t['object_by_id'][oid] = obj
            elif tag in (TAG_MASKS, TAG_MASKS2):
                for _ in range(r.u32()):
                    oid, rid = str(r.u32()), str(r.u32())
                    typ = 0
                    if tag == TAG_MASKS2:
                        typ = {0: 0, 1: 1, 2: 2}.get(r.u16(), 0)
                    if oid not in t['object_by_id']:
                        obj = {'id': oid, 'region': rid, 'type': typ, 'mask': True}
                        t['objects'].append(obj)
                        t['object_by_id'][oid] = obj
            elif tag in (TAG_FRAMES, TAG_FRAMES2):
                read_frames(t, tag, end)
            elif tag == TAG_SEQS:
                for _ in range(r.u32()):
                    t['sequences'].append([r.utf(), r.s16(), r.s16()])
            elif tag == TAG_PARTS:
                t['named_parts'] = {}
                for _ in range(r.u32()):
                    part_id = r.u32()
                    part_name = r.utf()
                    t['named_parts'][str(part_id)] = part_name
            elif tag == TAG_TEXT:
                read_text_fields(t)
            if r.p != end:
                r.p = end
        return t

    while r.p < len(data):
        tag = r.u16()
        length = r.u32()
        end = r.p + length
        if tag == TAG_END:
            break
        if tag == TAG_STAGE:
            cfg['stage'] = {'fps': r.u8(), 'color': r.f32(), 'width': r.u16(), 'height': r.u16()}
        elif tag in (TAG_ATLAS, TAG_ATLAS2, TAG_ATLAS3):
            read_atlas(tag)
        elif tag == TAG_TIMELINE:
            read_timeline()
            continue
        elif tag == TAG_SOUNDS:
            cfg['sound_tag_raw_len'] = length
            r.p = end
        if r.p != end:
            r.p = end

    cfg['default_scale'] = cfg['scales'][0] if cfg['scales'] else None
    cfg['default_csf'] = cfg['csfs'][0] if cfg['csfs'] else None
    return cfg


def dump(cfg):
    out = {
        'asset_id': cfg['asset_id'], 'compression': cfg['compression'], 'version': cfg['version'],
        'file_length': cfg['file_length'], 'scales': cfg['scales'], 'csfs': cfg['csfs'],
        'default_scale': cfg['default_scale'], 'default_csf': cfg['default_csf'],
        'stage': cfg['stage'],
        'atlas': [
            {'scale': s['scale'], 'csfs': [
                {'csf': c['csf'], 'sources': c['sources'], 'elements': c['elements']}
                for c in s['csfs']
            ]}
            for s in cfg['atlas']
        ],
        'timelines': [],
    }
    for t in cfg['timelines']:
        frames = t['frames']
        sample_indices = sorted(set([0, 1, 2, len(frames) - 1])) if frames else []
        sample_indices = [i for i in sample_indices if 0 <= i < len(frames)]
        filters = {'ct': 0, 'cm': 0, 'other': {}}
        for f in frames:
            for inst in f['instances']:
                filt = inst['filter']
                if not filt:
                    continue
                if filt['ct']:
                    filters['ct'] += 1
                if filt['cm']:
                    filters['cm'] += 1
                for u in filt['u']:
                    filters['other'][str(u)] = filters['other'].get(str(u), 0) + 1
        out['timelines'].append({
            'id': t['id'], 'frames_count': t['frames_count'], 'bounds': t['bounds'],
            'pivot': t['pivot'], 'linkage': t['linkage'],
            'objects': [[o['id'], o['region'], o['type'], o['mask']] for o in t['objects']],
            'sequences': t['sequences'],
            'named_parts': t['named_parts'],
            'text_fields': [x['id'] for x in t['text_fields']],
            'frame_count': len(frames),
            'instance_counts': [len(f['instances']) for f in frames],
            'sample_frames': [
                {'index': i, 'n': frames[i]['n'],
                 'instances': [[x['id'], x['z'], x['alpha'], x['mask'], x['matrix'], x['filter']] for x in frames[i]['instances']]}
                for i in sample_indices
            ],
            'mask_count': sum(1 for o in t['objects'] if o['mask']),
            'filter_stats': filters,
        })
    return out


def sanitize(v):
    if isinstance(v, float):
        return v if math.isfinite(v) else None
    if isinstance(v, dict):
        return {k: sanitize(x) for k, x in v.items()}
    if isinstance(v, list):
        return [sanitize(x) for x in v]
    return v


def main():
    root = Path(__file__).resolve().parent.parent
    assets = root / 'demo' / 'assets'
    out_dir = root / 'tests' / 'golden'
    out_dir.mkdir(parents=True, exist_ok=True)
    names = sys.argv[1:] or ['test', 'hero', 'cover', 'text']
    for name in names:
        cfg = parse(assets / (name + '.gaf'))
        out_file = out_dir / (name + '.json')
        out_file.write_text(json.dumps(sanitize(dump(cfg)), indent=1), encoding='utf-8')
        print('golden', name, 'timelines', len(cfg['timelines']), 'size', out_file.stat().st_size)


if __name__ == '__main__':
    main()
