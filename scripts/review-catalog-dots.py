# /// script
# requires-python = ">=3.11,<3.13"
# dependencies = ["rapidocr-onnxruntime==1.4.4", "pillow>=10"]
# ///
"""Review printed diagram labels locally. Run with --help for the two steps."""
import argparse
import hashlib
import json
import re
from collections import Counter
from pathlib import Path

from PIL import Image, ImageDraw, ImageOps


def read(path):
    return json.loads(path.read_bytes())


def digest(value):
    return hashlib.sha256(value).hexdigest()


def packet_id(packet):
    return digest(json.dumps(packet, separators=(",", ":"), sort_keys=True).encode())[:16]


def image_for_review(path):
    with Image.open(path) as source:
        rgba = source.convert("RGBA")
    white = Image.new("RGBA", rgba.size, "white")
    gray = Image.alpha_composite(white, rgba).convert("L")
    if gray.resize((1, 1)).getpixel((0, 0)) < 75:
        # Some older catalog crops use light strokes on a dark background.
        gray = ImageOps.autocontrast(ImageOps.invert(gray))
    return gray


def tile_starts(start, end, span=640, overlap=64):
    last = max(start, end - span)
    return [*range(start, last, span - overlap), last]


def isolated_labels(image, region, reader, eligible, heights):
    """Read isolated ink groups as words, including tiny digits missed by the detector."""
    import cv2
    import numpy as np

    gray = np.asarray(image.crop(region))
    ink = (gray < 165).astype("uint8")
    count, labels, stats, _ = cv2.connectedComponentsWithStats(ink)
    typical = float(np.median(heights)) * 0.75 if heights else max(8, min(32, image.width / 80))
    min_height, max_height = max(4, typical * 0.5), typical * 1.75
    widths, heights = stats[:, 2], stats[:, 3]
    glyph = ((heights >= min_height) & (heights <= max_height) &
             (widths <= 1.3 * heights) & (stats[:, 4] >= 5))
    glyph[0] = False
    if count <= 1 or not glyph.any():
        return []
    pixels = glyph[labels].astype("uint8")
    # Join neighboring digits. Measure their original ink bounds before padding.
    kernel = np.ones((1, max(3, round(typical * 0.45))), dtype="uint8")
    groups = cv2.dilate(pixels, kernel)
    _, _, stats, _ = cv2.connectedComponentsWithStats(groups)
    images, boxes = [], []
    for x, y, w, h, _ in stats[1:]:
        if h > max_height or w > 4*h + kernel.size:
            continue
        yy, xx = np.nonzero(pixels[y:y+h, x:x+w])
        if not len(xx):
            continue
        l, r = x + xx.min(), x + xx.max() + 1
        t, b = y + yy.min(), y + yy.max() + 1
        glyph_image = gray[t:b, l:r]
        padding = max(2, round(h * 0.20))
        crop = cv2.copyMakeBorder(glyph_image, padding, padding, padding, padding,
                                  cv2.BORDER_CONSTANT, value=255)
        images.append(cv2.cvtColor(crop, cv2.COLOR_GRAY2BGR))
        boxes.append((l+region[0], t+region[1], r+region[0], b+region[1]))
    if not images:
        return []
    words, _ = reader.text_rec(images)
    return [(score, box) for (word, score, *_), box in zip(words, boxes)
            if word.strip() in eligible and score >= 0.8]


