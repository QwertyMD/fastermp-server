"use strict";
// Every sound is made here, so there is nothing for players to download.
const Sound = (() => {
  let ctx, out;
  const loops = {};
  const ready = () => {
    if (!ctx) {
      ctx = new (window.AudioContext || window.webkitAudioContext)();
      out = ctx.createGain();
      out.gain.value = 0.35;
      out.connect(ctx.destination);
    }
    return ctx;
  };
  function tone(freq, at, long, loud, type = "sine", to = freq) {
    const c = ready(), osc = c.createOscillator(), gain = c.createGain(), t = c.currentTime + at;
    osc.type = type;
    osc.frequency.setValueAtTime(freq, t);
    osc.frequency.exponentialRampToValueAtTime(to, t + long);
    gain.gain.setValueAtTime(0, t);
    gain.gain.linearRampToValueAtTime(loud, t + 0.006);
    gain.gain.exponentialRampToValueAtTime(0.0001, t + long);
    osc.connect(gain).connect(out);
    osc.start(t);
    osc.stop(t + long + 0.02);
  }
  function hiss(at, long, loud, freq) {
    const c = ready(), size = Math.floor(c.sampleRate * long), buffer = c.createBuffer(1, size, c.sampleRate), data = buffer.getChannelData(0);
    for (let i = 0; i < size; i++) data[i] = (Math.random() * 2 - 1) * (1 - i / size);
    const src = c.createBufferSource(), band = c.createBiquadFilter(), gain = c.createGain();
    src.buffer = buffer; band.type = "bandpass"; band.frequency.value = freq; gain.gain.value = loud;
    src.connect(band).connect(gain).connect(out);
    src.start(c.currentTime + at);
  }
  const once = {
    tick: () => tone(1900, 0, 0.035, 0.12, "triangle"),
    pick: () => { tone(620, 0, 0.09, 0.2, "triangle", 760); },
    good: () => { tone(523, 0, 0.16, 0.2, "triangle"); tone(784, 0.09, 0.28, 0.2, "triangle"); },
    bad: () => { tone(210, 0, 0.22, 0.3, "triangle", 150); },
    warn: () => { tone(440, 0, 0.1, 0.22, "square", 420); tone(440, 0.16, 0.1, 0.22, "square", 420); },
    cash: () => hiss(0, 0.07, 0.35, 3400 + Math.random() * 1200),
    radio: () => { hiss(0, 0.12, 0.7, 1800); tone(1240, 0.12, 0.09, 0.14, "square"); hiss(0.24, 0.3, 0.25, 1500); },
    open: () => { hiss(0, 0.35, 0.6, 260); tone(95, 0, 0.5, 0.6, "sine", 48); },
    stamp: () => { tone(120, 0, 0.35, 0.7, "sine", 42); hiss(0, 0.09, 0.6, 900); },
  };
  const cycles = {
    bell: [240, () => { tone(2350, 0, 0.2, 0.1, "square", 2300); tone(3120, 0, 0.18, 0.05, "square"); }],
    drill: [180, () => { hiss(0, 0.22, 0.4, 2600); tone(118, 0, 0.2, 0.22, "sawtooth", 124); }],
    pulse: [900, () => { tone(62, 0, 0.16, 0.55); tone(56, 0.2, 0.2, 0.4); }],
  };
  return {
    play(name) { try { once[name] && once[name](); } catch (_) { /* no sound device */ } },
    loop(name, on) {
      if (on && !loops[name]) {
        const [every, step] = cycles[name], run = () => { try { step(); } catch (_) { /* no sound device */ } };
        run();
        loops[name] = setInterval(run, every);
      } else if (!on && loops[name]) { clearInterval(loops[name]); delete loops[name]; }
    },
  };
})();
