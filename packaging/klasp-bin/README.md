# klasp-bin

The klasp command-line program as a wheel for Linux x86-64, with PET. Installing
it gives an environment `klasp` and, from the `mpich` package it depends on, the
matching `mpirun`:

```bash
uv add "klasp-bin @ https://github.com/BioSimulytics-Limited/klasp/raw/klasp-wheel/wheels/klasp_bin-0.1.0-py3-none-manylinux_2_28_x86_64.whl"
```

```bash
uv run klasp --version
```

```bash
uv run mpirun -launcher fork -n 8 klasp csp input.json --sg 2,14 -o run
```

Use the `mpirun` of the same environment, not another MPI's. No compiler, MPI
or BLAS has to be installed. It runs on distributions with glibc 2.28 or newer
(RHEL 8, Debian 10, Ubuntu 20.04) and any x86-64 CPU.

On PyPI, `klasp` is an unrelated project: do not `pip install klasp`. The
Python module (`import klasp`) is not in this wheel; the `pyproject.toml` at
the top of the repository builds it.

## What is in it

- klasp with the serial Kokkos backend: one thread per process, MPI for more.
- pet-kokkos 0.3.0, compiled in. The PET models are separate files, found as
  with any klasp (`$KLASP_PET_MODEL_DIR`, then `~/.local/share/klasp/models`).
- OpenBLAS 0.3.34 for PET, compiled in; it picks its kernels for the CPU it runs
  on. It can start threads of its own: set `OPENBLAS_NUM_THREADS=1` when running
  several processes.

Everything but glibc and MPICH's `libmpi.so.12` is linked statically. klasp finds
`libmpi.so.12` in the `lib/` beside its own `bin/`, where the `mpich` package
puts it.

## Building it

```bash
packaging/klasp-bin/build_wheel.sh
```

This writes the wheel to `wheels/`. It needs uv, CMake, git, and mamba or conda
for the compiler (about 830 MB, installed once). The script says what it can be
told, and stops if the wheel would need a newer glibc, another library, or a path
of the building machine. Without OpenBLAS the build stops too, as PET would be
12-20 times slower.

Commit first: `klasp --version` gives the commit it was built from, marked
`-dirty` with uncommitted changes. Raise `version` in `pyproject.toml` for each
wheel given to others, since uv and pip keep a version they already have.

When a dependency's version changes, update `THIRD_PARTY_LICENSES.txt`.
