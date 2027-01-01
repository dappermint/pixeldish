"""Rebuild the Crust textures from Zenodo 23049809 v1.0. See docs/crust.md."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import re
import struct
import tarfile

ARCHIVE = "e91295066c8e547fa0d0e41adbedad8944f6c401022a02b3a7bdb57b2b707663"
OUTPUT = Path(__file__).resolve().parents[1] / "src/render/Crust"
# The lattice name describes the initial condition, not necessarily the final state.
FILES = {
    "bcc": "0.060/den_sph_bcc_BSkG4_BCS_nb=0.06_nx=3_ny=3_nz=2.dat",
    "rods": "0.065/den_cyl_pshex_BSkG4_BCS_nb=0.065_nx=4_ny=2_nz=2.dat",
    "fcc": "0.070/den_sph_fcc_BSkG4_BCS_nb=0.07_nx=2_ny=2_nz=2.dat",
    "slabs": "0.074/den_pl_BSkG4_BCS_nb=0.074_nx=5_ny=4_nz=4.dat",
    "alternate": "0.074/den_hnm_BSkG4_BCS_nb=0.074_xp=0.031_a=95.0.dat",
}
# RG16Unorm. Separate scales keep the smaller proton density well resolved.
SCALES = (0.125, 0.015625)


def convert(stream, source):
    header = [next(stream).decode().strip() for _ in range(19)]
    neutrons, protons, total = map(int, re.findall(r"[0-9]+", header[1]))
    x, y, z, delta = re.findall(r"[0-9.]+", header[3])
    nx, ny, nz = map(int, (x, y, z))
    # The coordinates provide more precision than the rounded spacing in the header.
    rows = [list(map(float, line.split()[:5])) for line in stream if line.strip()]
    dx = 2 * rows[0][0]
    if (len(rows) != nx * ny * nz or abs(dx - float(delta)) > 1e-8
            or total != neutrons + protons or "rho_n[fm^-3]" not in header[-1]):
        raise ValueError(f"Unexpected mesh or columns in {source}")
    packed = bytearray()
    for i, (x, y, z, n, p) in enumerate(rows):
        coords = i % nx, i // nx % ny, i // (nx * ny)
        if any(abs((k + 0.5) * dx - v) > 1e-7 for k, v in zip(coords, (x, y, z))):
            raise ValueError(f"Unexpected cell centre in {source}, row {i}")
        if not (0 <= n <= SCALES[0] and 0 <= p <= SCALES[1]):
            raise ValueError(f"Density outside encoding range in {source}, row {i}")
        packed.extend(struct.pack("<HH", round(65535*n/SCALES[0]), round(65535*p/SCALES[1])))

    channels = [[row[c] for row in rows] for c in (3, 4)]
    volume = len(rows) * 8 * dx**3
    if abs(total/volume - float(source.split("/")[0])) > 1e-6:
        raise ValueError(f"Wrong mean density in {source}")
    grid = list(struct.iter_unpack("<HH", packed))
    errors = []
    for index, count in enumerate((neutrons, protons)):
        integral = math.fsum(channels[index]) * 8 * dx**3
        encoded = sum(pair[index] for pair in grid) * SCALES[index] * 8 * dx**3 / 65535
        errors.append(abs(encoded - count))
        if abs(integral - count) > 0.002 or errors[-1] > 0.1:
            raise ValueError(f"Particle count mismatch in {source}: {integral}, {encoded} vs {count}")

    fields = [[n+p for n, p in zip(*channels)], *channels]
    print(f"{source}: N={neutrons}, Z={protons}, encoded errors {errors[0]:.5f}, {errors[1]:.5f}")
    return packed, dict(mesh=[nx, ny, nz], spacing=dx, neutrons=neutrons, protons=protons,
                        ranges=[[min(c), max(c)] for c in fields])


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("archive", type=Path)
    cli.add_argument("--check", action="store_true", help="compare against the shipped textures")
    args = cli.parse_args()
    with args.archive.open("rb") as stream:
        if hashlib.file_digest(stream, "sha256").hexdigest() != ARCHIVE:
            cli.error("Expected 3DPasta_GS_Zenodo.tar from Zenodo record 23049809")
    outputs, metadata = {}, {}
    with tarfile.open(args.archive, "r:") as tar:
        for name, source in FILES.items():
            with tar.extractfile("3DPasta_GS_Zenodo/nb=" + source) as stream:
                outputs[name + ".rg16"], metadata[name] = convert(stream, source)
    outputs["mesh.json"] = (json.dumps(metadata, indent=2) + "\n").encode()
    for name, content in outputs.items():
        path = OUTPUT / name
        if args.check:
            if path.read_bytes() != content:
                cli.error(f"Rebuilt file differs: {name}")
        else:
            OUTPUT.mkdir(exist_ok=True)
            path.write_bytes(content)


if __name__ == "__main__":
    main()
