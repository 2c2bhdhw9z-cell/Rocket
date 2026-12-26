#!/usr/bin/env python3
"""Rocket's own line icons, written out as symbols the app can use like any system symbol.

Each icon is drawn on a 24-point grid with one 1.6-point line and round ends. Run this after changing one:
    pip install fonttools skia-pathops && python3 ios/tools/icons.py
"""
import json, os, re, shutil
from fontTools.svgLib.path import parse_path
from pathops import LineCap, LineJoin, Path, PathVerb

LINE = 1.6
C = lambda x, y, r: f'M{x - r} {y}a{r} {r} 0 1 1 {2 * r} 0a{r} {r} 0 1 1 {-2 * r} 0z'
ICONS = {
    'menu': 'M4 8.5h16M4 15.5h10', 'plus': 'M12 5v14M5 12h14', 'minus': 'M5 12h14', 'send': 'M12 19V5.5M6 11.2l6-6 6 6',
    'mic': 'M9 6a3 3 0 0 1 6 0v5a3 3 0 0 1-6 0zM5.5 11.2a6.5 6.5 0 0 0 13 0M12 17.7V21',
    'wave': 'M4 10.5v3M8 7.5v9M12 4.5v15M16 8.5v7M20 10.5v3',
    'chat': 'M12.2 4.2a7.8 7.8 0 1 1-3.5 14.8L4.4 20l1.2-3.9A7.8 7.8 0 0 1 12.2 4.2z',
    'plan': 'M4 7.2l1.9 1.9L9.2 5.6M13 7.2h7M6.6 14.4a2.4 2.4 0 1 1 0 4.8 2.4 2.4 0 0 1 0-4.8zM13 16.8h7',
    'files': 'M11 4h6a3 3 0 0 1 3 3v7a3 3 0 0 1-3 3h-6a3 3 0 0 1-3-3V7a3 3 0 0 1 3-3zM4.5 8.5V17A3.5 3.5 0 0 0 8 20.5h7',
    'canvas': 'M7.3 4.5h9.4A3.3 3.3 0 0 1 20 7.8v8.4a3.3 3.3 0 0 1-3.3 3.3H7.3A3.3 3.3 0 0 1 4 16.2V7.8a3.3 3.3 0 0 1 3.3-3.3zM7.6 13.8c1-3.6 2.9-5.6 3.9-4.7 1.2 1.1-1.7 4.7-.2 5.5 1.4.7 2.3-2.9 5.1-3.3',
    'preview': 'M9.5 3h5a3 3 0 0 1 3 3v12a3 3 0 0 1-3 3h-5a3 3 0 0 1-3-3V6a3 3 0 0 1 3-3zM10.6 9.3v5.4l4-2.7z',
    'phone': 'M9.5 3h5a3 3 0 0 1 3 3v12a3 3 0 0 1-3 3h-5a3 3 0 0 1-3-3V6a3 3 0 0 1 3-3zM10.8 18h2.4',
    'fuel': 'M5.2 17.2a8 8 0 1 1 13.6 0M12 13.5l3.6-4.3',
    'tune': 'M4 8h7.5M17 8h3M14.25 5.7a2.3 2.3 0 1 1 0 4.6 2.3 2.3 0 0 1 0-4.6zM4 16h3M12.5 16H20M9.75 13.7a2.3 2.3 0 1 1 0 4.6 2.3 2.3 0 0 1 0-4.6z',
    'bell': 'M6.5 16.5V11a5.5 5.5 0 0 1 11 0v5.5l1.3 1.3H5.2zM10.5 20.7h3',
    'theme': 'M12 4a8 8 0 1 1 0 16 8 8 0 0 1 0-16zM12 4v16M12 8.5h4.5M12 12h6M12 15.5h4.5',
    'model': 'M12 9.3a2.7 2.7 0 1 1 0 5.4 2.7 2.7 0 0 1 0-5.4zM4.3 16.5c-1.3-2.2 1.1-6.3 5.4-8.8s8.8-2.5 10-.3-1.1 6.3-5.4 8.8-8.7 2.5-10 .3z',
    'plug': 'M9 3v4M15 3v4M6.5 7h11v4a5.5 5.5 0 0 1-11 0zM12 16.5V21',
    'skill': 'M7.5 3H19v18H7.3A2.3 2.3 0 0 1 5 18.7V5.5A2.5 2.5 0 0 1 7.5 3zM5 18.8a2.3 2.3 0 0 1 2.3-2.3H19M9 7.5h6',
    'key': 'M8.2 8.7a3.7 3.7 0 1 1 0 7.4 3.7 3.7 0 0 1 0-7.4zM11.9 12.4H20.5v3.1M16.8 12.4v2.4',
    'storage': 'M12 3.7c3.9 0 7 1.25 7 2.8s-3.1 2.8-7 2.8-7-1.25-7-2.8 3.1-2.8 7-2.8zM5 6.5v11c0 1.55 3.1 2.8 7 2.8s7-1.25 7-2.8v-11M5 12c0 1.55 3.1 2.8 7 2.8s7-1.25 7-2.8',
    'computer': 'M6.5 5h11A2.5 2.5 0 0 1 20 7.5v6a2.5 2.5 0 0 1-2.5 2.5h-11A2.5 2.5 0 0 1 4 13.5v-6A2.5 2.5 0 0 1 6.5 5zM9 19.5h6',
    'save': 'M12 4v10.5M7.8 10.5l4.2 4.2 4.2-4.2M5 16.5v1.7A1.8 1.8 0 0 0 6.8 20h10.4a1.8 1.8 0 0 0 1.8-1.8v-1.7',
    'trash': 'M5 7h14M9.5 7V4.5h5V7M7 7l.8 11.3a1.8 1.8 0 0 0 1.8 1.7h4.8a1.8 1.8 0 0 0 1.8-1.7L17 7',
    'search': 'M10.7 4.5a6.2 6.2 0 1 1 0 12.4 6.2 6.2 0 0 1 0-12.4zM15.3 15.3l4.5 4.5',
    'check': 'M5 12.7l4.6 4.6L19 7.7', 'go': 'M9.5 5.5l6.5 6.5-6.5 6.5', 'back': 'M14.5 5.5L8 12l6.5 6.5',
    'down': 'M5.5 9.5L12 16l6.5-6.5', 'up': 'M5.5 14.5L12 8l6.5 6.5', 'updown': 'M7.5 9.5L12 5l4.5 4.5M7.5 14.5L12 19l4.5-4.5',
    'close': 'M6.5 6.5l11 11M17.5 6.5l-11 11', 'arrowdown': 'M12 5v13.5M6 12.8l6 6 6-6', 'out': 'M7.5 16.5l9-9M9 7.5h7.5V15',
    'next': 'M5 12h13.5M12.8 6l6 6-6 6', 'steer': 'M6 5v5.5a4 4 0 0 0 4 4h8.5M14.5 10.5l4 4-4 4',
    'reload': 'M19.5 12a7.5 7.5 0 1 1-2.2-5.3l2.2 2.2M19.5 4.3v4.6h-4.6', 'undo': 'M8.5 5L4.5 9l4 4M4.5 9H14a5 5 0 0 1 0 10H9',
    'history': 'M4.5 12a7.5 7.5 0 1 0 2.2-5.3L4.5 8.9M4.5 4.3v4.6h4.6M12 8v4.3l2.8 1.7', 'clock': C(12, 12, 8) + 'M12 7.5V12l3 2',
    'camera': 'M7 7.2h1.2l1.5-2.5h4.6l1.5 2.5H17a3.3 3.3 0 0 1 3.3 3.3v5.7a3.3 3.3 0 0 1-3.3 3.3H7a3.3 3.3 0 0 1-3.3-3.3v-5.7A3.3 3.3 0 0 1 7 7.2zM12 10a3.3 3.3 0 1 1 0 6.6 3.3 3.3 0 0 1 0-6.6z',
    'photo': 'M7.3 4.5h9.4A3.3 3.3 0 0 1 20 7.8v8.4a3.3 3.3 0 0 1-3.3 3.3H7.3A3.3 3.3 0 0 1 4 16.2V7.8a3.3 3.3 0 0 1 3.3-3.3zM8.9 8.2a1.3 1.3 0 1 1 0 2.6 1.3 1.3 0 0 1 0-2.6zM4.6 17.4l4.5-4.2 3.2 3 2.9-2.7 4.3 4',
    'point': 'M7.5 4.5l11 7.7-5 1.1 2.6 5-2.5 1.3-2.6-5.1-3.5 3.6z',
    'share': 'M12 14.5V4M8 7.6L12 3.7l4 3.9M7.5 11H6.3v7.7A1.3 1.3 0 0 0 7.6 20h8.8a1.3 1.3 0 0 0 1.3-1.3V11h-1.2',
    'folder': 'M4 8.2A2.2 2.2 0 0 1 6.2 6h3.3l2 2.3h6.3A2.2 2.2 0 0 1 20 10.5v6.3a2.2 2.2 0 0 1-2.2 2.2H6.2A2.2 2.2 0 0 1 4 16.8z',
    'page': 'M8 3.5h5.5L18 8v10.2a2.3 2.3 0 0 1-2.3 2.3H8a2.3 2.3 0 0 1-2.3-2.3V5.8A2.3 2.3 0 0 1 8 3.5zM13.3 3.7V8.2H18',
    'note': 'M8 3.5h5.5L18 8v10.2a2.3 2.3 0 0 1-2.3 2.3H8a2.3 2.3 0 0 1-2.3-2.3V5.8A2.3 2.3 0 0 1 8 3.5zM9 12h6M9 15.7h4',
    'zip': 'M8 3.5h5.5L18 8v10.2a2.3 2.3 0 0 1-2.3 2.3H8a2.3 2.3 0 0 1-2.3-2.3V5.8A2.3 2.3 0 0 1 8 3.5zM9.8 6.5h1.6M9.8 9.5h1.6M9.8 12.5h1.6v3.3H9.8z',
    'more': C(5.8, 12, .5) + C(12, 12, .5) + C(18.2, 12, .5), 'grid': 'M5 5h5v5H5zM14 5h5v5h-5zM5 14h5v5H5zM14 14h5v5h-5z',
    'warn': 'M12 4.8l8 13.9H4zM12 10.2v3.6M12 16.3h.01', 'alert': C(12, 12, 8) + 'M12 7.8v5M12 15.9h.01', 'help': C(12, 12, 8) + 'M9.7 9.9a2.4 2.4 0 1 1 3.4 2.2c-.8.4-1.1.8-1.1 1.6M12 16.3h.01',
    'info': C(12, 12, 8) + 'M12 11.2v5M12 8.1h.01', 'done': C(12, 12, 8) + 'M8.4 12.3l2.5 2.5 4.8-5.2', 'stopped': C(12, 12, 8) + 'M9.4 9.4l5.2 5.2M14.6 9.4l-5.2 5.2', 'todo': C(12, 12, 8),
    'shield': 'M12 3.8l6.8 2.5v5.2c0 4.3-2.8 7.4-6.8 8.7-4-1.3-6.8-4.4-6.8-8.7V6.3zM9 12l2.2 2.2 3.9-4.2',
    'lock': 'M7.3 10.8h9.4a1.8 1.8 0 0 1 1.8 1.8v5.6a1.8 1.8 0 0 1-1.8 1.8H7.3a1.8 1.8 0 0 1-1.8-1.8v-5.6a1.8 1.8 0 0 1 1.8-1.8zM8.2 10.8V8a3.8 3.8 0 0 1 7.6 0v2.8',
    'pencil': 'M5 19l.9-3.8L15.8 5.3a1.8 1.8 0 0 1 2.6 0l.3.3a1.8 1.8 0 0 1 0 2.6L8.8 18.1zM14 7.2l2.8 2.8',
    'copy': 'M10.5 8.5H17a2 2 0 0 1 2 2V17a2 2 0 0 1-2 2h-6.5a2 2 0 0 1-2-2v-6.5a2 2 0 0 1 2-2zM5.6 14.9A2 2 0 0 1 5 13.5V7a2 2 0 0 1 2-2h6.5c.6 0 1.1.2 1.4.6',
    'paste': 'M9 5.2H7.3a2 2 0 0 0-2 2v10.6a2 2 0 0 0 2 2h9.4a2 2 0 0 0 2-2V7.2a2 2 0 0 0-2-2H15M10.4 3.7h3.2A1.4 1.4 0 0 1 15 5.1v.3a1.4 1.4 0 0 1-1.4 1.4h-3.2A1.4 1.4 0 0 1 9 5.4v-.3a1.4 1.4 0 0 1 1.4-1.4z',
    'globe': C(12, 12, 8) + 'M4.2 12h15.6M12 4c2.3 2.2 3.5 4.9 3.5 8s-1.2 5.8-3.5 8c-2.3-2.2-3.5-4.9-3.5-8S9.700 6.200 12 4z',
    'link': 'M10.2 13.8a3.6 3.6 0 0 0 5.1 0l3-3a3.600 3.600 0 0 0-5.1-5.100l-1.100 1.100M13.800 10.200a3.600 3.600 0 0 0-5.100 0l-3 3a3.600 3.600 0 0 0 5.100 5.100l1.100-1.100',
    'branch': C(7, 6.2, 2.1) + C(7, 17.8, 2.1) + C(17, 8.2, 2.1) + 'M7 8.3v7.4M17 10.3c0 3-3.400 3.300-6.600 3.600-1.900.2-3.400.7-3.400 1.800',
    'code': 'M8.500 7.500L4 12l4.500 4.500M15.500 7.500L20 12l-4.500 4.500M13.300 5.500l-2.600 13', 'terminal': 'M6.300 5h11.400A2.300 2.300 0 0 1 20 7.300v9.400a2.300 2.300 0 0 1-2.300 2.300H6.300A2.300 2.300 0 0 1 4 16.700V7.300A2.300 2.300 0 0 1 6.300 5zM7.800 9.500l2.700 2.500-2.700 2.500M12.800 14.700h3.400',
    'play': 'M8 5.600v12.800L18.300 12z', 'pause': 'M8.500 6v12M15.500 6v12', 'stop': 'M8.500 6.500h7a2 2 0 0 1 2 2v7a2 2 0 0 1-2 2h-7a2 2 0 0 1-2-2v-7a2 2 0 0 1 2-2z', 'skip': 'M6 6.200v11.600L14.800 12zM18 6v12',
    'pin': 'M9 4h6l-.8 5.600 2.800 3.400H7l2.800-3.400zM12 13v7', 'unpin': 'M10.600 4H15l-.8 5.600 2.800 3.400h-1.600M11.500 13H7l2.800-3.400.1-.9M12 13v7M4.500 4.500l15 15',
    'person': 'M12 4.500a3.700 3.700 0 1 1 0 7.400 3.700 3.700 0 0 1 0-7.400zM5 19.700c.7-3 3.500-4.800 7-4.800s6.300 1.800 7 4.800',
    'eye': 'M3.500 12c1.800-3.500 4.800-5.500 8.500-5.500s6.700 2 8.500 5.500c-1.800 3.500-4.800 5.500-8.500 5.500S5.300 15.500 3.500 12z' + C(12, 12, 2.5),
    'eyeoff': 'M9.500 6.800c.8-.2 1.600-.3 2.500-.3 3.700 0 6.700 2 8.500 5.500-.6 1.200-1.400 2.200-2.300 3M6.300 8.300C5.200 9.200 4.200 10.500 3.500 12c1.800 3.500 4.800 5.500 8.500 5.500 1.200 0 2.300-.2 3.300-.6M4.500 4.500l15 15',
    'bug': 'M8 10.500a4 4 0 0 1 8 0v4a4 4 0 0 1-8 0zM9.500 7.200L8 5M14.500 7.200L16 5M8 12.500H4.500M16 12.500h3.500M8.300 15.800L5.500 17.500M15.700 15.800l2.800 1.700M8.500 9.500h7',
    'flag': 'M6 20.500V4.500M6 5.200c4-2 7.500 2 12 .3v8.300c-4.500 1.700-8-2.300-12-.3', 'cloud': 'M7.500 18.500a4 4 0 0 1-.6-7.950 5.300 5.300 0 0 1 10.300 1A3.500 3.500 0 0 1 16.500 18.500z',
    'offline': 'M8.300 7.600a5.300 5.300 0 0 1 8.900 3.950A3.500 3.500 0 0 1 19 17M15.500 18.500h-8a4 4 0 0 1-.6-7.950M4.500 4.500l15 15',
    'publish': 'M20 4L10.500 13.500M20 4l-6 16-3.500-6.500L4 10z', 'compact': 'M12 3.500v5.500M9.200 6.500L12 9.300l2.800-2.800M12 20.500V15M9.200 17.500L12 14.700l2.800 2.800M5 12h14',
    'calendar': 'M7 5.500h10a2.500 2.500 0 0 1 2.500 2.500v9.500A2.500 2.500 0 0 1 17 20H7a2.500 2.500 0 0 1-2.500-2.500V8A2.500 2.500 0 0 1 7 5.500zM4.500 10.300h15M8.500 3.500v3.500M15.500 3.500v3.500',
    'place': 'M12 20.500c-3.700-3.800-5.800-6.900-5.800-10a5.800 5.800 0 0 1 11.600 0c0 3.100-2.100 6.200-5.800 10z' + C(12, 10.3, 2.1), 'card': 'M6.500 5.500h11A2.500 2.500 0 0 1 20 8v8a2.500 2.500 0 0 1-2.500 2.500h-11A2.500 2.500 0 0 1 4 16V8a2.500 2.500 0 0 1 2.500-2.500zM4 10h16M7.500 14.700h3',
    'pointer': 'M9.500 13.500V6a1.700 1.700 0 0 1 3.400 0v5.500l3.900.9a2.400 2.400 0 0 1 1.900 2.700l-.4 2.700a3.200 3.200 0 0 1-3.200 2.700h-2.400a4 4 0 0 1-3.300-1.700l-3-4.400a1.500 1.500 0 0 1 2.300-1.900z',
    'crop': 'M8 4v12h12M4 8h12v12', 'hash': 'M9.800 5L8 19M16 5l-1.800 14M5.200 9.500h14M4.800 14.500h14', 'thought': C(12, 12, 8) + 'M8.600 12h.01M12 12h.01M15.400 12h.01',
}

