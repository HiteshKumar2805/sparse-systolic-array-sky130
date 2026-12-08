#!/usr/bin/env python3
"""Golden model for 4x4 2:4-sparse systolic array with metadata compression."""

import numpy as np

W = np.array([[3,0,0,5],
              [0,7,2,0],
              [1,0,4,0],
              [0,6,0,8]], dtype=np.uint8)
A = np.array([1,2,3,4], dtype=np.uint8)

# Full matrix-vector product (should match compressed version bit-exactly)
C = (W.astype(np.int32) @ A.astype(np.int32)).astype(np.uint16)
print("Expected C =", C)

# ---------------------------------------------------------------------------
# Metadata encoding (matches meta_encoder.v)
# ---------------------------------------------------------------------------
META_ENC = {
    (0,1): 0b000,
    (0,2): 0b001,
    (0,3): 0b010,
    (1,2): 0b011,
    (1,3): 0b100,
    (2,3): 0b101,
}

print("\n=== Per-row compression ===")
for i, row in enumerate(W):
    nz = np.nonzero(row)[0]
    assert len(nz) == 2, f"Row {i} has {len(nz)} non-zeros, expected 2"
    pos0, pos1 = int(nz[0]), int(nz[1])
    w0, w1 = int(row[pos0]), int(row[pos1])
    meta = META_ENC[(pos0, pos1)]
    print(f"Row {i}: raw={row.tolist():<24} -> w0={w0}, w1={w1}, meta=3'b{meta:03b} (pos {pos0},{pos1})")

# ---------------------------------------------------------------------------
# Verify compressed computation matches full computation
# ---------------------------------------------------------------------------
print("\n=== Compressed computation (metadata-driven) ===")
C_compressed = np.zeros(4, dtype=np.uint16)
for i, row in enumerate(W):
    nz = np.nonzero(row)[0]
    pos0, pos1 = int(nz[0]), int(nz[1])
    # Router delivers a[pos0] to PE for w0, a[pos1] to PE for w1
    term0 = int(row[pos0]) * int(A[pos0])
    term1 = int(row[pos1]) * int(A[pos1])
    C_compressed[i] = term0 + term1
    print(f"Row {i}: {row[pos0]}*{A[pos0]} + {row[pos1]}*{A[pos1]} = {C_compressed[i]}")

assert np.array_equal(C_compressed, C), f"Compressed computation mismatch: {C_compressed} != {C}"
print(f"\n✅ Compressed computation matches full: {C_compressed.tolist()}")
print("✅ 2:4 sparsity verified: exactly 2 zeros per row")