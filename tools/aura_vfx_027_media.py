#!/usr/bin/env python3
"""Encode, decode-verify and provenance-stamp Aura/PixelFX 0.28 captures.

The PNGs are written by Godot itself. FFmpeg is used only for media encoding;
GIF/MP4 timings are deliberately reported separately from gameplay timings.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import platform
import shutil
import subprocess
import sys
import time
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageSequence

SCENARIOS = ("hit-base", "hit-integrated", "trade", "block", "miss",
             "ability-bolt", "ability-blade", "ability-dash", "ability-electric", "ability-beam",
             "ability-vortex", "ability-wave", "ability-trade")
MP4_SCENARIOS = {"hit-integrated", "trade", "ability-electric", "ability-trade"}
FPS = 60
EXPECTED_FRAMES = 180
SIZE = (792, 360)


def run(command: list[str], *, capture: bool = False) -> str:
    result = subprocess.run(command, check=True, text=True,
                            stdout=subprocess.PIPE if capture else None,
                            stderr=subprocess.STDOUT if capture else None)
    return result.stdout.strip() if capture else ""


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def encode_sequence(source: Path, pattern: str, destination: Path, kind: str, half: bool) -> float:
    destination.parent.mkdir(parents=True, exist_ok=True)
    started = time.perf_counter()
    if kind == "gif":
        rate = "fps=30"
        graph = (f"{rate},split[s0][s1];"
                 "[s0]palettegen=stats_mode=diff[p];"
                 "[s1][p]paletteuse=dither=bayer:bayer_scale=3")
        run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
             "-framerate", str(FPS // 2 if half else FPS), "-start_number", "0", "-i", str(source / pattern),
             "-vf", graph, "-loop", "0", str(destination)])
    else:
        graph = "fps=60,format=yuv420p"
        run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
             "-framerate", str(FPS // 2 if half else FPS), "-start_number", "0", "-i", str(source / pattern),
             "-vf", graph, "-an", "-c:v", "libx264", "-preset", "veryfast",
             "-crf", "18", "-pix_fmt", "yuv420p", "-movflags", "+faststart",
             str(destination)])
    return (time.perf_counter() - started) * 1000.0


def decode_gif(path: Path) -> dict:
    started = time.perf_counter()
    count = 0
    duration_ms = 0
    with Image.open(path) as image:
        width, height = image.size
        for frame in ImageSequence.Iterator(image):
            frame.load()
            count += 1
            duration_ms += int(frame.info.get("duration", image.info.get("duration", 0)))
    return {"frames": count, "width": width, "height": height,
            "duration_ms": duration_ms,
            "decode_ms": (time.perf_counter() - started) * 1000.0}


def decode_mp4(path: Path) -> dict:
    started = time.perf_counter()
    run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-i", str(path), "-f", "null", "-"])
    decode_ms = (time.perf_counter() - started) * 1000.0
    probe = json.loads(run(["ffprobe", "-v", "error", "-count_frames", "-select_streams", "v:0",
                            "-show_entries", "stream=nb_read_frames,width,height,r_frame_rate,avg_frame_rate,duration",
                            "-of", "json", str(path)], capture=True))
    stream = probe["streams"][0]
    return {"frames": int(stream.get("nb_read_frames", 0)),
            "width": int(stream.get("width", 0)), "height": int(stream.get("height", 0)),
            "duration_s": float(stream.get("duration", 0.0)),
            "fps": stream.get("avg_frame_rate", stream.get("r_frame_rate", "")),
            "decode_ms": decode_ms}


def make_contact_sheet(frames: list[Path], destination: Path, title: str) -> None:
    indices = [0, 18, 36, 54, 72, 90, 108, 126, 144, len(frames) - 1]
    indices = [min(max(0, i), len(frames) - 1) for i in indices]
    thumb_size = (396, 180)
    columns, rows = 5, 2
    sheet = Image.new("RGB", (columns * thumb_size[0], rows * (thumb_size[1] + 22)), "#17232d")
    draw = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype("DejaVuSans.ttf", 13)
    except OSError:
        font = ImageFont.load_default()
    for index, frame_index in enumerate(indices):
        with Image.open(frames[frame_index]) as image:
            thumb = image.convert("RGB")
            thumb.thumbnail(thumb_size, Image.Resampling.LANCZOS)
        x = (index % columns) * thumb_size[0]
        y = (index // columns) * (thumb_size[1] + 22)
        sheet.paste(thumb, (x, y + 22))
        draw.text((x + 6, y + 4), f"{title} · frame {frame_index:03d} · {frame_index / FPS:.2f}s", fill="#f3d5a3", font=font)
    sheet.save(destination, optimize=True)


def make_hit_comparison(base_frames: list[Path], integrated_frames: list[Path], destination: Path) -> None:
    indices = [18, 60, 100, 150]
    thumb_size = (396, 180)
    sheet = Image.new("RGB", (len(indices) * thumb_size[0], 2 * (thumb_size[1] + 24)), "#17232d")
    draw = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype("DejaVuSans.ttf", 14)
    except OSError:
        font = ImageFont.load_default()
    for row, frames in enumerate((base_frames, integrated_frames)):
        label = "AURA 0.03 BASE" if row == 0 else "AURA + PIXELFX VFX 0.28"
        for col, frame_index in enumerate(indices):
            with Image.open(frames[frame_index]) as image:
                thumb = image.convert("RGB")
                thumb.thumbnail(thumb_size, Image.Resampling.LANCZOS)
            x = col * thumb_size[0]
            y = row * (thumb_size[1] + 24)
            sheet.paste(thumb, (x, y + 24))
            draw.text((x + 6, y + 5), f"{label} · {frame_index / FPS:.2f}s", fill="#f3d5a3", font=font)
    sheet.save(destination, optimize=True)


def make_ability_phase_sheet(frame_sets: dict[str, list[Path]], metrics: dict, destination: Path) -> None:
    attacks = (
        ("ability-bolt", "ability_bolt", "EMBER BOLT"),
        ("ability-blade", "ability_blade", "CRESCENT RIFT"),
        ("ability-dash", "ability_dash", "IMPACT RUSH"),
        ("ability-electric", "ability_electric", "ELECTRIC BREAKTHROUGH"),
        ("ability-beam", "ability_beam", "SOLAR BEAM LANCE"),
        ("ability-vortex", "ability_vortex", "VORTEX COMET"),
        ("ability-wave", "ability_wave", "FAULTLINE BREAKER"),
    )
    phases = ("CHARGE", "RELEASE", "CONTACT", "RECOVERY")
    thumb_size = (198, 90)
    cell_height = thumb_size[1] + 24
    sheet = Image.new("RGB", (4 * thumb_size[0], len(attacks) * cell_height), "#17232d")
    draw = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype("DejaVuSans.ttf", 11)
    except OSError:
        font = ImageFont.load_default()
    scenarios = metrics.get("scenarios", {})
    for row, (capture, metric_key, title) in enumerate(attacks):
        frames = frame_sets[capture]
        record = scenarios.get(metric_key, {})
        ticks = record.get("ability_phase_ticks", {})
        start = 12
        event_tick = int(record.get("ability_event_tick", -1))
        completed = record.get("reaction_recovery_completed_tick_by_slot", [-1, -1])
        recovered_at = int(completed[1]) if len(completed) > 1 else -1
        indices = (
            start,
            start + max(0, int(ticks.get("charge_end", 1)) - 1),
            event_tick if event_tick >= 0 else start + max(0, int(ticks.get("contact_end", 1)) - 1),
            recovered_at - 1 if recovered_at >= 0 else start + max(0, int(ticks.get("recovery_end", 1)) - 1),
        )
        for col, (phase, frame_index) in enumerate(zip(phases, indices)):
            frame_index = min(max(0, frame_index), len(frames) - 1)
            with Image.open(frames[frame_index]) as image:
                thumb = image.convert("RGB")
                thumb.thumbnail(thumb_size, Image.Resampling.LANCZOS)
            x = col * thumb_size[0]
            y = row * cell_height
            sheet.paste(thumb, (x, y + 22))
            draw.text((x + 4, y + 5), f"{title} · {phase} · {frame_index / FPS:.2f}s", fill="#f3d5a3", font=font)
    sheet.save(destination, optimize=True)


def copy_references(reference_root: Path | None, destination: Path) -> list[dict]:
    if reference_root is None or not reference_root.exists():
        return []
    candidates = (
        "impacts/blunt-hit/contact.png",
        "impacts/impact-frame/contact.png",
        "arcane/spell-charge/contact.png",
        "act/moves-dash-strike.sheet.png",
    )
    copied = []
    destination.mkdir(parents=True, exist_ok=True)
    for relative in candidates:
        source = reference_root / relative
        if not source.exists():
            continue
        target = destination / (relative.replace("/", "_") )
        shutil.copy2(source, target)
        copied.append({"source": relative, "path": str(target), "sha256": sha256(target)})
    return copied


def make_reference_sheet(references: list[dict], destination: Path) -> None:
    if not references:
        return
    thumb_size = (396, 180)
    sheet = Image.new("RGB", (thumb_size[0] * 2, (thumb_size[1] + 26) * 2), "#17232d")
    draw = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype("DejaVuSans.ttf", 13)
    except OSError:
        font = ImageFont.load_default()
    for index, item in enumerate(references[:4]):
        with Image.open(item["path"]) as image:
            thumb = image.convert("RGB")
            thumb.thumbnail(thumb_size, Image.Resampling.LANCZOS)
        x = (index % 2) * thumb_size[0]
        y = (index // 2) * (thumb_size[1] + 26)
        sheet.paste(thumb, (x, y + 26))
        draw.text((x + 6, y + 6), item["source"], fill="#f3d5a3", font=font)
    sheet.save(destination, optimize=True)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("capture_dir", type=Path)
    parser.add_argument("--reference-root", type=Path, default=None)
    args = parser.parse_args()
    capture_dir = args.capture_dir.resolve()
    media_dir = capture_dir / "media"
    media_dir.mkdir(parents=True, exist_ok=True)

    media = {}
    all_outputs: list[Path] = []
    frame_sets: dict[str, list[Path]] = {}
    for scenario in SCENARIOS:
        frames = sorted(capture_dir.glob(f"{scenario}-[0-9][0-9][0-9].png"))
        if len(frames) != EXPECTED_FRAMES:
            raise RuntimeError(f"{scenario}: expected {EXPECTED_FRAMES} Godot PNGs, found {len(frames)}")
        for path in frames:
            with Image.open(path) as image:
                image.verify()
                if image.size != SIZE:
                    raise RuntimeError(f"{path.name}: expected {SIZE}, found {image.size}")
        frame_sets[scenario] = frames
        media[scenario] = {"godot_png_frames": len(frames), "png_dimensions": list(SIZE), "encodes": {}}
        kinds = ("gif", "mp4") if scenario in MP4_SCENARIOS else ("gif",)
        for kind in kinds:
            for half, label in ((False, "1x"), (True, "0.5x")):
                output = media_dir / f"{scenario}-{label}.{kind}"
                encode_ms = encode_sequence(capture_dir, f"{scenario}-%03d.png", output, kind, half)
                decoded = decode_gif(output) if kind == "gif" else decode_mp4(output)
                expected_duration = EXPECTED_FRAMES / FPS * (2.0 if half else 1.0)
                if kind == "gif":
                    expected_gif_frames = EXPECTED_FRAMES if half else (EXPECTED_FRAMES + 1) // 2
                    if (decoded["width"], decoded["height"]) != SIZE or abs(decoded["frames"] - expected_gif_frames) > 2 or abs(decoded["duration_ms"] / 1000.0 - expected_duration) > .18:
                        raise RuntimeError(f"GIF timing/decode mismatch: {output.name} {decoded}")
                else:
                    expected_frames = EXPECTED_FRAMES * (2 if half else 1)
                    if (decoded["width"], decoded["height"]) != SIZE or decoded["frames"] != expected_frames or abs(decoded["duration_s"] - expected_duration) > .08:
                        raise RuntimeError(f"MP4 timing/decode mismatch: {output.name} {decoded}")
                record = {"path": str(output.relative_to(capture_dir)), "encode_ms": round(encode_ms, 3),
                          "decode": decoded, "sha256": sha256(output), "bytes": output.stat().st_size}
                media[scenario]["encodes"][f"{label}_{kind}"] = record
                all_outputs.append(output)
        sheet = media_dir / f"contact-{scenario}.png"
        make_contact_sheet(frames, sheet, scenario)
        all_outputs.append(sheet)

    comparison = media_dir / "hit-ab-compare.png"
    make_hit_comparison(frame_sets["hit-base"], frame_sets["hit-integrated"], comparison)
    all_outputs.append(comparison)
    metrics_path = capture_dir / "metrics.json"
    metrics = json.loads(metrics_path.read_text(encoding="utf-8")) if metrics_path.exists() else {}
    ability_sheet = media_dir / "ability-archetypes-phases.png"
    make_ability_phase_sheet(frame_sets, metrics, ability_sheet)
    all_outputs.append(ability_sheet)
    references = copy_references(args.reference_root, media_dir / "original-pixelfx-references")
    if args.reference_root is not None and len(references) != 4:
        raise RuntimeError(f"Expected four rendered original PixelFX references, found {len(references)}")
    all_outputs.extend(Path(item["path"]) for item in references)
    reference_sheet = media_dir / "original-pixelfx-reference-sheet.png"
    make_reference_sheet(references, reference_sheet)
    if references:
        all_outputs.append(reference_sheet)

    ffmpeg_version = run(["ffmpeg", "-version"], capture=True).splitlines()[0]
    godot = os.environ.get("GODOT_BIN", "godot")
    try:
        godot_version = run([godot, "--version"], capture=True).splitlines()[0]
    except Exception:
        godot_version = "unavailable"
    native_root = Path(__file__).resolve().parents[1] / "godot" / "addons" / "pixelfx" / "bin"
    repo_root = Path(__file__).resolve().parents[1]
    native_extensions = []
    if native_root.exists():
        for path in sorted(native_root.glob("*.so")):
            native_extensions.append({"path": str(path.relative_to(Path(__file__).resolve().parents[1])), "sha256": sha256(path), "bytes": path.stat().st_size})
    if not native_extensions:
        raise RuntimeError("Native PixelFX extension binary missing from godot/addons/pixelfx/bin; provenance cannot be completed")

    original_sha = "unavailable"
    original_root = repo_root / "original" / "pixelfx"
    if original_root.exists():
        try:
            original_sha = run(["git", "-C", str(original_root), "rev-parse", "HEAD"], capture=True)
        except Exception:
            pass
    png_manifest = [{"path": str(path.relative_to(capture_dir)), "sha256": sha256(path), "bytes": path.stat().st_size}
                    for scenario in SCENARIOS for path in frame_sets[scenario]]
    png_manifest_path = media_dir / "godot-png-manifest.json"
    png_manifest_path.write_text(json.dumps(png_manifest, indent=2), encoding="utf-8")
    all_outputs.append(png_manifest_path)

    media_metrics = {"fps_source": FPS, "input_frames_per_scenario": EXPECTED_FRAMES,
                     "gif_1x_fps": 30, "gif_half_fps": 30, "mp4_fps": 60,
                     "scenarios": media}
    (media_dir / "media_metrics.json").write_text(json.dumps(media_metrics, indent=2), encoding="utf-8")
    all_outputs.append(media_dir / "media_metrics.json")

    provenance = {
        "milestone": "Aura + PixelFX VFX 0.28",
        "git_sha": os.environ.get("GITHUB_SHA", "local-unset"),
        "original_pixelfx_commit": original_sha,
        "run_id": os.environ.get("GITHUB_RUN_ID", "local-unset"),
        "run_attempt": os.environ.get("GITHUB_RUN_ATTEMPT", "local-unset"),
        "workflow": os.environ.get("GITHUB_WORKFLOW", "local-unset"),
        "runner_os": os.environ.get("RUNNER_OS", platform.platform()),
        "python": platform.python_version(),
        "godot": godot_version,
        "ffmpeg": ffmpeg_version,
        "native_extensions": native_extensions,
        "original_pixelfx_references": references,
        "godot_png_capture_count": len(png_manifest),
        "godot_png_manifest": str(png_manifest_path.relative_to(capture_dir)),
        "media_outputs": [{"path": str(path.relative_to(capture_dir)), "sha256": sha256(path), "bytes": path.stat().st_size} for path in all_outputs],
        "validation": "all Godot PNGs opened; all GIF frames decoded; all MP4 frames decoded by FFmpeg; frame counts and durations checked"
    }
    (media_dir / "provenance.json").write_text(json.dumps(provenance, indent=2), encoding="utf-8")

    if metrics_path.exists():
        metrics["media"] = media_metrics
        metrics["provenance"] = {"git_sha": provenance["git_sha"], "run_id": provenance["run_id"],
                                 "godot": godot_version, "native_extensions": native_extensions}
        metrics_path.write_text(json.dumps(metrics, indent=2), encoding="utf-8")
    print(json.dumps({"media_dir": str(media_dir), "scenarios": list(media), "outputs": len(all_outputs),
                      "original_references": len(references), "godot": godot_version}, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
