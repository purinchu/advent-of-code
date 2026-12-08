#!/usr/bin/env python3
"""Solve the Day 7 location equations using exact sparse Gauss-Jordan elimination."""
""" *** DO NOT COMMIT -- I HAD AI GENERATE THIS BECAUSE I'LL BE DAMNED IF I'M
    *** DOING MATRIX MATH ON MY DAYS OFF """

from collections import defaultdict
from fractions import Fraction
import re
import sys

RE_AT = re.compile(r"^([A-Z]+) is at ([+-]?\d+),([+-]?\d+)$")
RE_OFFSET = re.compile(r"^([A-Z]+) is ([+-]?\d+),([+-]?\d+) from ([A-Z]+)$")
RE_BETWEEN = re.compile(r"^([A-Z]+) is between ([A-Z]+) and ([A-Z]+)$")


def parse_equations(path: str):
    """Parse instructions into sparse linear rows and variable list."""
    var_to_idx: dict[str, int] = {}
    rows: list[tuple[dict[int, Fraction], Fraction, Fraction]] = []

    def idx(name: str) -> int:
        if name not in var_to_idx:
            var_to_idx[name] = len(var_to_idx)
        return var_to_idx[name]

    with open(path, "r", encoding="utf-8") as f:
        for line_no, raw in enumerate(f, 1):
            line = raw.strip()
            if not line:
                continue
            if m := RE_AT.match(line):
                a, x, y = m.group(1), int(m.group(2)), int(m.group(3))
                coeffs = {idx(a): Fraction(1)}
                rows.append((coeffs, Fraction(x), Fraction(y)))
            elif m := RE_OFFSET.match(line):
                a, dx, dy, b = m.group(1), int(m.group(2)), int(m.group(3)), m.group(4)
                ia, ib = idx(a), idx(b)
                if ia == ib:
                    coeffs = {}
                else:
                    coeffs = {ia: Fraction(1), ib: Fraction(-1)}
                rows.append((coeffs, Fraction(dx), Fraction(dy)))
            elif m := RE_BETWEEN.match(line):
                a, b, c = m.group(1), m.group(2), m.group(3)
                coeffs: dict[int, Fraction] = defaultdict(Fraction)
                coeffs[idx(a)] += 2
                coeffs[idx(b)] -= 1
                coeffs[idx(c)] -= 1
                clean = {k: v for k, v in coeffs.items() if v != 0}
                rows.append((clean, Fraction(0), Fraction(0)))
            else:
                raise ValueError(f"Line {line_no}: unrecognized format: {line!r}")

    idx_to_var = [""] * len(var_to_idx)
    for name, i in var_to_idx.items():
        idx_to_var[i] = name
    return var_to_idx, idx_to_var, rows


def gauss_jordan_sparse(
    rows: list[tuple[dict[int, Fraction], Fraction, Fraction]],
) -> dict[int, tuple[Fraction, Fraction]]:
    """Perform exact sparse Gauss-Jordan elimination and return uniquely determined variables."""
    # Work on mutable copies: each row is [coeffs_dict, rhs_x, rhs_y]
    system: list[list] = [[dict(c), rx, ry] for c, rx, ry in rows]
    # Map column index -> set of row indices currently containing that column
    col_rows: dict[int, set[int]] = defaultdict(set)
    for r_idx, (coeffs, _, _) in enumerate(system):
        for col in coeffs:
            col_rows[col].add(r_idx)

    pivot_row_for_col: dict[int, int] = {}
    used_rows: set[int] = set()

    # Order columns by ascending variable index; pick sparsest available pivot row
    for col in sorted(col_rows.keys()):
        candidates = [r for r in col_rows[col] if r not in used_rows and col in system[r][0]]
        if not candidates:
            continue

        # Choose the pivot row with the fewest nonzero entries to keep fill-in minimal
        piv_r = min(candidates, key=lambda r: len(system[r][0]))
        used_rows.add(piv_r)
        pivot_row_for_col[col] = piv_r

        piv_coeffs, piv_rx, piv_ry = system[piv_r]
        piv_val = piv_coeffs[col]
        if piv_val != 1:
            for k in list(piv_coeffs):
                piv_coeffs[k] /= piv_val
            piv_rx /= piv_val
            piv_ry /= piv_val
            system[piv_r][1] = piv_rx
            system[piv_r][2] = piv_ry

        # Eliminate `col` from all other rows (above and below)
        for r_idx in list(col_rows[col]):
            if r_idx == piv_r:
                continue
            row_coeffs, row_rx, row_ry = system[r_idx]
            factor = row_coeffs.get(col)
            if not factor:
                continue

            for k, v in piv_coeffs.items():
                new_val = row_coeffs.get(k, Fraction(0)) - factor * v
                if new_val == 0:
                    if k in row_coeffs:
                        del row_coeffs[k]
                        col_rows[k].discard(r_idx)
                else:
                    if k not in row_coeffs:
                        col_rows[k].add(r_idx)
                    row_coeffs[k] = new_val

            system[r_idx][1] = row_rx - factor * piv_rx
            system[r_idx][2] = row_ry - factor * piv_ry

    # Verify consistency on empty-coefficient rows
    for coeffs, rx, ry in system:
        if not coeffs and (rx != 0 or ry != 0):
            raise ValueError(f"Inconsistent system: 0 = ({rx}, {ry})")

    # Any row with exactly one nonzero coefficient uniquely determines that variable
    resolved: dict[int, tuple[Fraction, Fraction]] = {}
    for coeffs, rx, ry in system:
        if len(coeffs) == 1:
            col, val = next(iter(coeffs.items()))
            resolved[col] = (rx / val, ry / val)
    return resolved


def format_coord(val: Fraction) -> str:
    if val.denominator == 1:
        return str(val.numerator)
    return str(val)


def main() -> None:
    path = sys.argv[1] if len(sys.argv) > 1 else "input"
    var_to_idx, idx_to_var, rows = parse_equations(path)
    resolved = gauss_jordan_sparse(rows)

    print(f"File: {path}")
    print(f"Variables: {len(var_to_idx)}, Equations: {len(rows)}, Uniquely resolved: {len(resolved)}")

    for target in ("SHOVEL", "X"):
        if target in var_to_idx:
            t_idx = var_to_idx[target]
            if t_idx in resolved:
                x, y = resolved[t_idx]
                print(f"{target} = {format_coord(x)},{format_coord(y)}")
            else:
                print(f"{target} is underdetermined")


if __name__ == "__main__":
    main()
