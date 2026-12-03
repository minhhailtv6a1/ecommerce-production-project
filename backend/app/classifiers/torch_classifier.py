"""Shared checkpoint loading, image preprocessing and inference for PyTorch classifiers."""

from __future__ import annotations

from abc import ABC, abstractmethod
from io import BytesIO
from pathlib import Path
from pickle import UnpicklingError
from time import perf_counter
from typing import Any

from app.classifiers.base import (
    ClassificationInferenceError,
    ClassifierLoadError,
    LogitOutput,
)
from app.classifiers.manifest import ClassifierManifest


class TorchImageClassifier(ABC):
    @staticmethod
    @abstractmethod
    def build_model(num_classes: int) -> Any:
        """Construct the architecture expected by the checkpoint."""

    def __init__(
        self,
        *,
        manifest: ClassifierManifest,
        checkpoint_path: Path,
        device: str,
    ) -> None:
        try:
            import torch
            from PIL import Image
            from torchvision import transforms
            from torchvision.transforms import InterpolationMode
        except ImportError as exc:
            raise ClassifierLoadError("Classifier runtime dependencies are unavailable") from exc

        resolved_device = self._resolve_device(torch, device)

        try:
            model = self.build_model(manifest.num_classes)
            checkpoint = torch.load(
                checkpoint_path,
                map_location="cpu",
                weights_only=True,
            )
            state_dict = checkpoint["model_state_dict"]
            model.load_state_dict(state_dict, strict=True)
            model.to(resolved_device)
            model.eval()
        except (ImportError, OSError, EOFError, UnpicklingError, KeyError, RuntimeError, TypeError) as exc:
            raise ClassifierLoadError(f"Could not load {manifest.display_name} checkpoint") from exc

        interpolation = {
            "bilinear": InterpolationMode.BILINEAR,
            "bicubic": InterpolationMode.BICUBIC,
        }[manifest.preprocessing.interpolation]
        operations: list[Any] = [
            transforms.Resize(
                manifest.preprocessing.resize,
                interpolation=interpolation,
                antialias=True,
            )
        ]
        if manifest.preprocessing.crop is not None:
            operations.append(transforms.CenterCrop(manifest.preprocessing.crop))
        operations.extend(
            [
                transforms.ToTensor(),
                transforms.Normalize(
                    mean=manifest.preprocessing.mean,
                    std=manifest.preprocessing.std,
                ),
            ]
        )

        self.model_id = manifest.model_id
        self.display_name = manifest.display_name
        self.version = manifest.version
        self._torch = torch
        self._image_type = Image
        self._model = model
        self._transform = transforms.Compose(operations)
        self._device = resolved_device
        self._num_classes = manifest.num_classes

    @staticmethod
    def _resolve_device(torch: Any, requested: str) -> str:
        if requested == "auto":
            return "cuda" if torch.cuda.is_available() else "cpu"
        if requested == "cuda" and not torch.cuda.is_available():
            raise ClassifierLoadError("CUDA was requested but is unavailable")
        if requested not in {"cpu", "cuda"}:
            raise ClassifierLoadError("Unsupported classifier device")
        return requested

    def predict_logits(self, content: bytes) -> LogitOutput:
        try:
            preprocess_started = perf_counter()
            with self._image_type.open(BytesIO(content)) as image:
                tensor = self._transform(image.convert("RGB")).unsqueeze(0)
            preprocess_ms = (perf_counter() - preprocess_started) * 1000

            inference_started = perf_counter()
            with self._torch.inference_mode():
                output = self._model(tensor.to(self._device))
            inference_ms = (perf_counter() - inference_started) * 1000
        except Exception as exc:
            raise ClassificationInferenceError(f"{self.display_name} inference failed") from exc

        if tuple(output.shape) != (1, self._num_classes):
            raise ClassificationInferenceError(f"{self.display_name} returned an invalid output shape")
        if not bool(self._torch.isfinite(output).all()):
            raise ClassificationInferenceError(f"{self.display_name} returned non-finite logits")
        return LogitOutput(
            logits=tuple(float(value) for value in output[0].detach().cpu()),
            preprocess_ms=round(preprocess_ms, 2),
            inference_ms=round(inference_ms, 2),
        )
