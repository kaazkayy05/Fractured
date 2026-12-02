"""Procedural sound effects + music loops for Fractured (pure Python stdlib, deterministic).

    python art/scripts/build_audio.py

Writes 22.05 kHz mono 16-bit WAVs to audio/ (sfx_*.wav one-shots, music_*.wav seamless loops).
Every sound is synthesised here from oscillators, noise, envelopes and simple filters, so the team can tweak
any of them by editing a few numbers and re-running the script.
"""
import math
import os
import random
import struct
import wave

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "audio")
TAU = math.tau
rng = random.Random(20261201)


# ------------------------------------------------------------------ building blocks
def n_samples(sec):
    return int(sec * SR)


def silence(sec):
    return [0.0] * n_samples(sec)


def osc(freq, sec, shape="sine", amp=1.0, freq_end=None, curve=1.0, vib=0.0, vib_rate=5.0, phase=0.0):
    """Oscillator with an optional pitch sweep (freq -> freq_end, curve shapes the sweep)."""
    n = n_samples(sec)
    out = [0.0] * n
    ph = phase
    for i in range(n):
        t = i / n if n else 0.0
        f = freq if freq_end is None else freq + (freq_end - freq) * (t ** curve)
        if vib:
            f *= 1.0 + vib * math.sin(TAU * vib_rate * i / SR)
        ph += f / SR
        p = ph % 1.0
        if shape == "sine":
            v = math.sin(TAU * p)
        elif shape == "square":
            v = 1.0 if p < 0.5 else -1.0
        elif shape == "saw":
            v = 2.0 * p - 1.0
        elif shape == "tri":
            v = 4.0 * abs(p - 0.5) - 1.0
        else:
            v = 0.0
        out[i] = v * amp
    return out


def noise(sec, amp=1.0):
    return [rng.uniform(-1.0, 1.0) * amp for _ in range(n_samples(sec))]


def env(sig, a=0.005, d=0.1, s=0.0, r=0.0, hold=0.0, power=1.0):
    """ADSR-ish envelope over the whole signal (s = sustain level held until the release starts)."""
    n = len(sig)
    na, nd, nh, nr = n_samples(a), n_samples(d), n_samples(hold), n_samples(r)
    out = [0.0] * n
    for i in range(n):
        if i < na:
            g = i / max(1, na)
        elif i < na + nd:
            g = 1.0 - (1.0 - s) * ((i - na) / max(1, nd))
        elif i < n - nr or nr == 0:
            g = s if (s > 0 or nh == 0) else 0.0
            if s == 0 and i >= na + nd:
                g = 0.0
        else:
            g = s * (1.0 - (i - (n - nr)) / max(1, nr))
        out[i] = sig[i] * (max(0.0, g) ** power)
    return out


def decay(sig, sec, attack=0.003, power=1.0):
    """Exponential-ish decay envelope (most percussive sounds)."""
    n = len(sig)
    na = n_samples(attack)
    k = 1.0 / max(1e-4, sec)
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        g = (i / na) if i < na else math.exp(-k * (t - attack) * 3.0)
        out[i] = sig[i] * (g ** power)
    return out


def lowpass(sig, cutoff, cutoff_end=None):
    out = [0.0] * len(sig)
    y = 0.0
    n = len(sig)
    for i, x in enumerate(sig):
        c = cutoff if cutoff_end is None else cutoff + (cutoff_end - cutoff) * (i / max(1, n))
        a = 1.0 - math.exp(-TAU * c / SR)
        y += a * (x - y)
        out[i] = y
    return out


def highpass(sig, cutoff):
    lp = lowpass(sig, cutoff)
    return [x - l for x, l in zip(sig, lp)]


def bandpass(sig, lo, hi, lo_end=None, hi_end=None):
    return highpass(lowpass(sig, hi, hi_end), lo if lo_end is None else (lo + lo_end) * 0.5)


def mix(*sigs, gains=None):
    n = max(len(s) for s in sigs)
    out = [0.0] * n
    for k, s in enumerate(sigs):
        g = 1.0 if gains is None else gains[k]
        for i, v in enumerate(s):
            out[i] += v * g
    return out


def offset(sig, sec):
    return [0.0] * n_samples(sec) + sig


def drive(sig, amount=2.0):
    return [math.tanh(x * amount) / math.tanh(amount) for x in sig]


def gain(sig, g):
    return [x * g for x in sig]


def delay(sig, sec, feedback=0.35, wet=0.4, tail=0.0):
    d = n_samples(sec)
    out = sig + [0.0] * n_samples(tail)
    buf = out[:]
    for i in range(d, len(out)):
        buf[i] = out[i] + buf[i - d] * feedback
    return [o * (1 - wet) + b * wet for o, b in zip(out, buf)]


