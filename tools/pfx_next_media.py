"""Encode and verify the existing Workshop viewport captures (Pillow)."""
import argparse
import json
from pathlib import Path
from PIL import Image, ImageDraw

IDS = ("flame", "shell", "orbit", "blade", "hand", "stream", "rift", "clash")


def encode(source, output):
    output.mkdir(parents=True, exist_ok=True)
    sheet = Image.new("RGB", (4 * 240, len(IDS) * 180), "#152030")
    for row, name in enumerate(IDS):
        paths = sorted((source / name).glob("[0-9][0-9][0-9].png"))
        if len(paths) != 144:
            raise ValueError(f"{name}: expected 144 frames, got {len(paths)}")
        frames = []
        for path in paths:
            with Image.open(path) as image:
                frames.append(image.convert("RGB"))
        for col, tick in enumerate((22, 61, 89, 119)):
            sheet.paste(frames[tick], (col * 240, row * 180 + 20))
        ImageDraw.Draw(sheet).text((8, row * 180 + 3), name, fill="white")
        frames[89].save(output / f"{name}.png")
        for suffix, stride, delay in (("", 3, 50), ("-slow", 3, 100)):
            selected = frames[::stride]
            path = output / f"{name}{suffix}.gif"
            selected[0].save(path, save_all=True, append_images=selected[1:],
                             loop=0, duration=delay, disposal=2, optimize=False)
            with Image.open(path) as animation:
                total = 0
                for frame in range(animation.n_frames):
                    animation.seek(frame)
                    animation.load()
                    total += animation.info["duration"]
                if total != len(selected) * delay:
                    raise ValueError(f"duration mismatch: {path}")
    sheet.save(output / "phases.png")
    ensemble = sorted((source / "ensemble").glob("[0-9][0-9][0-9].png"))
    if ensemble:
        if len(ensemble) != 144:
            raise ValueError("incomplete ensemble capture")
        frames = [Image.open(path).convert("RGB") for path in ensemble[::3]]
        frames[0].save(output / "ensemble.gif", save_all=True, append_images=frames[1:],
                       duration=50, loop=0, disposal=2, optimize=False)
    (output / "metrics.json").write_text(
        json.dumps(json.loads((source / "metrics.json").read_text()), indent=2)
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    encode(args.source, args.output)