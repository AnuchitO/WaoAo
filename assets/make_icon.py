# WaoAo icon v4: a voice waveform in light-to-dark green.
# Two masters: "full" (7 bars, depth and highlights) for 64 px and up,
# and "small" (5 chunky bars, flat) so 16/32 px stay crisp.
import sys
W = 1024
X0, Y0, S, R = 100, 100, 824, 186

SPECS = {
    "full":  dict(heights=[190, 340, 520, 400, 580, 300, 170], bw=70, gap=30, detail=True),
    "small": dict(heights=[260, 440, 620, 380, 220],           bw=92, gap=38, detail=False),
}

def build(kind):
    sp = SPECS[kind]
    heights, bw, gap, detail = sp["heights"], sp["bw"], sp["gap"], sp["detail"]
    total = len(heights) * bw + (len(heights) - 1) * gap
    bx0 = (W - total) / 2
    cy = 512
    bars, spec = [], []
    for i, h in enumerate(heights):
        x = bx0 + i * (bw + gap)
        y = cy - h / 2
        bars.append(f'<rect x="{x:.1f}" y="{y:.1f}" width="{bw}" height="{h}" rx="{bw/2}" fill="url(#bar)"/>')
        if detail:
            spec.append(f'<rect x="{x+13:.1f}" y="{y+26:.1f}" width="9" height="{h-52}" rx="4.5" fill="#FFFFFF" opacity="0.42"/>')
    bars_s, spec_s = "".join(bars), "".join(spec)
    extras = ""
    if detail:
        extras = f'''
    <g filter="url(#drop)">{bars_s}</g>
    {spec_s}'''
        glow = f'<g filter="url(#glow)" opacity="0.5">{bars_s}</g>'
    else:
        glow = ""
        extras = bars_s
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{W}" viewBox="0 0 {W} {W}">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#1F7C56"/><stop offset="0.5" stop-color="#0C4430"/><stop offset="1" stop-color="#052B1E"/>
    </linearGradient>
    <radialGradient id="halo" cx="0.5" cy="0.5" r="0.5">
      <stop offset="0" stop-color="#8CFFBC" stop-opacity="0.22"/><stop offset="1" stop-color="#8CFFBC" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="bar" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#F0FFF4"/><stop offset="0.45" stop-color="#9DEFB8"/><stop offset="1" stop-color="#34C47C"/>
    </linearGradient>
    <linearGradient id="gloss" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#FFFFFF" stop-opacity="0.12"/><stop offset="1" stop-color="#FFFFFF" stop-opacity="0"/>
    </linearGradient>
    <clipPath id="body"><rect x="{X0}" y="{Y0}" width="{S}" height="{S}" rx="{R}"/></clipPath>
    <filter id="shadow" x="-10%" y="-10%" width="120%" height="125%">
      <feDropShadow dx="0" dy="14" stdDeviation="16" flood-color="#000" flood-opacity="0.45"/>
    </filter>
    <filter id="drop" x="-30%" y="-30%" width="160%" height="170%">
      <feDropShadow dx="0" dy="14" stdDeviation="12" flood-color="#021A12" flood-opacity="0.55"/>
    </filter>
    <filter id="glow" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="24"/></filter>
  </defs>
  <rect x="{X0}" y="{Y0}" width="{S}" height="{S}" rx="{R}" fill="url(#bg)" filter="url(#shadow)"/>
  <g clip-path="url(#body)">
    <circle cx="512" cy="512" r="400" fill="url(#halo)"/>
    {glow}{extras}
    <rect x="{X0}" y="{Y0}" width="{S}" height="{S*0.5:.0f}" fill="url(#gloss)"/>
  </g>
  <rect x="{X0+1.5}" y="{Y0+1.5}" width="{S-3}" height="{S-3}" rx="{R-1.5}" fill="none" stroke="#FFFFFF" stroke-opacity="0.16" stroke-width="3"/>
</svg>'''

if __name__ == "__main__":
    for k in SPECS:
        open(f"icon{'' if k == 'full' else '-small'}.svg", "w").write(build(k))
