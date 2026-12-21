# WaoAo icon v3: a voice waveform in light-to-dark green, with a faint Isan stepped (mudmee) zigzag at the base.
W = 1024
X0, Y0, S, R = 100, 100, 824, 186

heights = [150, 270, 400, 310, 520, 350, 430, 250, 150]
bw, gap = 54, 25
total = len(heights) * bw + (len(heights) - 1) * gap
bx0 = (W - total) / 2
cy = 492

bars = []
for i, h in enumerate(heights):
    x = bx0 + i * (bw + gap)
    y = cy - h / 2
    bars.append(f'<rect x="{x:.1f}" y="{y:.1f}" width="{bw}" height="{h}" rx="{bw/2}" fill="url(#bar)"/>')

# stepped zigzag (ikat feel), drawn as small squares
cell = 10
zig = []
steps = [0, 1, 2, 3, 2, 1]            # up and down staircase
per = len(steps)
n = int(S / (cell * per)) + 2
for k in range(n * per):
    s = steps[k % per]
    x = X0 + k * cell - 5
    y = 806 - s * cell
    zig.append(f'<rect x="{x}" y="{y}" width="{cell-2}" height="{cell-2}" rx="2" fill="#B9F6C9"/>')

svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{W}" viewBox="0 0 {W} {W}">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#176B4A"/><stop offset="0.55" stop-color="#0B3F2C"/><stop offset="1" stop-color="#05241A"/>
    </linearGradient>
    <radialGradient id="halo" cx="0.5" cy="0.5" r="0.5">
      <stop offset="0" stop-color="#7BFFB0" stop-opacity="0.26"/><stop offset="1" stop-color="#7BFFB0" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="bar" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#E4FFE9"/><stop offset="0.5" stop-color="#9BEDB4"/><stop offset="1" stop-color="#3FBF7A"/>
    </linearGradient>
    <linearGradient id="gloss" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#FFFFFF" stop-opacity="0.13"/><stop offset="1" stop-color="#FFFFFF" stop-opacity="0"/>
    </linearGradient>
    <clipPath id="body"><rect x="{X0}" y="{Y0}" width="{S}" height="{S}" rx="{R}"/></clipPath>
    <filter id="shadow" x="-10%" y="-10%" width="120%" height="125%">
      <feDropShadow dx="0" dy="14" stdDeviation="16" flood-color="#000" flood-opacity="0.45"/>
    </filter>
    <filter id="glow" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="22"/></filter>
    <filter id="grain" x="0" y="0" width="100%" height="100%">
      <feTurbulence type="fractalNoise" baseFrequency="0.85" numOctaves="2" seed="7"/>
      <feColorMatrix type="matrix" values="0 0 0 0 1  0 0 0 0 1  0 0 0 0 1  0 0 0 0.9 -0.35"/>
    </filter>
  </defs>

  <rect x="{X0}" y="{Y0}" width="{S}" height="{S}" rx="{R}" fill="url(#bg)" filter="url(#shadow)"/>
  <g clip-path="url(#body)">
    <circle cx="512" cy="492" r="400" fill="url(#halo)"/>
    <g filter="url(#glow)" opacity="0.55">{"".join(bars)}</g>
    {"".join(bars)}
    <g opacity="0.55">{"".join(zig)}</g>
    <rect x="{X0}" y="{Y0}" width="{S}" height="{S*0.5:.0f}" fill="url(#gloss)"/>
    <rect x="{X0}" y="{Y0}" width="{S}" height="{S}" filter="url(#grain)" opacity="0.10"/>
  </g>
  <rect x="{X0+1.5}" y="{Y0+1.5}" width="{S-3}" height="{S-3}" rx="{R-1.5}" fill="none" stroke="#FFFFFF" stroke-opacity="0.16" stroke-width="3"/>
</svg>'''
open("icon.svg", "w").write(svg)
