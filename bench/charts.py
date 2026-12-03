#!/usr/bin/env python3
"""Render the article charts from results/<tag>/summary.json to PNG with headless Chrome.

    bench/charts.py <tag> [<tag> ...]

Writes results/charts/<name>.html (the chart source) and results/charts/<name>.png.
Charts are static images for a blog post, so every bar carries its value as a label:
the label is the relief for the lighter series colors, which sit under 3:1 on white.
"""
import json
import subprocess
import sys
from html import escape
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "results" / "charts"

# Inter Tight and JetBrains Mono (both SIL OFL), fetched once next to the chart sources.
FONT_SANS = "fonts/inter-tight.woff2"
FONT_MONO = "fonts/jetbrains-mono.woff2"
FONT_SOURCES = {
    FONT_SANS: "https://cdn.jsdelivr.net/fontsource/fonts/inter-tight:vf@latest/latin-wght-normal.woff2",
    FONT_MONO: "https://cdn.jsdelivr.net/fontsource/fonts/jetbrains-mono:vf@latest/latin-wght-normal.woff2",
}

# Categorical slots 1-5 of the reference palette, in fixed order; validated as an
# adjacent set on white (worst CVD dE 11.8, normal-vision dE 20.5).
STACKS = [
    ("rust", "Laravel Rust", "#257de0"),
    ("go", "Laravel Go", "#f47230"),
    ("php-octane", "Octane (FrankenPHP worker)", "#00b894"),
    ("php-frankenphp", "FrankenPHP classic", "#f2a600"),
    ("php-fpm", "nginx + PHP-FPM", "#ee7fac"),
]
COMPILED = {"rust": "Rust", "go": "Go"}
ENDPOINTS = [
    ("hello", "Static JSON"),
    ("post", "One post by id"),
    ("list", "20 posts with authors"),
    ("vote", "Increment a counter"),
    ("page", "Rendered HTML page"),
]

TEXT, TEXT_2, GRID, SURFACE = "#191919", "#666666", "#e6e6e6", "#ffffff"


def fmt(v):
    return f"{v:,.0f}"


def legend(stacks):
    items = "".join(
        f'<span class="key"><i style="background:{c}"></i>{escape(label)}</span>' for _, label, c in stacks
    )
    return f'<div class="legend">{items}</div>'


def panel(title, rows, unit, width=656, bar_h=22, gap=8, label_w=0, note=""):
    """One small-multiple: horizontal bars on a shared zero baseline, own scale."""
    vmax = max(v for _, _, v in rows) or 1
    pad_l, pad_r, top = 8 + label_w, 96, 34
    plot_w = width - pad_l - pad_r
    h = top + len(rows) * (bar_h + gap) + 6
    parts = [f'<svg width="{width}" height="{h}" viewBox="0 0 {width} {h}" role="img" aria-label="{escape(title)}">',
             f'<text x="8" y="18" class="ptitle">{escape(title)}</text>']
    if note:
        parts.append(f'<text x="{width - 8}" y="18" class="pnote" text-anchor="end">{escape(note)}</text>')
    parts.append(f'<line x1="{pad_l}" y1="{top - 6}" x2="{pad_l}" y2="{h - 4}" stroke="{GRID}" stroke-width="1"/>')
    for i, (_, color, v) in enumerate(rows):
        y = top + i * (bar_h + gap)
        w = max(2.0, plot_w * v / vmax)
        r = min(4, w / 2)
        # Square end on the baseline, 4px rounded data end.
        parts.append(
            f'<path d="M{pad_l},{y} h{w - r} a{r},{r} 0 0 1 {r},{r} v{bar_h - 2 * r} a{r},{r} 0 0 1 -{r},{r} h-{w - r} z" fill="{color}"/>'
        )
        parts.append(f'<text x="{pad_l + w + 8}" y="{y + bar_h / 2 + 5}" class="val">{fmt(v)}{unit}</text>')
    parts.append("</svg>")
    return "".join(parts)