def normalize(sig, peak=0.89):
    m = max(1e-6, max(abs(x) for x in sig))
    return [x * peak / m for x in sig]


def fade_out(sig, sec=0.01):
    n = n_samples(sec)
    out = sig[:]
    for i in range(min(n, len(out))):
        out[-1 - i] *= i / n
    return out


def write(name, sig, peak=0.89, norm=True):
    os.makedirs(OUT, exist_ok=True)
    if norm:
        sig = normalize(sig, peak)
    sig = fade_out(sig, 0.004)
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1.0, min(1.0, x)) * 32767)) for x in sig))
    print("AUDIO %-24s %5.2fs" % (name, len(sig) / SR))


def note(semis_from_a4):
    return 440.0 * 2 ** (semis_from_a4 / 12.0)


# ------------------------------------------------------------------ weapons / combat
def sfx():
    # blaster: bright zap with a pitch dive, a noise crack and a little body
    zap = osc(1700, 0.16, "square", freq_end=260, curve=0.45)
    zap = lowpass(zap, 5200, 1400)
    crack = highpass(noise(0.05), 2500)
    body = osc(180, 0.12, "sine", freq_end=90)
    write("sfx_blaster_shot", mix(decay(zap, 0.09), decay(crack, 0.02), decay(body, 0.06), gains=[0.8, 0.45, 0.5]))

    write("sfx_blaster_hit", mix(decay(highpass(noise(0.1), 1500), 0.03), decay(osc(950, 0.1, "tri", freq_end=240), 0.05),
                                 gains=[0.6, 0.7]))
    hiss = decay(highpass(noise(0.9), 3000), 0.45)
    fall = env(osc(1200, 0.5, "square", freq_end=180, curve=0.6), a=0.005, d=0.5)
    write("sfx_blaster_overheat", mix(hiss, lowpass(fall, 2500), gains=[0.55, 0.5]))
    write("sfx_blaster_ready", mix(decay(osc(880, 0.08, "tri"), 0.05), offset(decay(osc(1320, 0.1, "tri"), 0.07), 0.07)))
    write("sfx_weapon_switch", mix(decay(highpass(noise(0.05), 2000), 0.015), offset(decay(osc(600, 0.08, "square", freq_end=900), 0.03), 0.02),
                                   gains=[0.7, 0.35]))

    # baton swing: band-passed whoosh, each combo step a bit heavier
    for k, (lo, hi, ln) in enumerate([(700, 3200, 0.17), (500, 2600, 0.18), (300, 2200, 0.26)]):
        w = env(noise(ln), a=ln * 0.35, d=ln * 0.65, power=1.5)
        write("sfx_swing_%d" % k, lowpass(highpass(w, lo), hi, hi * 0.4))

    thump = decay(osc(150, 0.16, "sine", freq_end=55), 0.08)
    click = decay(lowpass(noise(0.03), 4000), 0.01)
    write("sfx_hit", mix(thump, click, drive(decay(osc(90, 0.1, "square", freq_end=50), 0.04), 1.5), gains=[1.0, 0.6, 0.25]))
    metal = mix(*[decay(osc(f, 0.45, "sine"), 0.18 + 0.05 * k) for k, f in enumerate([523, 1187, 1795, 2460, 3120])],
                gains=[0.7, 0.5, 0.4, 0.3, 0.2])
    write("sfx_hit_armoured", mix(metal, click, gains=[1.0, 0.6]))
    chime = mix(*[decay(osc(f, 0.8, "sine", freq_end=f * 1.03), 0.35) for f in (880, 1320, 1760, 2640)], gains=[1, 0.7, 0.5, 0.3])
    write("sfx_counter", mix(chime, thump, decay(highpass(noise(0.2), 4000), 0.08), gains=[1.0, 0.7, 0.4]))
    write("sfx_guard", mix(decay(osc(320, 0.2, "tri", freq_end=260), 0.08), decay(bandpass(noise(0.2), 600, 2500), 0.06),
                           gains=[0.6, 0.5]))
    write("sfx_block", mix(metal[:n_samples(0.3)], thump, gains=[0.5, 0.8]))

    # player
    grunt = lowpass(drive(osc(190, 0.22, "saw", freq_end=105, vib=0.03, vib_rate=30), 2.5), 1400)
    write("sfx_hurt", mix(decay(grunt, 0.12), thump, gains=[0.7, 0.8]))
    write("sfx_death", mix(env(lowpass(osc(300, 1.4, "saw", freq_end=40, curve=0.7), 1500, 300), a=0.01, d=1.4),
                           decay(lowpass(noise(1.4), 700), 0.6), gains=[0.7, 0.5]))
    for k in range(3):
        step = decay(lowpass(noise(0.07), 900 + k * 250), 0.025)
        write("sfx_step_%d" % k, mix(step, decay(osc(85 + k * 10, 0.06, "sine"), 0.03), gains=[1.0, 0.5]), peak=0.6)
    write("sfx_jump", mix(env(bandpass(noise(0.18), 400, 2000), a=0.02, d=0.16), decay(osc(220, 0.15, "sine", freq_end=420), 0.07),
                          gains=[0.7, 0.3]), peak=0.6)
    write("sfx_land", mix(decay(lowpass(noise(0.15), 700), 0.05), decay(osc(110, 0.15, "sine", freq_end=50), 0.06)), peak=0.75)
    write("sfx_climb", mix(env(bandpass(noise(0.35), 300, 1800), a=0.05, d=0.3), offset(decay(lowpass(noise(0.1), 900), 0.04), 0.25),
                           gains=[0.7, 0.8]), peak=0.6)

    # enemies
    write("sfx_enemy_shot", mix(decay(lowpass(osc(760, 0.18, "square", freq_end=380), 3000), 0.09),
                                decay(highpass(noise(0.05), 3000), 0.02), gains=[0.8, 0.3]))
    boom = mix(decay(lowpass(noise(0.8), 1200, 200), 0.3), decay(osc(90, 0.6, "sine", freq_end=35), 0.25), gains=[0.8, 1.0])
    write("sfx_drone_death", mix(boom, decay(osc(1400, 0.3, "square", freq_end=200), 0.1), gains=[1.0, 0.15]))
    growl = lowpass(drive(osc(150, 0.7, "saw", freq_end=70, vib=0.08, vib_rate=23), 3.0), 1100)
    write("sfx_creature_death", mix(env(growl, a=0.02, d=0.7, power=1.4), decay(lowpass(noise(0.6), 900), 0.25), gains=[0.8, 0.5]))
    snarl = lowpass(drive(mix(osc(110, 0.6, "saw", vib=0.12, vib_rate=31), noise(0.6, 0.4)), 3.0), 1500)
    write("sfx_creature_growl", env(snarl, a=0.12, d=0.48, power=1.2))
    write("sfx_creature_bite", mix(decay(bandpass(noise(0.15), 800, 3500), 0.04), decay(osc(220, 0.12, "saw", freq_end=90), 0.05),
                                   gains=[0.8, 0.5]))
    write("sfx_elite_dash", lowpass(env(noise(0.35), a=0.04, d=0.31, power=1.5), 6000, 900))
    write("sfx_alert", mix(decay(osc(1046, 0.12, "square"), 0.06), offset(decay(osc(1568, 0.16, "square"), 0.08), 0.1)), peak=0.55)
    rumble = lowpass(noise(1.6), 300, 90)
    write("sfx_slam", mix(decay(osc(70, 1.0, "sine", freq_end=28), 0.4), decay(rumble, 0.5), decay(highpass(noise(0.1), 1500), 0.03),
                          gains=[1.0, 0.9, 0.5]))
    write("sfx_explosion", mix(decay(lowpass(noise(2.0), 2000, 150), 0.7), decay(osc(60, 1.4, "sine", freq_end=25), 0.5),
                               decay(highpass(noise(0.15), 2000), 0.05), gains=[1.0, 0.9, 0.5]))

    # abilities
    shimmer = mix(*[env(osc(f, 0.7, "sine", freq_end=f * 1.5, curve=0.6), a=0.25, d=0.45) for f in (523, 659, 784, 1047)])
    whoosh = lowpass(env(noise(0.7), a=0.35, d=0.35, power=1.5), 800, 6000)
    write("sfx_shift", mix(shimmer, whoosh, decay(osc(80, 0.7, "sine", freq_end=160), 0.3), gains=[0.6, 0.8, 0.5]))
    write("sfx_burst", mix(decay(osc(55, 1.1, "sine", freq_end=30), 0.45), decay(lowpass(noise(1.1), 3000, 200), 0.35),
                           decay(mix(*[osc(f, 1.1, "sine") for f in (659, 988, 1319)]), 0.4), gains=[1.0, 0.7, 0.35]))
    buzz = mix(osc(120, 0.6, "saw"), osc(121.5, 0.6, "saw"))
    write("sfx_chain", mix(decay(lowpass(buzz, 2400), 0.25), decay(highpass(noise(0.6), 2500), 0.12),
                           decay(osc(1800, 0.3, "square", freq_end=300), 0.1), gains=[0.7, 0.6, 0.25]))
    swell = env(mix(*[osc(f, 0.6, "sine") for f in (784, 1175, 1568)]), a=0.5, d=0.1, power=2)
    write("sfx_echo", mix(swell, env(highpass(noise(0.6), 3000), a=0.5, d=0.1, power=2), gains=[0.8, 0.3]))
    write("sfx_recall", mix(lowpass(env(noise(0.45), a=0.02, d=0.43), 7000, 600),
                            decay(mix(*[osc(f, 0.6, "sine", freq_end=f * 0.6) for f in (1568, 1175, 784)]), 0.25), gains=[0.6, 0.8]))
    crack = mix(*[offset(decay(highpass(noise(0.08), 1200), 0.02), t) for t in (0.0, 0.18, 0.31, 0.5)])
    write("sfx_collapse", mix(decay(lowpass(noise(2.2), 500, 120), 0.9), crack, decay(osc(55, 2.0, "sine", freq_end=30), 0.8),
                              gains=[1.0, 0.6, 0.6]))
    write("sfx_structure", mix(decay(lowpass(noise(0.5), 600), 0.2), decay(osc(140, 0.5, "tri", freq_end=110), 0.2),
                               decay(highpass(noise(0.1), 2000), 0.03), gains=[0.8, 0.5, 0.5]))
    write("sfx_crystal_break", mix(*[offset(decay(osc(f, 0.6, "sine"), 0.15), k * 0.03)
                                     for k, f in enumerate([1760, 2349, 2794, 3520, 2093])] +
                                   [decay(highpass(noise(0.3), 3000), 0.08)]))

    # pickups / world
    arp = mix(*[offset(decay(osc(note(s), 0.18, "tri"), 0.08), k * 0.05) for k, s in enumerate([3, 7, 10, 15])])
    write("sfx_pickup_energy", arp, peak=0.7)
    write("sfx_pickup_health", mix(decay(osc(note(-2), 0.4, "sine"), 0.18), offset(decay(osc(note(5), 0.45, "sine"), 0.22), 0.09)),
          peak=0.7)
    write("sfx_checkpoint", mix(*[offset(decay(osc(note(s), 0.6, "sine"), 0.3), k * 0.1) for k, s in enumerate([0, 4, 7, 12])]),
          peak=0.7)
    write("sfx_gate_open", mix(env(lowpass(mix(osc(70, 1.0, "saw"), osc(70.8, 1.0, "saw")), 500), a=0.05, d=0.95),
                               env(highpass(noise(1.0), 2500), a=0.3, d=0.7), decay(osc(900, 0.2, "square", freq_end=1300), 0.08),
                               gains=[0.8, 0.4, 0.2]))
    write("sfx_console", mix(decay(osc(note(7), 0.1, "square"), 0.05), offset(decay(osc(note(14), 0.12, "square"), 0.06), 0.08),
                             offset(decay(osc(note(19), 0.2, "square"), 0.1), 0.16)), peak=0.5)
    write("sfx_interact", mix(decay(osc(660, 0.08, "tri"), 0.04), offset(decay(osc(990, 0.1, "tri"), 0.05), 0.04)), peak=0.55)

    # UI
    write("sfx_ui_click", decay(osc(1200, 0.05, "tri", freq_end=900), 0.02), peak=0.45)
    write("sfx_ui_open", mix(decay(osc(note(3), 0.1, "tri"), 0.05), offset(decay(osc(note(10), 0.14, "tri"), 0.07), 0.06)), peak=0.5)
    write("sfx_ui_close", mix(decay(osc(note(10), 0.1, "tri"), 0.05), offset(decay(osc(note(3), 0.14, "tri"), 0.07), 0.06)), peak=0.5)
    write("sfx_toast", decay(osc(note(12), 0.15, "sine"), 0.07), peak=0.4)
    write("sfx_dialogue", decay(osc(note(5), 0.06, "tri"), 0.025), peak=0.3)
    write("sfx_objective", mix(*[offset(decay(osc(note(s), 0.5, "tri"), 0.2), k * 0.08) for k, s in enumerate([0, 7, 12])]), peak=0.6)
    write("sfx_lose", mix(*[offset(env(osc(note(s), 0.6, "saw"), a=0.01, d=0.6), k * 0.25) for k, s in enumerate([0, -3, -7])]),
          peak=0.6)
    write("sfx_win", mix(*[offset(decay(osc(note(s), 1.2, "tri"), 0.6), k * 0.12) for k, s in enumerate([0, 4, 7, 12, 16])]),
          peak=0.6)


