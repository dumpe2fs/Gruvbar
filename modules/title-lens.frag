#version 440
// Rebuild: /usr/lib/qt6/bin/qsb --qt6 -o modules/title-lens.frag.qsb modules/title-lens.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform Parameters {
    mat4 qt_Matrix;
    float qt_Opacity;
    float maxRadius;
    float glowStrength;
    vec2 fieldSize;
    vec2 padding;
    vec4 plainColor;
    vec4 geo0;
    vec4 geo1;
    vec4 geo2;
    vec4 geo3;
} params;

layout(binding = 1) uniform sampler2D tex0;
layout(binding = 2) uniform sampler2D tex1;
layout(binding = 3) uniform sampler2D tex2;
layout(binding = 4) uniform sampler2D tex3;

const int DIR_COUNT = 11;
const int RADIAL_STEPS = 7;

const vec2 DIRS[DIR_COUNT] = vec2[DIR_COUNT](
    vec2( 0.98200424,  0.18885889),
    vec2( 0.72401071,  0.68978873),
    vec2( 0.23615472,  0.97171547),
    vec2(-0.32663067,  0.94515205),
    vec2(-0.78580076,  0.61848134),
    vec2(-0.99543416,  0.09545066),
    vec2(-0.88919752, -0.45752352),
    vec2(-0.50034743, -0.86582472),
    vec2( 0.04718588, -0.99888613),
    vec2( 0.57979948, -0.81475920),
    vec2( 0.92825551, -0.37194357)
);

vec4 sampleSlot(sampler2D tex, vec4 geo, vec2 p, vec2 size, vec2 uvBase, vec2 invField)
{
    float spread = geo.x;
    float slotAlpha = geo.y;
    if (slotAlpha <= 0.0005)
        return vec4(0.0);

    // Smaller radius near span center so the middle focuses before the ends.
    float dist = clamp(abs(p.x - geo.z) / max(18.0, geo.w), 0.0, 1.30);
    float dist2 = dist * dist;
    float localSpread = spread <= 0.0 ? 0.0 : pow(spread, mix(1.22, 0.78, clamp(dist2, 0.0, 1.0)));
    float rx = localSpread * mix(0.62, 1.08, clamp(dist2, 0.0, 1.15)) * params.maxRadius;
    const float maxRy = 6.6;
    float ry = rx / sqrt(1.0 + (rx * rx) / (maxRy * maxRy));

    vec2 radii = vec2(rx, ry) * invField;
    const float invSteps = 1.0 / float(RADIAL_STEPS);
    float sum = 0.0;
    for (int d = 0; d < DIR_COUNT; ++d) {
        vec2 dir = DIRS[d] * radii;
        for (int s = 1; s <= RADIAL_STEPS; ++s)
            sum += texture(tex, uvBase + dir * (float(s) * invSteps)).a;
    }
    float avg = sum / float(DIR_COUNT * RADIAL_STEPS);

    // Fade fanned copies before strip bounds so no hard cut line forms.
    float edgeMix = clamp(rx / 1.6, 0.0, 1.0);
    float vEdge = smoothstep(0.8, 6.0, min(p.y, size.y - p.y));
    float hEdge = smoothstep(0.5, 8.0, min(p.x, size.x - p.x));
    avg *= mix(1.0, vEdge * hEdge, edgeMix);

    // Compensate thin stroke dispersion so fanned glyphs stay legible.
    float dispersionGain = 1.0 + 1.75 * smoothstep(0.0, 9.0, rx);
    float density = clamp(avg * dispersionGain, 0.0, 1.0);

    vec3 plainRgb = params.plainColor.rgb;
    float spreadMask = smoothstep(0.0, 2.2, rx) * smoothstep(0.0, 0.22, spread);
    float overlap = smoothstep(0.07, 0.34, avg) * spreadMask;
    float glow = params.glowStrength * overlap;
    vec3 warmHighlight = mix(vec3(1.0, 0.96, 0.88), plainRgb, 0.42);
    vec3 rgb = mix(plainRgb, warmHighlight, 0.36 * glow);
    float alpha = clamp(density * slotAlpha * (1.0 + 0.32 * glow), 0.0, 1.0);

    return vec4(rgb * alpha, alpha);
}

void main()
{
    vec2 size = params.fieldSize - 2.0 * params.padding;
    vec2 p = qt_TexCoord0 * size;
    vec2 invField = 1.0 / params.fieldSize;
    vec2 uvBase = (p + params.padding) * invField;

    vec4 c0 = sampleSlot(tex0, params.geo0, p, size, uvBase, invField);
    vec4 c1 = sampleSlot(tex1, params.geo1, p, size, uvBase, invField);
    vec4 c2 = sampleSlot(tex2, params.geo2, p, size, uvBase, invField);
    vec4 c3 = sampleSlot(tex3, params.geo3, p, size, uvBase, invField);

    float outAlpha = 1.0 - (1.0 - c0.a) * (1.0 - c1.a) * (1.0 - c2.a) * (1.0 - c3.a);
    float sumAlpha = c0.a + c1.a + c2.a + c3.a;
    vec3 sumRgb = c0.rgb + c1.rgb + c2.rgb + c3.rgb;
    vec3 blendedRgb = sumRgb * (outAlpha / max(0.0001, sumAlpha));
    vec3 finalRgb = min(vec3(1.0), mix(blendedRgb, sumRgb, 0.32 * params.glowStrength));

    fragColor = vec4(finalRgb, outAlpha) * params.qt_Opacity;
}
