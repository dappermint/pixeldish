// A light echo. The dust stays put. Each sheet sees the same stellar flash
// delayed by the extra distance from the star to the dust and on to us.
template <typename T> static inline T bell(T x) { return exp(-x * x); }
static inline float cloud(float2 p) { return 2.4 * (fbm5(p) - 0.484375); }

// Three reflected pulses and the direct flash. Width stays in seconds when
// the period changes, so a broad flash can overlap the next one.
static float4 echoPulse(float4 phase, float scale) {
    float4 past = phase * scale, next = past - scale;
    float4 core = bell(past / 0.086) + bell(next / 0.039);
    float4 tail = bell(past / 0.222) + bell(next / 0.089);
    if (scale < 0.7) {
        core += bell((past + scale) / 0.086);
        tail += bell((past + scale) / 0.222) + bell((past + 2.0 * scale) / 0.222)
              + bell((past + 3.0 * scale) / 0.222) + bell((next - scale) / 0.089);
    }
    return 0.64 * core + 0.36 * tail;
}

static float2 echoPosition(float2 pos, constant Uniforms &u) {
    return (pos - u.view.xy * float2(0.378, 0.537)) / (u.view.y * max(u.view.z, 0.01));
}

static float2 echoWarp(float2 uv, float warp, float a, float b) {
    return uv + (0.4 + 1.2 * warp) * float2(0.115 * a + 0.04 * b, 0.133 * b - 0.058 * a);
}

constant float2x2 echoBasis(0.889, 0.458, -0.458, 0.889);

// The four large dust fields cost twenty octaves of noise. Round once on both paths
// to keep a held preview, the wallpaper and a one-off export in agreement.
static half4 echoDust(float2 uv, float2 g, float warp) {
    float a = cloud(g + uv * float2(2.75, 3.9) + float2(-2.5, 5.5));
    float b = cloud(g + uv * float2(3.4, 3.0) + float2(6.5, 9.2));
    float2 q = echoWarp(uv, warp, a, b);
    float billow = cloud(g + q * float2(5.0, 10.0) + float2(3.6, 5.3));
    float smoke = cloud(g + q * float2(10.0, 21.0) + billow * float2(0.45, -0.25) + float2(9.1, -7.0));
    return half4(a, b, billow, smoke);
}

kernel void echoClouds(constant Uniforms &u [[buffer(0)]], texture2d<half, access::write> clouds [[texture(0)]],
                       uint2 gid [[thread_position_in_grid]]) {
    float2 uv = echoBasis * echoPosition(float2(gid) + 0.5, u);
    clouds.write(echoDust(uv, seedPan(u.misc.x), u.tune.x), gid);
}

