"""ResNet50 head used in pr-resnet50-v2.ipynb."""

from typing import Any

from app.classifiers.torch_classifier import TorchImageClassifier


class ResNet50Classifier(TorchImageClassifier):
    @staticmethod
    def build_model(num_classes: int) -> Any:
        from torch import nn
        from torchvision.models import resnet50

        model = resnet50(weights=None)
        model.fc = nn.Sequential(nn.Dropout(0.5), nn.Linear(model.fc.in_features, num_classes))
        return model
