#!/usr/bin/env python3
import re, pathlib

def parse(path):
    txt = pathlib.Path(path).read_text(errors='ignore')
    out = {}
    m = re.search(r'Total power\s*:\s*([0-9.]+)e-(\d+)\s*W', txt)
    if m: out['power'] = float(m.group(1)) * 10**(-int(m.group(2)))
    m = re.search(r'Design area\s+(\d+)', txt)
    if m: out['area'] = int(m.group(1))
    return out

zero   = parse('/home/hideo/Downloads/sparse_systolic/build/artifacts/power_sparse_report.log')
dense  = parse('/home/hideo/Downloads/sparse_systolic_dense/flow_out/logs/sky130hd/systolic_array_dense/base/6_report.log')
comp   = parse('/home/hideo/Downloads/sparse_systolic/build/artifacts/power_compressed_report.log')

def fm(w): return f"{w*1e3:.2f} mW"
def dlt(a, b): return f"{(a/b - 1)*100:+.1f}%" if b else "n/a"

print("=" * 78)
print(f"{'Metric':<22} {'Zero-skip':<16} {'Dense':<16} {'2:4 compressed':<18} {'Δ vs dense'}")
print("=" * 78)
if all('power' in d for d in (zero, dense, comp)):
    print(f"{'Total power':<22} {fm(zero['power']):<16} {fm(dense['power']):<16} {fm(comp['power']):<18} {dlt(comp['power'], dense['power'])}")
if all('area' in d for d in (zero, dense, comp)):
    print(f"{'Design area (um^2)':<22} {zero['area']:<16} {dense['area']:<16} {comp['area']:<18} {dlt(comp['area'], dense['area'])}")
print("=" * 78)

if all('power' in d for d in (zero, dense, comp)):
    print()
    print("Interpretation:")
    pct_dense = (comp['power'] / dense['power'] - 1) * 100
    print(f"  • 2:4 compressed saves {abs(pct_dense):.1f}% total power vs dense baseline")
    print(f"  • 2:4 compressed saves {abs((comp['power']/zero['power']-1)*100):.1f}% vs old zero-skip design")
    print(f"  • Extra area cost: {(comp['area']/dense['area']-1)*100:+.1f}%")
