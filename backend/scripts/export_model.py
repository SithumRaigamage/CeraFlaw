"""Export an approved CeraFlaw model for phones and check the export against its source.

Procedure and licence notes: docs/ml/on-device-export.md. Usage (from ``backend/``):

    # Show the exact export command (no Ultralytics needed):
    PYTHONPATH=. python scripts/export_model.py plan best.pt --target coreml --arch yolo26 \
        --precision int8 --imgsz 1024 --version v2.1
    # Export, rename to ceraflaw-det-<version>-<precision>.<ext>, write a .sha256 next to it
    # and print the parity commands:
    PYTHONPATH=. python scripts/export_model.py export best.pt --target litert --arch yolo26 \
        --precision w8a32 --imgsz 1024 --version v2.1 --out-dir exports
    # Compare evaluate_per_tile.py --json results of the source .pt and the export:
    PYTHONPATH=. python scripts/export_model.py parity pt.json export.json

``parity`` exits 1 when the export fails a limit from the on-device export doc.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import logging
import math
import shutil
import sys
from dataclasses import dataclass
from pathlib import Path

from scripts.yolo_dataset import default_classes

log = logging.getLogger("ceraflaw.export_model")

TARGETS = {
    # target: (Ultralytics format, file suffix, precisions, default precision)
    "coreml": ("coreml", ".mlpackage", ("int8", "fp16", "fp32"), "fp16"),
    "litert": ("litert", ".tflite", ("fp32", "w8a32", "int8"), "fp32"),
    "onnx": ("onnx", ".onnx", ("fp32", "fp16"), "fp32"),
}
ARCHS = ("yolo26", "yolo11", "yolov8")
QUANTIZE = {"int8": 8, "fp16": 16, "w8a32": "w8a32"}

# Parity limits (docs/ml/on-device-export.md, "Parity check").
MAX_MAP50_DROP = 0.01
MIN_TILE_RECALL = 0.95
MAX_EXTRA_MISSED = 1
MAX_FRR_INCREASE = 0.01


def emit(text: str = "") -> None:
    sys.stdout.write(text + "\n")


@dataclass(frozen=True)
class ExportPlan:
    args: dict
    output_name: str
    notes: tuple[str, ...]

    def command(self, model: Path | str) -> str:
        return " ".join([f"yolo export model={model}"] + [f"{k}={v}" for k, v in self.args.items()])


def plan_export(
    target: str,
    arch: str = "yolo26",
    precision: str | None = None,
    imgsz: int = 1024,
    version: str = "dev",
    data: Path | None = None,
    fraction: int = 300,
) -> ExportPlan:
    """Ultralytics export arguments for one target, following the on-device export doc."""
    if target not in TARGETS:
        raise ValueError(f"unknown target {target!r}; choose from {sorted(TARGETS)}")
    if arch not in ARCHS:
        raise ValueError(f"unknown arch {arch!r}; choose from {ARCHS}")
    fmt, suffix, precisions, default = TARGETS[target]
    precision = precision or default
    if precision not in precisions:
        raise ValueError(f"{target} supports {precisions}, not {precision!r}")

    nms_free = arch == "yolo26"
    args: dict = {"format": fmt, "imgsz": imgsz}
    if precision in QUANTIZE:
        args["quantize"] = QUANTIZE[precision]
    notes: list[str] = []

    if target == "coreml":
        # YOLO26 gives final boxes from its NMS-free head; older heads get NMS embedded.
        args["nms"] = not nms_free
        if precision == "int8":
            notes.append("8-bit weights need iOS 16 / macOS 13; FP16 and FP32 run on iOS 15.")
        if not nms_free:
            notes.append(
                "NMS is embedded: validate with conf=0.001, as boxes under the export conf are gone."
            )
    elif target == "litert":
        # Ultralytics' LiteRT exporter takes no nms argument: never embedded NMS.
        if precision == "int8":
            if data is None:
                raise ValueError("full INT8 needs --data with real CeraFlaw images to calibrate")
            args["data"] = data
            args["fraction"] = fraction
            notes.append("Full INT8 turns off the NMS-free branch: the app must run NMS.")
        elif not nms_free:
            notes.append(f"{arch} has no NMS-free head: the app must run NMS on the output.")
        notes.append("LiteRT input is NCHW float32 in 0..1 (older TFLite exports were NHWC).")
    elif nms_free:
        args["nms"] = False
    else:
        notes.append(f"{arch} output needs NMS in the runtime.")
    notes.append("Bundling Ultralytics weights in an app carries AGPL-3.0 obligations.")
    return ExportPlan(args, f"ceraflaw-det-{version}-{precision}{suffix}", tuple(notes))


def class_mismatch(model_names: dict[int, str] | list[str], classes: list[str]) -> str | None:
    """Explain why a model's class names do not line up with classes.txt, or None if they do."""
    names = (
        [model_names[i] for i in sorted(model_names)]
        if isinstance(model_names, dict)
        else list(model_names)
    )
    if len(names) != len(classes):
        return f"model has {len(names)} classes {names}, classes.txt has {len(classes)} {classes}"
    differ = [
        f"{i}: {a!r} vs {b!r}"
        for i, (a, b) in enumerate(zip(names, classes, strict=True))
        if a != b
    ]
    return "class names differ (" + "; ".join(differ) + ")" if differ else None


