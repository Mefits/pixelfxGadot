#!/usr/bin/env python3
"""Encode and verify Unified Aura + Ability 0.28 captures produced by Godot."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import subprocess
import time
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageSequence

FPS = 60
FRAMES = 180
SIZE = (792, 420)


def run(args: list[str], capture: bool = False) -> str:
    result = subprocess.run(
        args, check=True, text=True,
        stdout=subprocess.PIPE if capture else None,
        stderr=subprocess.STDOUT if capture else None,
    )
    return result.stdout.strip() if capture else ""


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def encode_gif(source: Path, destination: Path) -> dict:
    started = time.perf_counter()
    graph = "fps=30,split[s0][s1];[s0]palettegen=stats_mode=diff[p];[s1][p]paletteuse=dither=bayer:bayer_scale=3"
    run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
         "-framerate", str(FPS), "-start_number", "0",
         "-i", str(source / "frame_%03d.png"), "-vf", graph,
         "-loop", "0", str(destination)])
    with Image.open(destination) as image:
        decoded = 0
        for frame in ImageSequence.Iterator(image):
            frame.load()
            decoded += 1
        width, height = image.size
    if decoded != FRAMES // 2 or (width, height) != SIZE:
        raise RuntimeError(f"GIF verification failed: {destination.name} {decoded} {(width, height)}")
    return {"path": str(destination), "sha256": sha256(destination), "frames": decoded,
            "width": width, "height": height, "encode_ms": (time.perf_counter()-started)*1000.0}


def encode_mp4(source: Path, destination: Path) -> dict:
    started = time.perf_counter()
    run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
         "-framerate", str(FPS), "-start_number", "0",
         "-i", str(source / "frame_%03d.png"), "-vf", "fps=60,format=yuv420p",
         "-an", "-c:v", "libx264", "-preset", "veryfast", "-crf", "18",
         "-pix_fmt", "yuv420p", "-movflags", "+faststart", str(destination)])
    probe = json.loads(run(["ffprobe", "-v", "error", "-count_frames", "-select_streams", "v:0",
                            "-show_entries", "stream=nb_read_frames,width,height,duration,avg_frame_rate",
                            "-of", "json", str(destination)], capture=True))
    stream = probe["streams"][0]
    decoded = int(stream.get("nb_read_frames", 0))
    width, height = int(stream["width"]), int(stream["height"])
    if decoded != FRAMES or (width, height) != SIZE:
        raise RuntimeError(f"MP4 verification failed: {destination.name} {decoded} {(width, height)}")
    run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-i", str(destination), "-f", "null", "-"])
    return {"path": str(destination), "sha256": sha256(destination), "frames": decoded,
            "width": width, "height": height, "fps": stream.get("avg_frame_rate", ""),
            "duration_s": float(stream.get("duration", 0.0)),
            "encode_ms": (time.perf_counter()-started)*1000.0}


def contact_sheet(scenarios: dict[str, list[Path]], destination: Path) -> None:
    columns, rows = 4, len(scenarios)
    thumb = (198, 105)
    cell_h = thumb[1] + 24
    sheet = Image.new("RGB", (columns * thumb[0], rows * cell_h), "#17232d")
    draw = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype("DejaVuSans.ttf", 11)
    except OSError:
        font = ImageFont.load_default()
    indices = (12, 36, 72, 150)
    for row, (name, frames) in enumerate(scenarios.items()):
        for col, frame_index in enumerate(indices):
            frame_index = min(frame_index, len(frames)-1)
            with Image.open(frames[frame_index]) as image:
                tile = image.convert("RGB")
                tile.thumbnail(thumb, Image.Resampling.LANCZOS)
            x, y = col * thumb[0], row * cell_h
            sheet.paste(tile, (x, y+22))
            draw.text((x+4, y+5), f"{name} · {frame_index/FPS:.2f}s", fill="#f3d5a3", font=font)
    sheet.save(destination, optimize=True)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", type=Path, default=Path(os.environ.get("AURA_028_OUTPUT", "artifacts/unified-aura-028")))
    parser.add_argument("--output", type=Path, default=None)
    args = parser.parse_args()
    source = args.input.resolve()
    output = (args.output or source / "media").resolve()
    manifest = json.loads((source / "manifest.json").read_text(encoding="utf-8"))
    metrics = json.loads((source / "metrics.json").read_text(encoding="utf-8"))
    output.mkdir(parents=True, exist_ok=True)
    frame_sets: dict[str, list[Path]] = {}
    artifacts: dict[str, dict] = {}
    for name in manifest["scenarios"]:
        folder = source / name
        frames = sorted(folder.glob("frame_*.png"))
        if len(frames) != FRAMES:
            raise RuntimeError(f"{name}: expected {FRAMES} PNG frames, got {len(frames)}")
        with Image.open(frames[0]) as first:
            if first.size != SIZE:
                raise RuntimeError(f"{name}: expected {SIZE}, got {first.size}")
        frame_sets[name] = frames
        artifacts[name] = {"png_frames": len(frames), "first_frame_sha256": sha256(frames[0])}
        artifacts[name]["gif"] = encode_gif(folder, output / f"{name}.gif")
        artifacts[name]["mp4"] = encode_mp4(folder, output / f"{name}.mp4")
    contact_sheet(frame_sets, output / "contact-sheet.png")
    report = {
        "candidate": metrics.get("candidate", "Unified Aura + Ability 0.28"),
        "scenarios": artifacts,
        "contact_sheet": {"path": "contact-sheet.png", "sha256": sha256(output / "contact-sheet.png")},
        "gameplay_metrics": metrics,
    }
    (output / "media_manifest.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(json.dumps({"output": str(output), "scenarios": list(artifacts)}, indent=2))


if __name__ == "__main__":
    main()
