# /// script
# dependencies = ["fonttools"]
# ///
"""Draws the KM logo as SVG from the font Lilita One: art/icon.svg (square) and art/logo.svg (wide). uv run tools/make_logo.py, then PNGs with rsvg-convert."""
import os
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); F = TTFont(R + '/fonts/lilita-one.ttf'); G, C, E = F.getGlyphSet(), F.getBestCmap(), F['head'].unitsPerEm
def text(t, x, y, size, slant=0.0, track=0.0):
    k = size / E; p = SVGPathPen(G, lambda v: f'{v:.1f}'); at = x
    for c in t: g = C[ord(c)]; G[g].draw(TransformPen(p, (k, 0, slant * k, -k, at, y))); at += G[g].width * k + track
    return p.getCommands(), at - x
Y, K, W, T = '#ffc21a', '#22252b', '#fff8e7', '#1fa58d'
def icon(x=0, y=0, id='a'):
    km, w = text('KM', 0, 0, 262, .16, -2); ox = x + 256 - (w + 30) / 2; oy = y + 304
    return f'''<defs><clipPath id="{id}"><rect x="{x + 16}" y="{y + 16}" width="480" height="480" rx="112"/></clipPath></defs>
<g clip-path="url(#{id})"><rect x="{x}" y="{y}" width="512" height="512" fill="{Y}"/>
<circle cx="{x + 256}" cy="{y + 300}" r="188" fill="#ff8f1f"/>
<path d="M{x} {y + 372}H{x + 512}V{y + 512}H{x}Z" fill="{K}"/><path d="M{x} {y + 360}H{x + 512}V{y + 376}H{x}Z" fill="{T}"/>
<path d="M{x + 52} {y + 452}l14 -26h72l-14 26zM{x + 182} {y + 452}l14 -26h72l-14 26zM{x + 312} {y + 452}l14 -26h72l-14 26zM{x + 442} {y + 452}l14 -26h72l-14 26z" fill="{W}"/></g>
<rect x="{x + 16}" y="{y + 16}" width="480" height="480" rx="112" fill="none" stroke="{K}" stroke-width="20"/>
<g transform="translate({ox:.1f} {oy})"><path d="{km}" fill="{K}" stroke="{K}" stroke-width="44" stroke-linejoin="round"/><path d="{km}" transform="translate(0 10)" fill="{K}" stroke="{K}" stroke-width="44" stroke-linejoin="round"/><path d="{km}" fill="{W}"/></g>'''
def svg(w, h, body): return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}">\n{body}\n</svg>\n'
open(R + '/art/icon.svg', 'w').write(svg(512, 512, icon()))
a, wa = text('KUDLA', 0, 0, 250, .16, 2); b, wb = text('MOTORS', 0, 0, 250, .16, 2); w = int(560 + max(wa, wb) + 60)
line = lambda d, x, y, f: f'<g transform="translate({x} {y})"><path d="{d}" fill="{K}" stroke="{K}" stroke-width="34" stroke-linejoin="round"/><path d="{d}" transform="translate(0 9)" fill="{K}" stroke="{K}" stroke-width="34" stroke-linejoin="round"/><path d="{d}" fill="{f}"/></g>'
open(R + '/art/logo.svg', 'w').write(svg(w, 512, icon() + line(a, 556, 238, Y) + line(b, 556, 448, W)))