def sha256_path(path: Path) -> str:
    """SHA-256 of a file, or of a folder (.mlpackage) as its sorted relative paths and bytes."""
    digest = hashlib.sha256()
    files = [path] if path.is_file() else sorted(p for p in path.rglob("*") if p.is_file())
    for file in files:
        if path.is_dir():
            digest.update(file.relative_to(path).as_posix().encode() + b"\0")
        with file.open("rb") as fh:
            for chunk in iter(lambda: fh.read(1 << 20), b""):
                digest.update(chunk)
    return digest.hexdigest()


def parity_commands(output: Path, model: Path, dataset: str = "/data/ceraflaw-ds-v2") -> list[str]:
    cmds = []
    for name, weights in (("source", model), ("export", output)):
        cmds.append(
            f"yolo predict model={weights} source={dataset}/images/test conf=0.001 "
            f"save_txt=True save_conf=True project=runs/parity name={name} exist_ok=True"
        )
        cmds.append(
            f"PYTHONPATH=. python scripts/evaluate_per_tile.py {dataset} --split test "
            f"--predictions runs/parity/{name}/labels --manifest {dataset}/manifest.csv "
            f"--conf 0.25 --json parity-{name}.json"
        )
    cmds.append(
        "PYTHONPATH=. python scripts/export_model.py parity parity-source.json parity-export.json"
    )
    return cmds


def run_export(model: Path, plan: ExportPlan, out_dir: Path, force: bool = False) -> Path:
    """Run the Ultralytics export, then move the result to ``out_dir/plan.output_name``."""
    from ultralytics import YOLO  # lazy: heavy, and not needed in tests

    yolo = YOLO(str(model))
    problem = class_mismatch(yolo.names, default_classes())
    if problem and not force:
        raise SystemExit(f"refusing to export: {problem} (use --force if this is intended)")
    if problem:
        log.warning("exporting anyway: %s", problem)
    produced = Path(yolo.export(**plan.args))
    out_dir.mkdir(parents=True, exist_ok=True)
    final = out_dir / plan.output_name
    if final.exists():
        if not force:
            raise SystemExit(f"{final} exists; pass --force to replace it")
        shutil.rmtree(final) if final.is_dir() else final.unlink()
    shutil.move(str(produced), final)
    digest = sha256_path(final)
    Path(f"{final}.sha256").write_text(f"{digest}  {final.name}\n", encoding="utf-8")
    return final


# --------------------------------------------------------------------------- parity


def _recall(entry: dict | None) -> float | None:
    if not entry or not entry.get("tiles"):
        return None
    return entry["caught"] / entry["tiles"]


