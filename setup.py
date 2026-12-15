import sys
from pathlib import Path

from setuptools import setup, Extension
from Cython.Build import cythonize


if sys.platform == "win32":
    c_args = ["/O2"]
else:
    c_args = ["-std=c11", "-O3", "-fno-strict-aliasing"]

module_path = Path("src/Ncore/modules/")

extensions = [
    Extension(
        name="Ncore.tl",
        sources=[str(module_path / "tl" / "tl.pyx")],
        extra_compile_args=c_args,
        language="c",
    ),
    Extension(
        name="Ncore.ncrypto",
        sources=[str(module_path / "ncrypto" / "ncrypto.pyx"), str(module_path / "ncrypto" / "ncrypto_aes.c")],
        extra_compile_args=c_args,
    )
]

setup(ext_modules=cythonize(extensions, language_level=3))
