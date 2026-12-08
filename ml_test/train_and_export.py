#!/usr/bin/env python3
"""
ml_test/train_and_export.py
Trains a tiny PyTorch model, applies 2:4 sparsity directly to the 16 weights,
quantizes to 8-bit signed integers, and exports to .hex files.
"""
import torch
import torch.nn as nn
import torch.optim as optim
import torchvision
import torchvision.transforms as transforms
import numpy as np
import os

# Create output directory
os.makedirs("ml_test/hex", exist_ok=True)

# ==========================================
# 1. Define and Train the Model
# ==========================================
class TinyNet(nn.Module):
    def __init__(self):
        super().__init__()
        # 784 inputs -> 4 hidden neurons -> 10 outputs
        self.fc1 = nn.Linear(784, 4) 
        self.relu = nn.ReLU()
        self.fc2 = nn.Linear(4, 10)

    def forward(self, x):
        x = x.view(-1, 784)
        x = self.fc2(self.relu(self.fc1(x)))
        return x

model = TinyNet()
print("Training tiny neural network on MNIST...")
optimizer = optim.Adam(model.parameters(), lr=0.01)
criterion = nn.CrossEntropyLoss()

transform = transforms.Compose([transforms.ToTensor(), transforms.Normalize((0.5,), (0.5,))])
trainset = torchvision.datasets.MNIST(root='./data', train=True, download=True, transform=transform)
trainloader = torch.utils.data.DataLoader(trainset, batch_size=64, shuffle=True)

for i, (images, labels) in enumerate(trainloader):
    optimizer.zero_grad()
    outputs = model(images)
    loss = criterion(outputs, labels)
    loss.backward()
    optimizer.step()
    if i >= 400: # Stop early for speed
        break
print("Training complete.")

# ==========================================
# 2. Quantize to 8-bit Integers
# ==========================================
def quantize(tensor):
    scale = 127.0 / tensor.abs().max().item()
    q = torch.clamp((tensor * scale).round(), -128, 127).to(torch.int8)
    return q, scale

q_weights, scale_w = quantize(model.fc1.weight.data)
q_weights_flat = q_weights.flatten()[:16]

# ==========================================
# 3. Apply 2:4 Sparsity Directly to the 16 Weights
# ==========================================
w_sparse = []
for i in range(0, 16, 4):
    group = q_weights_flat[i:i+4]
    _, indices = torch.topk(torch.abs(group), 2) # Keep 2 largest
    mask = torch.zeros(4, dtype=torch.bool)
    mask[indices] = True
    w_sparse.extend((group * mask).tolist())

q_weights_4x4 = torch.tensor(w_sparse, dtype=torch.int8).view(4, 4)

# Get one test image (first 4 pixels only)
testset = torchvision.datasets.MNIST(root='./data', train=False, download=True, transform=transform)
testloader = torch.utils.data.DataLoader(testset, batch_size=1, shuffle=False)
image, label = next(iter(testloader))
q_image = torch.clamp((image[0, 0, 0, :4] * 127).round(), -128, 127).to(torch.int8)

print(f"True Label: {label.item()}")
print("Quantized 2:4 Sparse Weights:")
print(q_weights_4x4)

# ==========================================
# 4. Export to Hex Files
# ==========================================
def export_hex(tensor, filename):
    with open(filename, "w") as f:
        for val in tensor.flatten():
            hex_val = val.item() & 0xFF # Handle 2's complement
            f.write(f"{hex_val:02x}\n")

export_hex(q_weights_4x4, "ml_test/hex/weights.hex")
export_hex(q_image, "ml_test/hex/image.hex")
print("Exported .hex files.")