# ------------------------------------------------------------------ music (seamless loops)
def loop_render(length, fn, tail=4.0):
    """Render length+tail seconds, then fold the tail back over the start so the loop point is seamless."""
    sig = fn(length + tail)
    n = n_samples(length)
    out = sig[:n]
    for i in range(n, len(sig)):
        out[i - n] += sig[i]
    return out


def pad_voice(freq, sec, bright=1500.0, detune=0.006):
    s = mix(osc(freq, sec, "saw"), osc(freq * (1 + detune), sec, "saw"), osc(freq * (1 - detune), sec, "saw"),
            osc(freq / 2, sec, "sine"), gains=[0.33, 0.33, 0.33, 0.5])
    return lowpass(s, bright)


def place(dst, src, at):
    i0 = n_samples(at)
    for i, v in enumerate(src):
        if i0 + i < len(dst):
            dst[i0 + i] += v


def music_pad(name, chords, sec_per_chord, bright, pluck_scale, pluck_shape, seed):
    r = random.Random(seed)
    total = sec_per_chord * len(chords)

    def render(length):
        out = [0.0] * n_samples(length)
        for k in range(int(length / sec_per_chord) + 1):
            ch = chords[k % len(chords)]
            t0 = k * sec_per_chord
            for s in ch:
                v = pad_voice(note(s - 12), sec_per_chord + 2.5, bright)
                v = env(v, a=1.6, d=sec_per_chord + 0.9, power=1.0)
                place(out, gain(v, 0.16), t0)
            # gentle melodic plucks over the chord
            for j in range(4):
                if r.random() < 0.75:
                    s = r.choice(pluck_scale) + r.choice([0, 12])
                    p = decay(osc(note(s), 1.6, pluck_shape), 0.6)
                    place(out, gain(p, 0.22), t0 + j * sec_per_chord / 4 + r.uniform(0, 0.15))
        return out

    sig = loop_render(total, render, tail=4.0)
    sig = delay(sig, 0.375, feedback=0.4, wet=0.3)[:len(sig)]
    write(name, sig, peak=0.55)


