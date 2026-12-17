#!/usr/bin/env python3
"""Synthesises every sound in Parlor into App/Parlor/Sounds/.

They're built from the same few ingredients (short clicks, filtered noise,
decaying sine tones) so they sound like one family. To change a sound, edit
its function below and run:  python3 tools/make_sounds.py
It also writes tools/listen.html, a page for hearing them all.
Standard library only.
"""
import base64, math, random, struct, wave
from pathlib import Path

RATE = 44_100
OUT = Path(__file__).resolve().parent.parent / "App/Parlor/Sounds"
rng = random.Random(7)


def silence(seconds):
    return [0.0] * int(seconds * RATE)


def tone(freq, seconds, decay, attack=0.001, to=None):
    """A sine that fades out exponentially. `to` glides the pitch there."""
    out, phase = [], 0.0
    n = int(seconds * RATE)
    for i in range(n):
        t = i / RATE
        f = freq if to is None else freq * (to / freq) ** (i / n)
        phase += 2 * math.pi * f / RATE
        out.append(math.sin(phase) * min(t / attack, 1.0) * math.exp(-t / decay))
    return out


def noise(seconds, decay, low, high, attack=0.001):
    """White noise kept between `low` and `high` Hz, fading out."""
    a_low = math.exp(-2 * math.pi * high / RATE)
    a_high = math.exp(-2 * math.pi * low / RATE)
    out, lp, slow = [], 0.0, 0.0
    for i in range(int(seconds * RATE)):
        t = i / RATE
        lp = (1 - a_low) * rng.uniform(-1, 1) + a_low * lp
        slow = (1 - a_high) * lp + a_high * slow
        out.append((lp - slow) * min(t / attack, 1.0) * math.exp(-t / decay))
    return out


def mix(*layers):
    """Each layer is (start_seconds, gain, samples)."""
    length = max(int(s * RATE) + len(x) for s, _, x in layers)
    out = [0.0] * length
    for start, gain, samples in layers:
        o = int(start * RATE)
        for i, v in enumerate(samples):
            out[o + i] += v * gain
    return out


def bell(freq, seconds, decay):
    return mix((0, 1.0, tone(freq, seconds, decay, 0.002)),
               (0, 0.32, tone(freq * 2.0, seconds, decay * 0.55, 0.002)),
               (0, 0.14, tone(freq * 2.76, seconds, decay * 0.3, 0.002)))


def click(freq=2200, decay=0.0028):
    return mix((0, 1.0, tone(freq, 0.02, decay, 0.0004)),
               (0, 0.5, noise(0.012, 0.0018, 1500, 7000, 0.0003)))


def save(name, samples, peak):
    top = max(abs(v) for v in samples) or 1
    fade = min(int(0.004 * RATE), len(samples))
    for i in range(fade):                       # no click at the end
        samples[-1 - i] *= i / fade
    data = b"".join(struct.pack("<h", int(v / top * peak * 32767)) for v in samples)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(RATE); f.writeframes(data)


# What the listening page shows: (group, [(name, files, when it plays)]).
PAGE = [
    ("Everywhere", [("Tap", ["tap"], "Opening a game, choosing an option"),
                    ("Win", ["win"], "Any win, or a new Pinball best")]),
    ("Mines", [("Open", [f"cell{i}" for i in range(8)], "Cells opening, one note per wave"),
               ("One cell", ["cell0"], "Opening a single cell"),
               ("Flag", ["flag"], "Placing or removing a flag"),
               ("Mine", ["mine"], "Hitting a mine")]),
    ("Cards", [("Card", ["card"], "A card dealt or moved"),
               ("Flip", ["flip"], "A card turning over"),
               ("Chips", ["chips"], "Blinds, bets, calls, raises"),
               ("Knock", ["knock"], "A check in Poker"),
               ("No", ["nope"], "A Solitaire move that isn't allowed")]),
    ("Pinball", [("Drop", ["drop"], "A new ball arriving"),
                 ("Paddle", ["paddle"], "Pressing a paddle"),
                 ("Bumper", ["bumper"], "Ball off a bumper"),
                 ("Island", ["island"], "Ball hits the Dynamic Island"),
                 ("Drain", ["drain"], "Ball lost")]),
]