def compare_parity(
    source: dict,
    export: dict,
    max_map50_drop: float = MAX_MAP50_DROP,
    min_tile_recall: float = MIN_TILE_RECALL,
    max_extra_missed: int = MAX_EXTRA_MISSED,
    max_frr_increase: float = MAX_FRR_INCREASE,
) -> tuple[list[str], list[str]]:
    """Compare two ``evaluate_per_tile --json`` results. Returns (report lines, failures)."""
    lines: list[str] = []
    failures: list[str] = []
    if (source.get("images"), source.get("tiles")) != (export.get("images"), export.get("tiles")):
        failures.append(
            f"not the same inputs: source {source.get('images')} images / {source.get('tiles')} "
            f"tiles, export {export.get('images')} / {export.get('tiles')}"
        )

    s_map, e_map = source.get("map50"), export.get("map50")
    if s_map is None or e_map is None:
        failures.append("mAP50 missing from a result")
    else:
        drop = s_map - e_map
        lines.append(f"mAP50: {s_map:.3f} -> {e_map:.3f} (drop {drop:+.3f})")
        if drop >= max_map50_drop - 1e-9:
            failures.append(f"mAP50 dropped {drop:.3f} (limit < {max_map50_drop})")

    s_cls = source["at_conf"]["per_class_tile_recall"]
    e_cls = export["at_conf"]["per_class_tile_recall"]
    for name, s_entry in s_cls.items():
        e_entry = e_cls.get(name)
        s_rec, e_rec = _recall(s_entry), _recall(e_entry)
        if s_rec is None:
            lines.append(f"{name}: no defective tiles in the test split")
            continue
        if e_rec is None:
            failures.append(f"{name}: missing from the export result")
            continue
        extra = s_entry["caught"] - e_entry["caught"]
        lines.append(
            f"{name} tile recall: {s_rec:.3f} -> {e_rec:.3f} ({max(extra, 0)} extra missed)"
        )
        if e_rec < min_tile_recall:
            failures.append(f"{name} tile recall {e_rec:.3f} < {min_tile_recall}")
        if extra > max_extra_missed:
            failures.append(f"{name}: {extra} extra missed tiles (limit {max_extra_missed})")

    s_frr = source["at_conf"].get("false_reject_rate")
    e_frr = export["at_conf"].get("false_reject_rate")
    if s_frr is not None and e_frr is not None and not (math.isnan(s_frr) or math.isnan(e_frr)):
        lines.append(f"False reject rate: {s_frr:.3f} -> {e_frr:.3f}")
        if e_frr - s_frr > max_frr_increase + 1e-9:
            failures.append(f"false reject rate up {e_frr - s_frr:.3f} (limit +{max_frr_increase})")
    return lines, failures


# --------------------------------------------------------------------------- CLI


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Export CeraFlaw weights for iOS and Android")
    sub = parser.add_subparsers(dest="cmd", required=True)
    for name in ("plan", "export"):
        p = sub.add_parser(name, help=f"{name} a Core ML, LiteRT or ONNX export")
        p.add_argument("model", type=Path, help="source weights, e.g. runs/.../best.pt")
        p.add_argument("--target", choices=sorted(TARGETS), required=True)
        p.add_argument("--arch", choices=ARCHS, default="yolo26")
        p.add_argument("--precision", help="coreml: int8|fp16|fp32, litert: fp32|w8a32|int8")
        p.add_argument("--imgsz", type=int, default=1024, help="the size the model trained at")
        p.add_argument("--version", default="dev", help="model version for the file name")
        p.add_argument("--data", type=Path, help="dataset yaml for LiteRT INT8 calibration")
        p.add_argument("--fraction", type=int, default=300, help="calibration images")
        p.add_argument("--dataset", default="/data/ceraflaw-ds-v2", help="for parity commands")
        if name == "export":
            p.add_argument("--out-dir", type=Path, default=Path("exports"))
            p.add_argument("--force", action="store_true", help="overwrite / ignore class check")
    par = sub.add_parser("parity", help="compare evaluate_per_tile JSON of source and export")
    par.add_argument("source_json", type=Path)
    par.add_argument("export_json", type=Path)
    par.add_argument("--max-map50-drop", type=float, default=MAX_MAP50_DROP)
    par.add_argument("--min-tile-recall", type=float, default=MIN_TILE_RECALL)
    par.add_argument("--max-extra-missed", type=int, default=MAX_EXTRA_MISSED)
    par.add_argument("--max-frr-increase", type=float, default=MAX_FRR_INCREASE)
    args = parser.parse_args(argv)
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")

    if args.cmd == "parity":
        lines, failures = compare_parity(
            json.loads(args.source_json.read_text(encoding="utf-8")),
            json.loads(args.export_json.read_text(encoding="utf-8")),
            args.max_map50_drop,
            args.min_tile_recall,
            args.max_extra_missed,
            args.max_frr_increase,
        )
        for line in lines:
            emit(line)
        if failures:
            emit("\nPARITY FAILED:\n- " + "\n- ".join(failures))
            return 1
        emit("\nPARITY OK: the export may ship.")
        return 0

    try:
        plan = plan_export(
            args.target,
            args.arch,
            args.precision,
            args.imgsz,
            args.version,
            args.data,
            args.fraction,
        )
    except ValueError as exc:
        parser.error(str(exc))
    output = Path(plan.output_name)
    if args.cmd == "plan":
        emit(plan.command(args.model))
        emit(f"# then rename the output to {plan.output_name}")
    else:
        output = run_export(args.model, plan, args.out_dir, args.force)
        emit(f"Exported {output} (SHA-256 in {output.name}.sha256)")
    for note in plan.notes:
        emit(f"note: {note}")
    emit("\nParity check on the frozen test split (required before shipping):")
    for cmd in parity_commands(output, args.model, args.dataset):
        emit(f"  {cmd}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