def outline(d):
    p = Path(); parse_path(d, p.getPen()); p.stroke(LINE, LineCap.ROUND_CAP, LineJoin.ROUND_JOIN, 4); p.convertConicsToQuads(.02); p.simplify(fix_winding=True, keep_starting_points=False); return p

def data(p, size):
    k, lift = size / 24, (size - 70.459) / 2  # centered on the capital letters beside it
    out, f = [], lambda pts: ' '.join(f'{x * k:.3f} {-(24 - y) * k + lift:.3f}' for x, y in pts)
    for verb, pts in p:
        out.append({PathVerb.MOVE: 'M', PathVerb.LINE: 'L', PathVerb.QUAD: 'Q', PathVerb.CUBIC: 'C', PathVerb.CLOSE: 'Z'}[verb] + f(pts))
    return ''.join(out)

# How wide the 24-point grid is at 100-point type, for the system's small, medium (what everything uses) and large symbols.
SIZES = {'S': (106.0, 696), 'M': (134.2, 1126), 'L': (171.7, 1556)}
T = lambda s, x, y, extra='': f'<text style="stroke:none;fill:black;font-family:sans-serif;font-size:13;{extra}" transform="matrix(1 0 0 1 {x} {y})">{s}</text>'
def template(name, shape):
    left = lambda size: 1449.84 - size / 2
    guides = ''.join(f'<line id="{k}-{s}" style="fill:none;stroke:#27AAE1;opacity:1;stroke-width:0.5;" x1="263" x2="3036" y1="{y}" y2="{y}"/>' for s, b, c in (('S', 696, 625.541), ('M', 1126, 1055.54), ('L', 1556, 1485.54)) for k, y in (('Baseline', b), ('Capline', c)))
    sides = ''.join(f'<line id="{k}-margin-Regular-{s}" style="fill:none;stroke:#00AEEF;stroke-width:0.5;opacity:1.0;" x1="{x:.3f}" x2="{x:.3f}" y1="{y - 95.215}" y2="{y + 24.121}"/>' for s, (size, y) in SIZES.items() for k, x in (('left', left(size)), ('right', left(size) + size)))
    glyphs = ''.join(f'<g id="Regular-{s}" transform="matrix(1 0 0 1 {left(size):.3f} {y})"><path class="monochrome-0 hierarchical-0:primary SFSymbolsPreview212121" d="{data(shape, size)}"/></g>' for s, (size, y) in SIZES.items())
    heads = ''.join(T(w, round(559.711 + 296.711 * i, 3) if w else 0, 322, 'text-anchor:middle;') for i, w in enumerate('Ultralight Thin Light Regular Medium Semibold Bold Heavy Black'.split()))
    return ('<?xml version="1.0" encoding="UTF-8"?>\n<!DOCTYPE svg PUBLIC "-//W3C//DTD SVG 1.1//EN" "http://www.w3.org/Graphics/SVG/1.1/DTD/svg11.dtd">\n<svg version="1.1" xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="3300" height="2200">\n'
            '<style>.monochrome-0 {fill:#000000}\n.hierarchical-0:primary {fill:#212121}\n.SFSymbolsPreview212121 {fill:#212121;opacity:1.0}</style>\n'
            '<g id="Notes"><rect height="2200" id="artboard" style="fill:white;opacity:1" width="3300" x="0" y="0"/>' + heads +
            '<text id="template-version" style="stroke:none;fill:black;font-family:sans-serif;font-size:13;text-anchor:end;" transform="matrix(1 0 0 1 3036 1933)">Template v.4.0</text>' + T('Requires Xcode 14 or greater', 3036, 1951, 'text-anchor:end;') +
            f'<text id="descriptive-name" style="stroke:none;fill:black;font-family:sans-serif;font-size:13;text-anchor:end;" transform="matrix(1 0 0 1 3036 1969)">Generated from {name}</text>' + T('Typeset at 100.0 points', 3036, 1987, 'text-anchor:end;') + '</g>\n'
            f'<g id="Guides">{guides}{sides}</g>\n<g id="Symbols">{glyphs}</g>\n</svg>\n')

if __name__ == '__main__':
    here = os.path.dirname(os.path.abspath(__file__)); info = {'author': 'xcode', 'version': 1}
    few = ('done', 'alert', 'chat', 'model', 'help')   # what the Lock Screen card shows
    for root, names in (('../Rocket/Resources/Assets.xcassets/Icons', ICONS), ('../RocketWidgets/Assets.xcassets/Icons', few)):
        root = os.path.join(here, root); shutil.rmtree(root, ignore_errors=True); os.makedirs(root)
        json.dump({'info': info}, open(os.path.join(root, 'Contents.json'), 'w'), indent=2)
        for name, d in ICONS.items():
            if name not in names: continue
            f = os.path.join(root, f'rk.{name}.symbolset'); os.makedirs(f)
            json.dump({'info': info, 'symbols': [{'filename': f'rk.{name}.svg', 'idiom': 'universal'}]}, open(os.path.join(f, 'Contents.json'), 'w'), indent=2)
            open(os.path.join(f, f'rk.{name}.svg'), 'w').write(template(name, outline(d)))
    print(len(ICONS), 'icons')