def candidates(image, region, eligible):
    import numpy as np
    from rapidocr_onnxruntime import RapidOCR

    reader = RapidOCR(intra_op_num_threads=1, inter_op_num_threads=1, use_cls=False)
    boxes, heights = [], []
    left, top, right, bottom = region
    for y in tile_starts(top, bottom):
        for x in tile_starts(left, right):
            tile = image.crop((x, y, min(x + 640, right), min(y + 640, bottom)))
            enlarged = tile.resize((tile.width * 2, tile.height * 2), Image.Resampling.BICUBIC)
            words, _ = reader(np.asarray(enlarged), use_cls=False)
            for corners, word, confidence in words or []:
                xs, ys = zip(*corners)
                if re.fullmatch(r"[0-9]{1,3}", word.strip()):
                    heights.append((max(ys)-min(ys))/2)
                if word.strip() not in eligible:
                    continue
                box = (x + min(xs) / 2, y + min(ys) / 2,
                       x + max(xs) / 2, y + max(ys) / 2)
                if box[2] > box[0] and box[3] > box[1]:
                    boxes.append((confidence, box))
    boxes.extend(isolated_labels(image, region, reader, eligible, heights))
    kept = []
    for _, box in sorted(boxes, reverse=True):
        l, t, r, b = box
        # Neighboring tiles may see the same printed label.
        for a, c, e, f in kept:
            intersection = max(0, min(e, r) - max(a, l)) * max(0, min(f, b) - max(c, t))
            union = (e-a)*(f-c) + (r-l)*(b-t) - intersection
            if intersection / union > 0.48:
                break
        else:
            kept.append(box)
    return [list(map(float, box)) for box in sorted(kept, key=lambda box: (box[1], box[0]))]