def page(title, subtitle, body, footnote):
    return f"""<!DOCTYPE html>
<html><head><meta charset="utf-8"><style>
@font-face {{ font-family: "Inter Tight"; src: url({FONT_SANS}) format("woff2"); font-weight: 100 900; }}
@font-face {{ font-family: "JetBrains Mono"; src: url({FONT_MONO}) format("woff2"); font-weight: 100 800; }}
html, body {{ margin: 0; background: {SURFACE}; }}
#chart {{ width: 656px; padding: 28px 32px 24px; font-family: "Inter Tight", system-ui, sans-serif; color: {TEXT}; }}
h1 {{ font-size: 22px; font-weight: 600; margin: 0 0 4px; letter-spacing: -0.01em; }}
.sub {{ font-size: 15px; color: {TEXT_2}; margin: 0 0 18px; }}
.legend {{ display: flex; flex-wrap: wrap; gap: 8px 22px; font-size: 14px; margin: 0 0 14px; }}
.key {{ display: inline-flex; align-items: center; gap: 8px; }}
.key i {{ width: 12px; height: 12px; border-radius: 3px; display: inline-block; }}
.grid {{ display: grid; grid-template-columns: 1fr; gap: 10px; }}
.ptitle {{ font: 600 15px "Inter Tight", system-ui, sans-serif; fill: {TEXT}; }}
.pnote {{ font: 13px "Inter Tight", system-ui, sans-serif; fill: {TEXT_2}; }}
.val {{ font: 500 13px "JetBrains Mono", ui-monospace, monospace; fill: {TEXT}; }}
.foot {{ font-size: 13px; color: {TEXT_2}; margin-top: 14px; line-height: 1.5; }}
</style></head><body><div id="chart">
<h1>{escape(title)}</h1><p class="sub">{escape(subtitle)}</p>
{body}
<p class="foot">{escape(footnote)}</p>
</div></body></html>"""


def ensure_fonts():
    for rel, url in FONT_SOURCES.items():
        path = OUT / rel
        if not path.exists():
            path.parent.mkdir(parents=True, exist_ok=True)
            subprocess.run(["curl", "-fsSL", "-o", str(path), url], check=True)


def render(name, html):
    OUT.mkdir(parents=True, exist_ok=True)
    ensure_fonts()
    src = OUT / f"{name}.html"
    png = OUT / f"{name}.png"
    src.write_text(html)
    # Screenshot generously, then trim the white margin so the PNG is exactly the chart.
    subprocess.run(
        ["google-chrome", "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=2",
         "--window-size=760,1600", "--virtual-time-budget=8000", "--allow-file-access-from-files", f"--screenshot={png}", src.as_uri()],
        check=True, capture_output=True,
    )
    # Keep the full 720 CSS px (1440 device px) width; cut only the empty space below the chart.
    geometry = subprocess.run(["convert", str(png), "-trim", "-format", "%h %Y", "info:"],
                              check=True, capture_output=True, text=True).stdout.split()
    bottom = int(geometry[0]) + int(geometry[1].lstrip("+")) + 40
    subprocess.run(["convert", str(png), "-crop", f"1440x{bottom}+0+0", "+repage", str(png)], check=True)
    print(png)


def throughput_chart(summary, name, title, subtitle, footnote):
    tp = summary["throughput"]
    stacks = [s for s in STACKS if s[0] in tp]
    panels = []
    for ep, ep_label in ENDPOINTS:
        rows = [(label, color, tp[key][ep]["rps"]) for key, label, color in stacks if ep in tp[key]]
        if rows:
            by_key = {key: v for (_, _, v), (key, *_) in zip(rows, stacks)}
            best_php = max((v for k, v in by_key.items() if k not in COMPILED), default=None)
            parts = [f"{name} {by_key[k] / best_php:.1f}x" for k, name in COMPILED.items() if k in by_key]
            note = " · ".join(parts) + " best PHP" if parts and best_php else ""
            panels.append(panel(ep_label, rows, "", note=note))
    body = legend(stacks) + f'<div class="grid">{"".join(panels)}</div>'
    render(name, page(title, subtitle, body, footnote))


def memory_chart(summary, name, title, subtitle, footnote):
    tp = summary["throughput"]
    stacks = [s for s in STACKS if s[0] in tp]
    idle = [(label, color, tp[key]["_idle_mem_mib"]) for key, label, color in stacks]
    peak = [(label, color, max(tp[key][ep].get("mem_peak_mib") or 0 for ep, _ in ENDPOINTS if ep in tp[key]))
            for key, label, color in stacks]
    body = legend(stacks) + '<div class="grid">' + panel("Idle, after start", idle, " MiB") + \
        panel("Peak under load", peak, " MiB") + "</div>"
    render(name, page(title, subtitle, body, footnote))


def main():
    for tag in sys.argv[1:] or ["stock"]:
        summary = json.loads((ROOT / "results" / tag / "summary.json").read_text())
        label = {"stock": "Default settings", "tuned": "Best settings per stack"}.get(tag, tag)
        throughput_chart(
            summary, f"throughput-{tag}",
            f"Requests per second, {label.lower()}",
            "Laravel Rust 0.1.4 and Laravel Go 0.1.0 vs Laravel 13 on PHP 8.5. Higher is better. Each panel has its own scale.",
            "4 dedicated vCPU app server, Postgres 18 on a second server, load from a third. "
            "64 connections, median of 3 × 30 s runs.",
        )
        memory_chart(
            summary, f"memory-{tag}",
            f"Container memory, {label.lower()}",
            "Resident memory of the whole app container (cgroup, excluding page cache). Lower is better.",
            "Peak is the highest sample across all five endpoints at full load.",
        )


if __name__ == "__main__":
    main()