def music_combat(name):
    bpm = 124
    beat = 60.0 / bpm
    bars = 4
    length = beat * 4 * bars
    kick = mix(decay(osc(130, 0.35, "sine", freq_end=42, curve=0.4), 0.12), decay(lowpass(noise(0.03), 3000), 0.008),
               gains=[1.0, 0.4])
    snare = mix(decay(bandpass(noise(0.25), 900, 6000), 0.07), decay(osc(190, 0.12, "tri", freq_end=150), 0.05), gains=[0.8, 0.5])
    hat = decay(highpass(noise(0.05), 6000), 0.012)
    out = [0.0] * n_samples(length)
    bass_notes = [-36 + 0, -36 + 0, -36 + 3, -36 - 2]          # A1 A1 C2 G1 (A minor)
    for b in range(bars * 4):
        t = b * beat
        place(out, kick, t)
        if b % 4 in (1, 3):
            place(out, snare, t)
        if b % 4 == 3 and (b // 4) % 2 == 1:
            place(out, gain(kick, 0.7), t + beat * 0.5)
        for h in range(2):
            place(out, gain(hat, 0.5 if h else 0.3), t + h * beat / 2)
        bn = bass_notes[(b // 4) % 4]
        bs = lowpass(drive(osc(note(bn), beat * 0.45, "saw"), 1.8), 700)
        place(out, gain(decay(bs, beat * 0.3), 0.5), t)
        place(out, gain(decay(bs, beat * 0.3), 0.35), t + beat * 0.5)
    write(name, out, peak=0.6)


def music():
    # Nova: cool, clinical A minor (Am - Fmaj7 - C - G), glassy triangle plucks
    music_pad("music_nova", [[0, 3, 7], [-4, 0, 3, 7], [3, 7, 10], [-2, 2, 5]], 6.0, 1300,
              [12, 15, 19, 22, 24], "tri", 11)
    # Veyra: warm D major-ish (Dmaj7 - Bm7 - Gmaj7 - A), soft sine "flute" plucks
    music_pad("music_veyra", [[-7, -3, 0, 4], [-10, -7, -3, 0], [-14, -10, -7, -3], [-12, -8, -5, 0]], 6.0, 1100,
              [5, 7, 9, 12, 14, 17], "sine", 23)
    music_combat("music_combat")


if __name__ == "__main__":
    sfx()
    music()
    print("AUDIO DONE")