def write_page():
    data = {p.stem: base64.b64encode(p.read_bytes()).decode() for p in OUT.glob("*.wav")}
    rows = ""
    for group, items in PAGE:
        rows += f"<h2>{group}</h2>"
        for name, files, when in items:
            rows += (f'<button data-s="{",".join(files)}"><b>{name}</b>'
                     f"<span>{when}</span><i>Play</i></button>")
    sources = ",".join(f'"{k}":"{v}"' for k, v in data.items())
    html = """<!DOCTYPE html><meta charset="utf-8">
<meta name="viewport" content="width=device-width"><title>Parlor sounds</title>
<style>
body{background:#000;color:#fff;font:16px -apple-system,sans-serif;max-width:520px;margin:0 auto;padding:40px 22px}
h1{font-size:34px;font-weight:450;letter-spacing:-.6px;margin:0 0 8px}
h2{font-size:13px;font-weight:400;color:#666;margin:38px 0 6px}
p{color:#888;margin:0;font-size:14px}
button{display:grid;grid-template-columns:96px 1fr auto;gap:12px;align-items:baseline;width:100%;
  padding:15px 0;background:none;border:0;border-bottom:1px solid #1d1d1d;color:#fff;font:inherit;text-align:left;cursor:pointer}
b{font-weight:450} span{color:#888;font-size:14px} i{font-style:normal;color:#555;font-size:13px}
button:hover i{color:#fff} button:active{opacity:.5}
</style>
<h1>Parlor sounds</h1><p>Click a row to hear it. Losing a hand is silent on purpose.</p>
""" + rows + """
<script>
const raw={""" + sources + """}, ctx=new AudioContext(), buf={};
for (const k in raw) ctx.decodeAudioData(Uint8Array.from(atob(raw[k]),c=>c.charCodeAt(0)).buffer).then(b=>buf[k]=b);
document.querySelectorAll("button").forEach(el=>el.onclick=()=>{
  ctx.resume();
  el.dataset.s.split(",").forEach((k,i)=>{
    const src=ctx.createBufferSource(), g=ctx.createGain();
    src.buffer=buf[k]; g.gain.value=1-i*.07; src.connect(g).connect(ctx.destination);
    src.start(ctx.currentTime+i*.048);
  });
});
</script>"""
    (OUT.parents[2] / "tools/listen.html").write_text(html)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    s = {}
    # Interface
    s["tap"] = (click(2100), 0.16)
    s["nope"] = (mix((0, 1, tone(190, 0.11, 0.03, 0.003)), (0, 0.4, tone(150, 0.11, 0.035, 0.003))), 0.22)
    # Mines: eight steps up a pentatonic scale, for the cascade
    for i, semis in enumerate([0, 2, 4, 7, 9, 12, 14, 16]):
        f = 523.25 * 2 ** (semis / 12)
        s[f"cell{i}"] = (mix((0, 1, tone(f, 0.09, 0.022, 0.001)), (0, 0.25, click(2600, 0.0018))), 0.22)
    s["flag"] = (mix((0, 0.8, click(1500)), (0.05, 1, click(2300))), 0.25)
    s["mine"] = (mix((0, 1, tone(105, 0.55, 0.14, 0.003, to=48)), (0, 0.55, noise(0.3, 0.06, 60, 700))), 0.5)
    # Cards
    s["card"] = (noise(0.085, 0.017, 1800, 6500, 0.0025), 0.28)
    s["flip"] = (mix((0, 0.7, noise(0.11, 0.035, 1200, 5200, 0.012)), (0.085, 0.55, click(1900, 0.002))), 0.27)
    s["chips"] = (mix((0, 1, click(3100, 0.006)), (0.032, 0.75, click(4200, 0.005)), (0.066, 0.55, click(3500, 0.005))), 0.22)
    s["knock"] = (mix((0, 1, tone(235, 0.1, 0.022, 0.001)), (0, 0.3, click(900, 0.004)),
                      (0.13, 0.75, tone(220, 0.1, 0.02, 0.001)), (0.13, 0.22, click(850, 0.004))), 0.3)
    # Pinball
    s["paddle"] = (mix((0, 1, tone(150, 0.07, 0.016, 0.001)), (0, 0.35, click(1300, 0.003))), 0.27)
    s["bumper"] = (mix((0, 1, tone(330, 0.19, 0.042, 0.001)), (0, 0.35, tone(330 * 2.76, 0.12, 0.014, 0.001)),
                       (0, 0.3, click(1700, 0.002))), 0.33)
    s["island"] = (mix((0, 1, bell(1046.5, 0.9, 0.26)), (0.045, 0.6, bell(1568, 0.8, 0.22))), 0.36)
    s["drop"] = (tone(390, 0.3, 0.13, 0.06, to=640), 0.14)
    s["drain"] = (tone(430, 0.5, 0.17, 0.015, to=175), 0.2)
    # Every game
    s["win"] = (mix((0, 1, bell(659.25, 1.1, 0.34)), (0.12, 0.95, bell(987.77, 1.1, 0.4))), 0.34)

    for old in OUT.glob("*.wav"):
        old.unlink()
    for name, (samples, peak) in s.items():
        save(name, samples, peak)
    write_page()
    total = sum(p.stat().st_size for p in OUT.glob("*.wav"))
    print(f"{len(s)} sounds, {total / 1024:.0f} KB -> {OUT}")


if __name__ == "__main__":
    main()
