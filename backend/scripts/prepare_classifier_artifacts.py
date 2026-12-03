"""Package the team's ResNet50 and ViT training exports for the admin classifier."""

import hashlib
import json
from pathlib import Path
from uuid import uuid4

import torch

from app.classifiers.manifest import ClassifierManifest, load_classifier_manifest
from app.core.categories import CANONICAL_CATEGORY_IDS
from app.core.config import settings


def prepare_model(model_id: str, sources: Path, artifact_root: Path) -> None:
    if model_id == "resnet50":
        source = sources / "resnet50"
        training = json.loads((source / "manifest.json").read_text(encoding="utf-8"))
        # ImageFolder assigns indices to the sorted training directory names.
        class_ids = sorted(training["class_ids"])
        state_dict = torch.load(source / "model.pth", map_location="cpu", weights_only=True)
        display_name, architecture = "ResNet50", "resnet50_dropout_v1"
        resize, interpolation = training["input_size"], "bilinear"
        mean, std = training["normalize_mean"], training["normalize_std"]
        metrics = {
            "best_epoch": training["best_epoch"],
            "validation_accuracy": training["val_accuracy"],
            "validation_loss": training["val_loss"],
            "macro_f1": training["val_macro_f1"],
        }
    elif model_id == "vit":
        source = sources / "Model-ViT" / "run_best.pt"
        state_dict = torch.load(source, map_location="cpu", weights_only=True)["model"]
        display_name, architecture = "Vision Transformer (ViT)", "custom_vit_base_patch16_v1"
        # The ViT notebook builds ID2IDX from sorted(labels_dict).
        class_ids = sorted(CANONICAL_CATEGORY_IDS)
        resize, interpolation = [224, 224], "bicubic"
        mean = std = [0.5, 0.5, 0.5]
        metrics = {}
    else:
        raise ValueError(f"Unknown training export: {model_id}")

    destination = artifact_root / model_id / "1.0.0"
    destination.parent.mkdir(parents=True, exist_ok=True)
    # Stage outside discovery and inherit the artifact root's read permissions.
    bundle = artifact_root / f".prepare-{model_id}-{uuid4().hex}"
    bundle.mkdir()
    try:
        checkpoint = bundle / "model.pth"
        torch.save({"model_state_dict": state_dict}, checkpoint)
        with checkpoint.open("rb") as stream:
            checksum = hashlib.file_digest(stream, "sha256").hexdigest()
        manifest = ClassifierManifest.model_validate({
            "model_id": model_id,
            "display_name": display_name,
            "version": destination.name,
            "architecture": architecture,
            "framework": "pytorch",
            "num_classes": len(class_ids),
            "checkpoint_format": "state_dict_bundle",
            "checkpoint_file": checkpoint.name,
            "checkpoint_sha256": checksum,
            "class_to_idx": {label: index for index, label in enumerate(class_ids)},
            "preprocessing": {"resize": resize, "interpolation": interpolation, "mean": mean, "std": std},
            "metrics": metrics,
        })
        (bundle / "manifest.json").write_text(manifest.model_dump_json(indent=2), encoding="utf-8")
        if destination.exists():
            existing, _ = load_classifier_manifest(destination / "manifest.json")
            if existing != manifest:
                raise ValueError(f"Existing {destination} differs from this export")
        else:
            bundle.rename(destination)
    finally:
        if bundle.exists():
            (bundle / "manifest.json").unlink(missing_ok=True)
            (bundle / "model.pth").unlink(missing_ok=True)
            bundle.rmdir()
    print(f"Ready: {destination}")


if __name__ == "__main__":
    for model_id in ("resnet50", "vit"):
        prepare_model(model_id, Path("artifacts/models"), settings.classifier_artifact_root)
