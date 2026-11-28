#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform float uBreathPhase;
uniform float uCoherence;
uniform float uPulseRipple;

out vec4 fragColor;

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + vec2(1.0, 0.0));
    float c = hash21(i + vec2(0.0, 1.0));
    float d = hash21(i + vec2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
    float v = 0.0;
    float a = 0.5;
    mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);
    for (int i = 0; i < 4; i++) {
        v += a * noise(p);
        p = rot * p * 2.02;
        a *= 0.5;
    }
    return v;
}

void main() {
    vec2 res = max(uSize, vec2(1.0));
    vec2 uv = (FlutterFragCoord().xy - 0.5 * res) / min(res.x, res.y);
    float dist = length(uv);
    float angle = atan(uv.y, uv.x);

    // Breathing orb radius oscillates smoothly from 0.21 to 0.37
    float baseRadius = mix(0.21, 0.37, clamp(uBreathPhase, 0.0, 1.0));

    // Organic harmonic surface displacement driven by time and pulse ripple
    float wave = sin(angle * 4.0 + uTime * 1.4) * 0.008
               + cos(angle * 7.0 - uTime * 0.9) * 0.005
               + uPulseRipple * 0.018 * sin(angle * 2.0 + uTime * 6.0);

    float n = fbm(uv * 3.8 + vec2(uTime * 0.22, -uTime * 0.17));
    float deformedDist = dist - wave - (n - 0.5) * 0.032;

    // Color palette transitions from amber/violet (low coherence) to mint/cyan (high coherence)
    vec3 lowPrimary = vec3(1.0, 0.69, 0.12);   // Amber
    vec3 lowAccent  = vec3(0.48, 0.38, 1.0);   // Indigo-violet
    vec3 highPrimary = vec3(0.0, 0.96, 0.63);  // Phosphor Mint
    vec3 highAccent  = vec3(0.0, 0.85, 0.96);  // Telemetry Cyan

    float coh = clamp(uCoherence, 0.0, 1.0);
    vec3 primary = mix(lowPrimary, highPrimary, coh);
    vec3 accent  = mix(lowAccent, highAccent, coh);

    // Core body + internal plasma filaments
    float coreMask = smoothstep(baseRadius + 0.012, baseRadius - 0.025, deformedDist);
    float filament = smoothstep(0.25, 0.78, fbm(uv * 6.0 + vec2(sin(uTime * 0.4), cos(uTime * 0.3))));
    vec3 coreColor = mix(accent * 0.45, primary * 1.15, filament);

    // Crisp luminous rim
    float rim = exp(-abs(deformedDist - baseRadius) * 42.0);
    coreColor += mix(accent, primary, 0.65) * rim * 1.35;

    // Outer bioluminescent corona
    float corona = exp(-max(deformedDist - baseRadius, 0.0) * 8.5) * 0.58;

    // Heartbeat shockwave ring expanding outward
    float rippleRadius = baseRadius + (1.0 - clamp(uPulseRipple, 0.0, 1.0)) * 0.18;
    float rippleRing = exp(-abs(dist - rippleRadius) * 65.0) * clamp(uPulseRipple, 0.0, 1.0) * 0.85;

    // Background subtle obsidian gradient
    vec3 bg = vec3(0.024, 0.035, 0.059);
    vec3 col = bg;
    col = mix(col, coreColor, coreMask);
    col += mix(accent, primary, 0.5) * corona * (1.0 - coreMask * 0.5);
    col += primary * rippleRing;

    // Subtle radial vignette
    float alpha = 1.0;
    fragColor = vec4(clamp(col, 0.0, 1.0), alpha);
}
