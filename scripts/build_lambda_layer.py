"""Build a Lambda layer directory for Python 3.12 on arm64 (Graviton).

pip downloads Linux arm64 wheels, so the layer can be built on Windows, macOS
or Linux. Packages that ship only as source (no wheel) are rejected, because
they would need compiling for Linux.

Usage (from the repository root):

    python scripts/build_lambda_layer.py \
        --requirements requirements-lambda.txt \
        --output Infrastructure/environments/dev/.build/processing_layer

Terraform then zips the output directory into the layer
(enable_processing_layer = true).
"""

from __future__ import annotations

import argparse
import shutil
import subprocess
import sys
from pathlib import Path


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--requirements", required=True, type=Path, help="requirements file")
    parser.add_argument("--output", required=True, type=Path, help="layer directory to create")
    parser.add_argument("--python-version", default="3.12", help="Lambda Python version")
    parser.add_argument(
        "--platform",
        default="manylinux2014_aarch64",
        help="wheel platform tag (manylinux2014_x86_64 for x86_64 functions)",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    if not args.requirements.is_file():
        print(f"Requirements file not found: {args.requirements}", file=sys.stderr)
        return 1

    output = args.output.resolve()
    if output.exists():
        shutil.rmtree(output)
    target = output / "python"
    target.mkdir(parents=True)

    command = [
        sys.executable,
        "-m",
        "pip",
        "install",
        "--requirement",
        str(args.requirements),
        "--target",
        str(target),
        "--platform",
        args.platform,
        "--implementation",
        "cp",
        "--python-version",
        args.python_version,
        "--only-binary=:all:",
        "--no-compile",
        "--disable-pip-version-check",
        "--quiet",
    ]
    print("Running:", " ".join(command))
    subprocess.run(command, check=True)  # noqa: S603 - fixed command, no shell

    for cache_dir in target.rglob("__pycache__"):
        shutil.rmtree(cache_dir, ignore_errors=True)

    size_mb = sum(f.stat().st_size for f in target.rglob("*") if f.is_file()) / 1024 / 1024
    print(f"Layer built at {output} ({size_mb:.1f} MB unzipped; Lambda allows 250 MB)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
