[Pixeldish](../README.md) / [Development](development.md) / Crust

# What Crust shows

Crust moves a section through a calculation of matter deep inside a neutron
star. The structure stays fixed. The clock moves the section. A bright knot
crossing the screen tells you where the density is high along a rod. Its
speed tells you how fast the camera is moving.

## Physics and limits

The model comes from Shchechilin, Ryssens, Chamel and Goriely,
[Nuclear pasta in neutron stars: 3D quantum simulations at large scale](https://arxiv.org/abs/2612.04765)
(2026 preprint). The competition between short-range nuclear attraction
and long-range electric repulsion favours structures such as rods and
sheets. Their study used semiclassical calculations to choose proton
fractions and spacings, then solved the Hartree–Fock equations with BCS
pairing and the BSkG4 energy density functional on periodic 3D grids.

We use their [released neutron and proton number densities](https://doi.org/10.5281/zenodo.23049809).
This keeps the quantum calculation and its spatial detail affordable on a
desktop. The shapes are model predictions. The choice of functional, box
size, symmetries and initial lattice affects which solution the solver
finds. The data contain static solutions, so they cannot tell us how the
crust forms, moves or responds to heat.

## Which volume is on screen?

Each sample selects an entire calculation. Number density here means
particles per cubic femtometre. One femtometre (fm) is 10⁻¹⁵ m.

| Sample | Mean total density (fm⁻³) | Structure | Neutrons | Protons | Grid spacing (fm) |
| --- | ---: | --- | ---: | ---: | ---: |
| 0 | 0.060 | Body-centred cubic clusters | 46,008 | 1,440 | 1.1762 |
| 1 | 0.065 | Hexagonally arranged rods with knots | 56,672 | 1,792 | 1.2095 |
| 2 | 0.070 | Face-centred cubic clusters | 39,728 | 1,280 | 1.2305 |
| 3 | 0.074 | Slabs | 63,360 | 2,080 | 1.2376 |
| 4 | 0.074 | Alternate solution from a homogeneous start | 61,454 | 1,990 | 1.1875 |

For the first four entries we took the lowest energy per particle among
the archived runs at that mean density. The return of clusters at 0.070
also appears in the paper. The last entry deliberately shows a different
solution at the same mean density as the slabs. Its energy per particle
is higher by 0.424 keV. The compositions and box sizes also differ.
Selecting a new sample switches grids directly. Blending them would
invent intermediate configurations.

## Reading the image

- **Tilt** measures the angle of the section normal from the simulation's
  z axis. **Azimuth** turns it from x towards y. At Zoom 1 the view spans
  100 fm vertically. **Seed** sets the starting position.
- **Depth 0 fm** gives a single section. The shader uses trilinear
  interpolation and scales the chosen density from its volume minimum to
  its volume maximum. The scale stays fixed as the section moves. Use
  Smooth with a greyscale palette, Contrast 1, Grain, Spread and Vignette 0
  and Invert off to inspect the relative density. Each sample and field
  has its own range, so brightness alone cannot compare absolute densities.
- **Positive depth** reveals structure behind the section. The shader
  steps one mesh spacing at a time, interpolates the first crossing of
  the chosen field's volume mean and estimates the normal by central
  differences. It highlights the cut edge and shades the surface. The
  first 4 fm blend in this relief. Grazing features narrower than the
  sampling interval can be missed.
- **Density field** selects the sum of neutron and proton densities, or
  either component alone. The palette, lights, depth fade and dither are
  visual choices. They carry no information about optical emission or
  temperature. **Speed** has no nuclear time calibration.

## Rebuild and check the data

The app ships the converted samples. Building and running it requires
no downloads from Zenodo. To reproduce the conversion, download
[3DPasta_GS_Zenodo.tar](https://zenodo.org/records/23049809/files/3DPasta_GS_Zenodo.tar?download=1)
(517,104,640 bytes) and use Python 3.11 or later from the repository root.

```sh
python3 tools/pack_crust.py /path/to/3DPasta_GS_Zenodo.tar --check
```

The [converter](../tools/pack_crust.py) pins the archive's SHA-256 and
the five source paths. It checks every cell centre in x-fastest order
and integrates each species over the full volume. Omit `--check` to
regenerate the files. See [NOTICE](../NOTICE) for attribution and licence.

Only the positive octant is stored. The first mesh point lies half a
spacing from the origin along each axis. Mirrored texture addressing
reflects the data through each face and repeats after two octants.
For grid spacing Δ, a species with density ρ has particle count
8 Δ³ Σρ over stored points. The two unsigned 16-bit channels cover
0 to 1/8 fm⁻³ for neutrons and 0 to 1/64 fm⁻³ for protons. Across these
files, the largest integrated count change after packing is below 0.026
particles.

`just test` probes the Metal sampler against source rows and checks
reflections and periodicity. Along one rod at zero-based x = 32, y = 18,
two density peaks at z = 16 and 30 are separated by 16.93 fm with a dip
between them. This agrees with the [reported 15–18 fm scale](https://arxiv.org/pdf/2612.04765#page=4)
for that pair. Other gaps vary. These checks test the conversion and
renderer. They cannot establish which phases occur in an actual star.
