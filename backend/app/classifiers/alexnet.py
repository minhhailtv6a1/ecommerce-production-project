"""Custom AlexNet architecture used for category classification."""

from typing import Any

from app.classifiers.torch_classifier import TorchImageClassifier


class AlexNetClassifier(TorchImageClassifier):
    @staticmethod
    def build_model(num_classes: int) -> Any:
        import torch.nn as nn

        class CustomAlexNet(nn.Module):
            def __init__(self, num_classes: int) -> None:
                super().__init__()
                self.extract_feature = nn.Sequential(
                    nn.Conv2d(3, 64, kernel_size=11, stride=4, padding=2),
                    nn.ReLU(),
                    nn.MaxPool2d(kernel_size=3, stride=2),
                    nn.Conv2d(64, 192, kernel_size=5, padding=2),
                    nn.ReLU(),
                    nn.MaxPool2d(kernel_size=3, stride=2),
                    nn.Conv2d(192, 384, kernel_size=3, padding=1),
                    nn.ReLU(),
                    nn.Conv2d(384, 256, kernel_size=3, padding=1),
                    nn.ReLU(),
                    nn.Conv2d(256, 256, kernel_size=3, padding=1),
                    nn.ReLU(),
                    nn.MaxPool2d(kernel_size=3, stride=2),
                )
                self.classifier = nn.Sequential(
                    nn.Flatten(),
                    nn.Dropout(0.5),
                    nn.Linear(256 * 6 * 6, 4096),
                    nn.ReLU(),
                    nn.Dropout(0.5),
                    nn.Linear(4096, 4096),
                    nn.ReLU(),
                    nn.Linear(4096, num_classes),
                )

            def forward(self, value: Any) -> Any:
                return self.classifier(self.extract_feature(value))

        return CustomAlexNet(num_classes)

