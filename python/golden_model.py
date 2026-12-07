import numpy as np

W = np.array([[3,0,0,5],
              [0,7,2,0],
              [1,0,4,0],
              [0,6,0,8]], dtype=np.uint8)
A = np.array([1,2,3,4], dtype=np.uint8)

C = (W.astype(np.int32) @ A.astype(np.int32)).astype(np.uint16)
print("Expected C =", C)

for i, row in enumerate(W):
    nz = np.count_nonzero(row)
    assert nz == 2, f"Row {i} has {nz} non-zeros"
print("2:4 sparsity verified: exactly 2 zeros per row.")