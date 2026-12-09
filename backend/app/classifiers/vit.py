"""Inference architecture for the custom ViT in par-train-model-vit.ipynb."""

from typing import Any

from app.classifiers.torch_classifier import TorchImageClassifier


class ViTClassifier(TorchImageClassifier):
    @staticmethod
    def build_model(num_classes: int) -> Any:
        import torch
        from torch import nn
        from torch.nn import functional as F

        dim = 768
        heads = 12
        patch_size = 16
        num_patches = (224 // patch_size) ** 2

        class EncoderBlock(nn.Module):
            def __init__(self) -> None:
                super().__init__()
                self.ln1 = nn.LayerNorm(dim, eps=1e-12)
                self.q = nn.Linear(dim, dim)
                self.k = nn.Linear(dim, dim)
                self.v = nn.Linear(dim, dim)
                self.proj = nn.Linear(dim, dim)
                self.ln2 = nn.LayerNorm(dim, eps=1e-12)
                self.fc1 = nn.Linear(dim, 3072)
                self.fc2 = nn.Linear(3072, dim)

            def forward(self, tokens: torch.Tensor) -> torch.Tensor:
                batch, length, _ = tokens.shape
                normalized = self.ln1(tokens)
                query, key, value = (
                    layer(normalized).reshape(batch, length, heads, dim // heads).transpose(1, 2)
                    for layer in (self.q, self.k, self.v)
                )
                attention = F.scaled_dot_product_attention(query, key, value)
                tokens = tokens + self.proj(attention.transpose(1, 2).reshape(batch, length, dim))
                return tokens + self.fc2(F.gelu(self.fc1(self.ln2(tokens))))

        class VisionTransformer(nn.Module):
            def __init__(self) -> None:
                super().__init__()
                self.patch_embed = nn.Conv2d(3, dim, kernel_size=patch_size, stride=patch_size)
                self.cls = nn.Parameter(torch.zeros(1, 1, dim))
                self.pos = nn.Parameter(torch.zeros(1, num_patches + 1, dim))
                self.blocks = nn.ModuleList(EncoderBlock() for _ in range(12))
                self.norm = nn.LayerNorm(dim, eps=1e-12)
                self.head = nn.Linear(dim, num_classes)

            def forward(self, image: torch.Tensor) -> torch.Tensor:
                patches = self.patch_embed(image).flatten(2).transpose(1, 2)
                cls_token = self.cls.expand(image.shape[0], -1, -1)
                tokens = torch.cat((cls_token, patches), dim=1) + self.pos
                for block in self.blocks:
                    tokens = block(tokens)
                return self.head(self.norm(tokens)[:, 0].float())

        return VisionTransformer()
