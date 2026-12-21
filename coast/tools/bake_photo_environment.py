"""Compose CC0 camera-captured sky into the original coast without drawing another sea."""
from argparse import ArgumentParser
from pathlib import Path
import hashlib
import subprocess

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates

W, H = 2048, 1024
HDR_SHA256 = "d0e7e238728c659ba2f1deccf55e9547e7a73b5c36a86d05bddaa9d21fc7aa75"
SAND_SHA256 = "3b26e6033205d4c774bb8c48bda8081b5a369e01ac701a0dcaa7ddc1f484f1de"
SUN_WORLD = np.array([-.47, .24, -.85])


def check_file(path, expected):
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    if digest != expected:
        raise ValueError(f"{path.name}: source digest {digest} doesn't match the credited original.")


def s_curve(lo, hi, v):
    t = np.clip((v - lo) / (hi - lo), 0., 1.)
    return t * t * (3. - 2. * t)


def linear(srgb):
    return np.where(srgb < .04045, srgb / 12.92, ((srgb + .055) / 1.055) ** 2.4)


def srgb(light):
    light = np.clip(light, 0., 1.)
    return np.where(light < .0031308, 12.92 * light, 1.055 * light ** (1. / 2.4) - .055)


def load_radiance(path):
    check_file(path, HDR_SHA256)
    raw = subprocess.check_output(
        ["ffmpeg", "-v", "error", "-threads", "1", "-i", str(path),
         "-frames:v", "1", "-pix_fmt", "gbrpf32le", "-f", "rawvideo", "pipe:1"]
    )
    return np.frombuffer(raw, "<f4").reshape((3, H, W))[[2, 0, 1]].transpose(1, 2, 0)


def compose_sky(path, original, out):
    hdr = load_radiance(path)
    painted = linear(np.asarray(Image.open(original).convert("RGB")
                                .resize((W, H), Image.Resampling.LANCZOS), dtype=np.float32) / 255.)
    # World compass matches the sky and water shader: forward is -Z.
    az = ((np.arange(W) + .5) / W - .5) * 360.
    el = (.5 - (np.arange(H) + .5) / H) * 180.
    AZ, EL = np.meshgrid(az, el)
    sun_az = np.degrees(np.arctan2(SUN_WORLD[0], -SUN_WORLD[2]))
    # Align the recorded bright sector (+35.95 deg), but never sample its seascape or low sun.
    src_az = (AZ + 35.947265625 - sun_az + 180.) % 360. - 180.
    src_el = 5.2 + np.maximum(EL, 0.) * (90. - 5.2) / 90.
    terrain_mask = np.interp(src_az, [-180,-165,-153,-137,-117,-96,-77,-63,-52,-37,-20,
                                      10,135,156,172,180],
                             [6.8,5.6,9.6,9.7,8.0,8.8,11.,12.2,12.,8.5,4.7,
                              1.4,1.9,3.8,5.8,6.8])
    src_u = (src_az / 360. + .5) * W - .5
    src_v = np.clip((.5 - src_el / 180.) * H - .5, 0., H-1.)
    sky = np.stack([map_coordinates(hdr[:, :, i], [src_v, src_u], order=1, mode="grid-wrap",
                                      prefilter=False) for i in range(3)], axis=-1)
    # Exposure and scene-linear highlight shoulder. Saturated sun pixels never enter this layer.
    sky *= np.array([1.028,.998,.967])
    y = sky @ np.array([.2126,.7152,.0722])
    sky *= ((1. - np.exp(-.84 * y)) / np.maximum(y, 1.e-5))[..., None]
    # Keep the original islands, their tops, distant palms, horizon and water-facing haze.
    ridge = np.interp(AZ, [-180,-116,-105,-90,-76,-60,-54,-48,-44,-40,-36,-32,-29,-24,-21,
                          12,20,27,34,41,49,60,78,100,124,145,164,180],
                         [4.6,1.8,3.7,4.5,6.7,8.3,8.2,12.4,14.4,13.3,10.6,6.,2.8,2.4,1.,
                          1.,2.,2.,3.8,5.1,3.8,2.,2.2,4.4,5.5,4.7,5.4,4.6])
    units = SUN_WORLD / np.linalg.norm(SUN_WORLD)
    sa, se = np.radians([AZ, EL])
    alignment = (np.cos(se) * (np.sin(sa) * units[0] - np.cos(sa) * units[2])
                 + np.sin(se) * units[1])
    angle_from_sun = np.degrees(np.arccos(np.clip(alignment, -1., 1.)))
    mask = (s_curve(1.1,5.9,EL) * s_curve(0.0,4.5,src_el - terrain_mask)
            * s_curve(.03,3.9,EL - ridge) * s_curve(2.4,8.1,angle_from_sun)
            * (1.-.72*s_curve(63.,86.,EL)))
    mix = .93 * mask[...,None]
    pixels = srgb(painted * (1. - mix) + sky * mix)
    # Blend the two sides of the wrap only in the far rear seam. The source
    # painting's final ridge stops at +180°, not at the matching -180° column.
    seam = 18
    left, right = pixels[:, :seam, :].copy(), pixels[:, -seam:, :][:, ::-1, :].copy()
    stitch = .5 * (1. - s_curve(0., seam-1, np.arange(seam)))[None,:,None]
    pixels[:, :seam, :] = left * (1.-stitch) + right * stitch
    pixels[:, -seam:, :] = (right * (1.-stitch) + left * stitch)[:, ::-1, :]
    out.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.uint8(pixels * 255. + .5)).save(
        out, quality=91, subsampling=0, optimize=True)


def derive_sand(path, procedural, out):
    check_file(path, SAND_SHA256)
    base = np.asarray(Image.open(procedural).convert("RGB"), np.uint8).copy()
    img = Image.open(path).convert("L").resize((base.shape[1], base.shape[0]), Image.Resampling.LANCZOS)
    tex = np.asarray(img, dtype=np.float32) / 255.
    # Retain damp micro-grain, not authored casts from the closeup. Keep the low-frequency
    # wet/dry, ripple and dune channels; this is a drop-in one-fetch material substitute.
    detail = tex - gaussian_filter(tex, sigma=4.8, mode="wrap")
    detail = np.clip(detail / max(detail.std(), .001), -2.9, 2.9)
    base[:,:,0] = np.uint8(np.clip(.503 + .133*detail, 0., 1.) * 255.)
    out.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(base).save(out, optimize=True)


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--hdr", type=Path, required=True)
    parser.add_argument("--painted-sky", type=Path, required=True)
    parser.add_argument("--sky-output", type=Path, required=True)
    parser.add_argument("--sand-source", type=Path)
    parser.add_argument("--sand-base", type=Path)
    parser.add_argument("--sand-output", type=Path)
    args = parser.parse_args()
    if any([args.sand_source,args.sand_base,args.sand_output]) and not all([args.sand_source,args.sand_base,args.sand_output]):
        parser.error("Pass all three optional sand paths, or none.")
    compose_sky(args.hdr,args.painted_sky,args.sky_output)
    if args.sand_source:
        derive_sand(args.sand_source,args.sand_base,args.sand_output)
