
## Final Result — True 2:4 Compressed Sparsity

After integrating the metadata encoder, switch network, and per-row
activation routing, the final design achieves:

| Design | Power | Area | Savings vs dense |
|--------|-------|------|-----------------|
| Dense baseline | 13.7 mW | 80,271 µm² | — |
| Zero-skip only | 13.2 mW | 80,632 µm² | −3.6% |
| **True 2:4 compressed** | **7.58 mW** | **81,393 µm²** | **−45%** |

The 45% savings comes from three quieting effects acting together:
1. ICG gates the multiplier register in zero-weight PEs
2. Switch network routes `act = 0` to gated columns (no wire toggling)
3. Downstream PEs capture 0, so propagation is quieted

This matches published results for true 2:4 hardware (SWISS paper: up to 2x
speedup / 50% power savings for compressed MXU).
