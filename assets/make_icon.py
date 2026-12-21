# WaoAo icon v2: a digital "LED" equalizer whose silhouette is a stepped mudmee (Isan ikat) diamond.
# Nine columns of glowing pixels read as a sound waveform and as a khaen's row of pipes.
W = 1024
X0, Y0, S, R = 100, 100, 824, 186
N = 4                      # diamond radius in cells -> 9 x 9 grid
CELL, GAP = 62, 9          # cell height / row gap
CW = 52                    # cell width: narrower, so each column reads as a sound bar
PITCH = CELL + GAP         # row pitch
PX = 71                    # column pitch
GRID = (2 * N + 1) * PITCH - GAP
GRIDX = (2 * N + 1) * PX - (PX - CW)
GX = (W - GRIDX) / 2
GY = (W - GRID) / 2 - 6

PALETTE = {0: "#FFF4C8", 1: "#FFD56A", 2: "#FFA63E", 3: "#FF6B3F", 4: "#EC3550"}

lit, dim = [], []
for r in range(2 * N + 1):
    for c in range(2 * N + 1):
        dx, dy = c - N, r - N
        d = abs(dx) + abs(dy)
        x = GX + c * PX
        y = GY + r * PITCH
        if d <= N:
            lit.append(f'<rect x="{x:.1f}" y="{y:.1f}" width="{CW}" height="{CELL}" rx="14" fill="{PALETTE[d]}"/>')
        else:
            dim.append(f'<rect x="{x:.1f}" y="{y:.1f}" width="{CW}" height="{CELL}" rx="14" fill="#9FB0FF" opacity="0.055"/>')

svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{W}" viewBox="0 0 {W} {W}">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#1B2468"/><stop offset="0.55" stop-color="#0A0F34"/><stop offset="1" stop-color="#04061C"/>
    </linearGradient>
    <radialGradient id="halo" cx="0.5" cy="0.5" r="0.5">
      <stop offset="0" stop-color="#FF7A45" stop-opacity="0.34"/><stop offset="0.6" stop-color="#7A3CFF" stop-opacity="0.10"/><stop offset="1" stop-color="#7A3CFF" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="gloss" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#FFFFFF" stop-opacity="0.14"/><stop offset="0.5" stop-color="#FFFFFF" stop-opacity="0"/>
    </linearGradient>
    <clipPath id="body"><rect x="{X0}" y="{Y0}" width="{S}" height="{S}" rx="{R}"/></clipPath>
    <filter id="shadow" x="-10%" y="-10%" width="120%" height="125%">
      <feDropShadow dx="0" dy="14" stdDeviation="16" flood-color="#000" flood-opacity="0.45"/>
    </filter>
    <filter id="grain" x="0" y="0" width="100%" height="100%">
      <feTurbulence type="fractalNoise" baseFrequency="0.85" numOctaves="2" seed="7" result="n"/>
      <feColorMatrix type="matrix" values="0 0 0 0 1  0 0 0 0 1  0 0 0 0 1  0 0 0 0.9 -0.35"/>
    </filter>
    <filter id="glow" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="20"/></filter>
    <filter id="tight" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="6"/></filter>
  </defs>

  <rect x="{X0}" y="{Y0}" width="{S}" height="{S}" rx="{R}" fill="url(#bg)" filter="url(#shadow)"/>
  <g clip-path="url(#body)">
    <circle cx="512" cy="506" r="430" fill="url(#halo)"/>
    {"".join(dim)}
    <g filter="url(#glow)" opacity="0.85">{"".join(lit)}</g>
    <g filter="url(#tight)" opacity="0.55">{"".join(lit)}</g>
    {"".join(lit)}
    <rect x="{X0}" y="{Y0}" width="{S}" height="{S*0.55:.0f}" fill="url(#gloss)"/>
    <rect x="{X0}" y="{Y0}" width="{S}" height="{S}" filter="url(#grain)" opacity="0.10"/>
  </g>
  <rect x="{X0+1.5}" y="{Y0+1.5}" width="{S-3}" height="{S-3}" rx="{R-1.5}" fill="none" stroke="#FFFFFF" stroke-opacity="0.16" stroke-width="3"/>
</svg>'''
open("icon.svg", "w").write(svg)
