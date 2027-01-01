// Static HF+BCS number densities from Shchechilin et al., doi:10.5281/zenodo.23049809.
// Each file holds the positive octant. Mesh points are half a cell from the
// reflection planes, so mirrored sampling reconstructs the periodic supercell.
static inline float2 crustSample(texture3d<float> volume, float3 uvw) {
    constexpr sampler smp(coord::normalized, address::mirrored_repeat, filter::linear);
    return volume.sample(smp, uvw, level(0)).rg * float2(0.125, 0.015625);
}

static inline float crustDensity(texture3d<float> volume, float3 uvw, float3 transfer) {
    return dot(crustSample(volume, uvw), transfer.xy) + transfer.z;
}

static inline float3 crustCell(texture3d<float> volume) {
    return 1.0 / float3(volume.get_width(), volume.get_height(), volume.get_depth());
}

static float crustField(float2 pos, constant Uniforms &u, texture3d<float> volume) {
    float4 controls = u.shp[0], grid = u.shp[1];
    float3 cell = crustCell(volume);
    float3 perFm = grid.w * cell;

    // Orthographic section. Tilt from the z axis towards the selected azimuth.
    float tilt = controls.y * (M_PI_F / 180.0), az = controls.z * (M_PI_F / 180.0);
    float2 axis = float2(cos(az), sin(az));
    float3 ray = float3(axis * sin(tilt), cos(tilt));
    float2 xy = (pos - 0.5 * u.view.xy) * (100.0 / (u.view.y * u.view.z));
    float3 turn = float3((cos(tilt) - 1.0) * axis, -sin(tilt));
    float3 plane = float3(xy, 0.0) + dot(xy, axis) * turn;
    // Translate in the grid frame so changing the angles pivots around the
    // current centre, even when the wallpaper has been running for hours.
    float3 start = 2.0 * fract((u.misc.x + 0.17) * float3(0.618034, 0.414214, 0.732051));
    float3 scan = 2.0 * fract(0.5 * u.misc.z * float3(3.1, 1.3, 1.625) * perFm);
    float3 origin = start + scan + plane * perFm;

    float cut = crustDensity(volume, origin, grid.xyz);
    float mean = controls.x, depth = controls.w;
    if (depth <= 0.0) return cut;

    // Expose the first surface at the sample mean behind the section. The
    // colour on the cut itself records density. The rest is relief lighting.
    float core = (cut - mean) / (1.0 - mean);
    float front = 0.30 + 0.68 * core + 0.50 * (1.0 - smoothstep(0.0, 0.085, core));
    float shade = front;
    if (cut < mean) {
        float prev = cut, distance = 0.0;
        float3 step = ray * perFm;
        float dt = 1.0 / grid.w;
        float haze = cut;
        shade = 0.0;
        while (distance < depth) {
            float next = min(distance + dt, depth);
            float value = crustDensity(volume, origin + next * step, grid.xyz);
            if (value >= mean) {
                float hit = mix(distance, next, (mean - prev) / (value - prev));
                float3 p = origin + step * hit;
                float3 grad;
                for (int i = 0; i < 3; ++i) {
                    float3 d = 0.0;
                    d[i] = cell[i];
                    grad[i] = crustDensity(volume, p + d, grid.xyz) - crustDensity(volume, p - d, grid.xyz);
                }
                float3 n = -grad * rsqrt(max(dot(grad, grad), 1e-10));
                float2 lamp = float2(-0.55, -0.82);
                float3 lateral = float3(lamp, 0.0) + dot(lamp, axis) * turn;
                float3 light = normalize(lateral - 0.55 * ray);
                float rim = pow(1.0 - saturate(-dot(n, ray)), 3.0);
                float spec = pow(saturate(dot(n, normalize(light - ray))), 16.0);
                float diffuse = 0.10 + 0.52 * saturate(dot(n, light)) + 0.38 * rim + 0.28 * spec;
                float fade = 1.0 - smoothstep(max(0.0, depth - 3.0), depth, hit);
                shade = diffuse * exp(-hit / 19.0) * fade;
                break;
            }
            haze = max(haze, value * exp(-next / 14.0));
            distance = next;
            prev = value;
        }
        shade += 0.065 * haze / mean;
    }
    return mix(cut, shade, smoothstep(0.0, 4.0, depth));
}

// Selftest probes the same Metal sampler at signed, zero-based voxel indices.
kernel void crustProbe(texture3d<float> volume [[texture(0)]], device const float4 *points [[buffer(0)]],
                       device float2 *out [[buffer(1)]], uint i [[thread_position_in_grid]]) {
    out[i] = crustSample(volume, (points[i].xyz + 0.5) * crustCell(volume));
}
