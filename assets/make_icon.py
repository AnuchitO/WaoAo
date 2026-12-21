# Generates the WaoAo icon: a khaen (Isan bamboo mouth organ) drawn as a sound waveform,
# on indigo with a stepped mudmee (ikat) band.
W = 1024
X0, Y0, S, R = 100, 100, 824, 186

def cells_diamond(cx, cy, n, cell, fills):
    """Stepped (ikat) diamond made of square cells. fills(d) -> colour for Manhattan distance d."""
    out = []
    for dy in range(-n, n + 1):
        for dx in range(-n, n + 1):
            d = abs(dx) + abs(dy)
            if d <= n:
                out.append(f'<rect x="{cx + dx*cell - cell/2:.1f}" y="{cy + dy*cell - cell/2:.1f}" '
                           f'width="{cell}" height="{cell}" fill="{fills(d)}"/>')
    return "".join(out)

def mudmee_row(y, cell=9, n=4, count=8):
    step = (2*n + 3) * cell
    total = step * count
    start = X0 + (S - total) / 2 + step / 2
    parts = []
    for i in range(count):
        cx = start + i * step
        parts.append(cells_diamond(cx, y, n, cell,
            lambda d: "#F2D27A" if d == 0 else ("#C8372D" if d <= 2 else ("#F4EAD2" if d == n else "#C8372D"))))
        # feathered ikat stubs between diamonds
        parts.append(f'<rect x="{cx + (n+1)*cell:.1f}" y="{y - cell/2:.1f}" width="{cell}" height="{cell}" fill="#E3B04B"/>')
    return "".join(parts)

# --- khaen / waveform bars
heights = [190, 280, 370, 450, 530, 450, 370, 280, 190]
bw, gap = 54, 22
total = len(heights) * bw + (len(heights) - 1) * gap
bx0 = (W - total) / 2
cy = 436
bars, nodes = [], []
for i, h in enumerate(heights):
    x = bx0 + i * (bw + gap)
    y = cy - h / 2
    bars.append(f'<rect x="{x:.1f}" y="{y:.1f}" width="{bw}" height="{h}" rx="{bw/2}" fill="url(#bamboo)"/>')
    # bamboo node + pipe opening
    for frac in (0.30,):
        ny = y + h * frac
        nodes.append(f'<rect x="{x+4:.1f}" y="{ny:.1f}" width="{bw-8}" height="5" rx="2.5" fill="#7A4B12" opacity="0.38"/>')
    nodes.append(f'<ellipse cx="{x+bw/2:.1f}" cy="{y+16:.1f}" rx="9" ry="6" fill="#3A220A" opacity="0.55"/>')

band_y, band_h = cy + 40, 44
svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{W}" viewBox="0 0 {W} {W}">
  <defs>
    <linearGradient id="indigo" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#26397A"/><stop offset="1" stop-color="#0C1538"/>
    </linearGradient>
    <radialGradient id="glow" cx="0.5" cy="0.45" r="0.55">
      <stop offset="0" stop-color="#F2C45A" stop-opacity="0.38"/><stop offset="1" stop-color="#F2C45A" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="bamboo" x1="0" y1="0" x2="1" y2="0">
      <stop offset="0" stop-color="#E7B04A"/><stop offset="0.45" stop-color="#FBEBB0"/><stop offset="1" stop-color="#D9983A"/>
    </linearGradient>
    <linearGradient id="red" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#E5483C"/><stop offset="1" stop-color="#A62820"/>
    </linearGradient>
    <linearGradient id="gloss" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#FFFFFF" stop-opacity="0.16"/><stop offset="1" stop-color="#FFFFFF" stop-opacity="0"/>
    </linearGradient>
    <clipPath id="body"><rect x="{X0}" y="{Y0}" width="{S}" height="{S}" rx="{R}"/></clipPath>
    <filter id="shadow" x="-10%" y="-10%" width="120%" height="125%">
      <feDropShadow dx="0" dy="14" stdDeviation="16" flood-color="#000" flood-opacity="0.42"/>
    </filter>
    <filter id="soft"><feDropShadow dx="0" dy="6" stdDeviation="7" flood-color="#000" flood-opacity="0.4"/></filter>
  </defs>

  <rect x="{X0}" y="{Y0}" width="{S}" height="{S}" rx="{R}" fill="url(#indigo)" filter="url(#shadow)"/>
  <g clip-path="url(#body)">
    <rect x="{X0}" y="{Y0}" width="{S}" height="{S}" fill="url(#glow)"/>

    <!-- sound arcs -->
    <g fill="none" stroke="#F2C45A" stroke-linecap="round" opacity="0.42" stroke-width="11">
      <path d="M 156 330 Q 124 436 156 542"/><path d="M 140 300 Q 92 436 140 572"/>
      <path d="M 868 330 Q 900 436 868 542"/><path d="M 884 300 Q 932 436 884 572"/>
    </g>

    <!-- mudmee band -->
    <rect x="{X0}" y="728" width="{S}" height="{Y0+S-728}" fill="#0A1230"/>
    <rect x="{X0}" y="728" width="{S}" height="8" fill="#E3B04B"/>
    <rect x="{X0}" y="742" width="{S}" height="3" fill="#F4EAD2" opacity="0.8"/>
    {mudmee_row(826)}
    <rect x="{X0}" y="{Y0+S-30}" width="{S}" height="3" fill="#F4EAD2" opacity="0.8"/>

    <!-- khaen pipes as waveform -->
    <g filter="url(#soft)">{"".join(bars)}</g>
    {"".join(nodes)}
    <!-- binding band -->
    <g filter="url(#soft)">
      <rect x="{bx0-26:.1f}" y="{band_y}" width="{total+52:.1f}" height="{band_h}" rx="12" fill="url(#red)"/>
      <rect x="{bx0-26:.1f}" y="{band_y+6}" width="{total+52:.1f}" height="4" fill="#F2D27A" opacity="0.9"/>
      <rect x="{bx0-26:.1f}" y="{band_y+band_h-10}" width="{total+52:.1f}" height="4" fill="#F2D27A" opacity="0.9"/>
    </g>

    <rect x="{X0}" y="{Y0}" width="{S}" height="{S//2}" fill="url(#gloss)"/>
  </g>
  <rect x="{X0+1.5}" y="{Y0+1.5}" width="{S-3}" height="{S-3}" rx="{R-1.5}" fill="none" stroke="#FFFFFF" stroke-opacity="0.14" stroke-width="3"/>
</svg>'''
open("icon.svg", "w").write(svg)