def render_sheets(image, boxes, out, batch):
    for offset in range(0, len(boxes), 36):
        page = boxes[offset:offset+36]
        sheet = Image.new("RGB", (min(6, len(page)) * 144, ((len(page)+5)//6) * 85), "white")
        draw = ImageDraw.Draw(sheet)
        for index, (l, t, r, b) in enumerate(page):
            cx, cy = (l+r)/2, (t+b)/2
            scale = max((b-t)/22, (r-l)/66, 0.2)
            bounds = (cx-70*scale, cy-32*scale, cx+70*scale, cy+32*scale)
            crop = image.transform((140, 64), Image.Transform.EXTENT, bounds,
                                   Image.Resampling.BICUBIC, fillcolor=255)
            x, y = (index % 6)*144, (index // 6)*85
            sheet.paste(crop, (x, y))
            for x1,y1,x2,y2 in [(66,0,74,0), (70,0,70,7), (0,32,7,32), (132,32,139,32), (70,57,70,63)]:
                draw.line((x+x1,y+y1,x+x2,y+y2), fill="#ed6725", width=2)
            draw.text((x+4,y+65), f"#{offset+index+1}", fill="black")
        sheet.save(out / f"{batch}-{offset//36+1}.png")


def occupies(box, dot, width, height):
    l, t, r, b = box
    tolerance = max(2, (b-t)*0.35)
    return (abs((l+r)/2 - dot["x"]*width) <= tolerance and
            abs((t+b)/2 - dot["y"]*height) <= tolerance)


def prepare(args):
    full = read(args.rows)
    assembly = full["assembly"]
    image = image_for_review(args.image)
    region = args.region or (0, 0, image.width, image.height)
    l, t, r, b = region
    if not (0 <= l < r <= image.width and 0 <= t < b <= image.height):
        raise ValueError("Drawing region must be inside the original image (left top right bottom in pixels).")
    image_hash = digest(args.image.read_bytes())
    staged = set()
    occupied = [dot for item in full["items"] for dot in item["dots"]]
    for entry in read(args.plan) if args.plan else []:
        if entry["assemblyId"] == assembly["id"]:
            if entry["imageSha256"] != image_hash:
                raise ValueError("Staged dots use a different diagram image.")
            staged.update(dot["ref"] for dot in entry["dots"])
            occupied.extend(entry["dots"])
    refs = Counter(item["refNo"] for item in full["items"])
    eligible = {item["refNo"]: item["id"] for item in full["items"]
                if refs[item["refNo"]] == 1 and not item["dots"] and item["refNo"] not in staged
                and ((item.get("part") or {}).get("nameRaw") or "").strip()}
    boxes = candidates(image, region, eligible) if eligible else []
    boxes = [box for box in boxes if not any(occupies(box, dot, *image.size) for dot in occupied)]
    packet = dict(assemblyId=assembly["id"], code=assembly["code"], imageSha256=image_hash,
                  size=image.size, region=region, items=eligible, boxes=boxes)
    batch = packet_id(packet)
    args.out.mkdir(parents=True, exist_ok=True)
    (args.out / f"{batch}.json").write_text(json.dumps(packet))
    render_sheets(image, boxes, args.out, batch)
    print(f"Packet {batch}: {len(boxes)} candidates. Eligible refs: {', '.join(eligible) or '(none)'}.")
    print('Read the complete printed label at the orange ticks. Omit unclear, clipped, off-center or table text.')
    print('Return only the accepted crop IDs and exact refs: ' +
          json.dumps({"packet": batch, "labels": {"<crop ID>": "<printed ref>"}}))


def resolve(args):
    packet, reply = read(args.packet), read(args.reply)
    if reply["packet"] != packet_id(packet) or digest(args.image.read_bytes()) != packet["imageSha256"]:
        raise ValueError("Review packet or source image changed.")
    labels = reply["labels"]
    if not isinstance(labels, dict):
        raise ValueError("labels must be an object mapping crop IDs to reference strings.")
    dots = []
    reviewed_boxes = []
    w, h = packet["size"]
    for key, ref in labels.items():
        if not re.fullmatch("[1-9][0-9]*", key) or int(key) > len(packet["boxes"]) or ref not in packet["items"]:
            raise ValueError(f"Unknown crop ID or ineligible reference: {key} / {ref}")
        l, t, r, b = packet["boxes"][int(key)-1]
        # A tight glyph box and a padded OCR box can describe the same label.
        duplicate = False
        for old_ref, (a, c, e, f) in reviewed_boxes:
            tolerance = max(2, 0.35 * min(b-t, f-c))
            if abs(l+r-a-e) <= 2*tolerance and abs(t+b-c-f) <= 2*tolerance:
                if ref != old_ref:
                    raise ValueError(f"Two different labels selected at the same position (crop {key}).")
                duplicate = True
                break
        if duplicate:
            continue
        reviewed_boxes.append((ref, (l, t, r, b)))
        dots.append(dict(ref=ref, assemblyItemId=packet["items"][ref],
                         x=round((l+r)/(2*w), 6), y=round((t+b)/(2*h), 6)))
    plan = read(args.plan) if args.plan else []
    entry = next((e for e in plan if e["assemblyId"] == packet["assemblyId"]), None)
    if entry is None:
        entry = {k: packet[k] for k in ("assemblyId", "code", "imageSha256")}
        entry["dots"] = []
        if dots:
            plan.append(entry)
    if entry["imageSha256"] != packet["imageSha256"]:
        raise ValueError("Existing plan uses a different diagram image.")
    existing = {d["ref"] for d in entry["dots"]}
    accepted = [dot for dot, (_, box) in zip(dots, reviewed_boxes)
                if dot["ref"] not in existing and
                not any(occupies(box, prior, w, h) for prior in entry["dots"])]
    entry["dots"].extend(accepted)
    # Exclusive creation keeps the input plan intact if an interrupted run is retried.
    with args.out.open("x") as file:
        json.dump(plan, file, indent=1)
        file.write("\n")
    pending = packet["items"].keys() - {d["ref"] for d in entry["dots"]}
    print(f"Added {len(accepted)} dots. Refs still requiring review: {', '.join(sorted(pending)) or '(none)'}.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    prep = commands.add_parser("prepare", help="Detect candidate labels and render numbered review sheets")
    prep.add_argument("rows", type=Path, help="Saved /assemblies/<id>/full response")
    prep.add_argument("image", type=Path, help="Exact corresponding assembly image")
    prep.add_argument("out", type=Path, help="Directory for the packet and sheets")
    prep.add_argument("--region", nargs=4, type=int, metavar=("LEFT", "TOP", "RIGHT", "BOTTOM"))
    review = commands.add_parser("resolve", help="Turn reviewed labels into an additive local dot package")
    review.add_argument("packet", type=Path)
    review.add_argument("reply", type=Path)
    review.add_argument("image", type=Path)
    review.add_argument("out", type=Path, help="New output JSON file")
    for cmd in (prep, review):
        cmd.add_argument("--plan", type=Path, help="Existing local diagram-dots.json")
    args = parser.parse_args()
    (prepare if args.command == "prepare" else resolve)(args)


if __name__ == "__main__":
    main()