static float echoField(float2 pos, constant Uniforms &u, texture2d<half> clouds) {
    float4 knobs = u.shp[0];
    float2 p = echoPosition(pos, u);
    float r2 = dot(p, p), r = sqrt(r2);
    float2 g = seedPan(u.misc.x);
    float2 uv = echoBasis * p;
    float4 layers = float4(is_null_texture(clouds) ? echoDust(uv, g, u.tune.x) : clouds.read(uint2(pos)));
    float a = layers.x, b = layers.y, billow = layers.z, smoke = layers.w;
    float2 q = echoWarp(uv, u.tune.x, a, b);
    float fine = (vnoise(g + p * 231.1) - 0.5) * 0.12;
    float gap = 1.0 - 0.985 * bell((r + 0.034 * billow) / 0.154);
    float falloff = (1.0 - 0.925 * bell(r / 0.091)) / (1.0 + 0.88 * r2);

    // A torn foreground bank, folded shells behind the star and a thin veil.
    float bank = q.y + 0.07 * sin(6.0 * q.x) - 0.06 - 0.106 * billow - 0.039 * smoke;
    float ridge = bank + 0.04 * sin(10.0 * q.x + 9.0 * q.y);
    float wash = bell(bank / 0.268) * (0.52 + 0.46 * billow + 0.23 * smoke) + 0.32 * bell((q.y + 0.34) / 0.14);
    float lace = ridge + 0.009 * smoke;
    float torn = 0.88 * bell(ridge / 0.079) + 0.43 * bell((ridge - 0.097) / 0.034) + 0.3 * bell((ridge + 0.14) / 0.036)
               + 0.55 * bell((lace + 0.052) / 0.011) + 0.4 * bell((lace - 0.074) / 0.008) + 0.23 * bell((lace + 0.125) / 0.006);
    float knots = saturate(0.54 + 0.83 * billow + 0.63 * smoke + fine);
    float front = max(0.0, 0.32 * wash + (0.35 * wash + 1.2 * torn) * knots) * gap * falloff;

    float shell = r + 0.16 * a + 0.04 * smoke;
    float wall = 0.7 * bell((shell - 0.314) / 0.102) + 0.46 * bell((shell - 0.532) / 0.068) + 0.47 * bell((shell - 0.746) / 0.052);
    float fibers = cloud(g + float2(q.x * 16.0 + 73.0, shell * 32.0 + 8.0));
    float streaks = saturate(0.4 - 0.63 * b + 0.65 * fibers + 0.19 * smoke + fine);
    float fold = shell + 0.018 * fibers;
    float lip = 0.65 * bell((fold - 0.279) / 0.012) + 0.43 * bell((fold - 0.483) / 0.009) + 0.34 * bell((fold - 0.777) / 0.009);
    float back = (wall * (0.18 + 1.15 * streaks) + lip * (0.43 + streaks)) * gap * falloff;
    float veil = falloff * bell((q.y + 0.115 + 0.07 * sin(8.0 * q.x) + 0.11 * billow) / 0.09)
               * (0.28 + 0.81 * saturate(0.43 + 0.83 * smoke));
    float sky = saturate(1.12 - 0.41 * (p.x - 0.18) * (p.x - 0.18) - 0.96 * p.y * p.y);
    float base = 0.0015 + 0.137 * front + 0.107 * back + 0.065 * veil
               + 0.045 * max(0.0, billow + 0.1) * wash + 0.015 * streaks * gap;
    float4 dust = sky * float4(1.16 * front, 1.23 * back, 0.62 * veil, base);
    // Dense knots saturate before the surrounding filaments.
    float4 opacity = dust * float4(3.0, 3.0, 3.0, 12.0);
    dust *= knobs.w * (1.0 + opacity) / (1.0 + knobs.w * opacity);

    // Positive z points toward the observer. At the default speed, light
    // crosses 0.536 screen heights in 30 seconds.
    float3 z = knobs.z * float3(0.165 - 0.057 * uv.x + 0.074 * b + 0.025 * billow,
                                -0.142 + 0.062 * uv.y + 0.085 * a + 0.012 * smoke,
                                0.03 + 0.11 * uv.y - 0.051 * billow);
    float3 delay = (sqrt(r2 + z * z) - z) * (30.0 / (0.536 * knobs.x));
    float clock = fract(u.misc.z / (0.35 * knobs.x));
    float4 pulse = echoPulse(fract(clock - float4(delay, 0.0)), knobs.x / (30.0 * knobs.y));
    float light = dust.w + dot(dust.xyz, pulse.xyz);

    float2 rays = float2x2(0.814, -0.581, 0.581, 0.814) * p;
    float spike = (bell(rays.x / 0.00145) + bell(rays.y / 0.00145)) * exp(-r * 22.5);
    float star = 1.1 * bell(r / 0.009) + 0.39 * bell(r / 0.019) + 0.43 * exp(-r * 26.5) + 0.13 * bell(r / 0.11) + 1.02 * spike;
    float2 cell = p * 23.0 + g, id = floor(cell);
    float2 d = fract(cell) - 0.1 - 0.8 * float2(hash21(id), hash21(id + 7.3));
    float hot = pow(hash21(id + 1.9), 6.0);
    float size = 0.018 + 0.024 * hash21(id + 3.1) + 0.024 * hot;
    float stars = (0.12 + 0.2 * hash21(id + 2.7) + 0.83 * hot) * (1.0 - saturate(sky * base * 1.6))
                * (exp(-dot(d, d) / (size * size)) + 0.136 * hot * exp(-dot(d, d) * 72.0));
    return saturate(stars + star * (0.79 + 1.18 * pulse.w) + light / (0.874 + 0.46 * light));
}
