# SPKBUILD (draft)

The full draft and examples are in the packages repo (`docs/SPKBUILD.md`).
This is the short version.

SPKBUILD recipes are Bash files with package metadata and two functions,
`build()` and `package()`:

```bash
name="hello"
version="2.12.1"
release=1
arch="x86_64"

depends=("glibc")
makedepends=("gcc" "make")

source=("https://ftp.gnu.org/gnu/hello/hello-${version}.tar.gz")
sha256sums=("...")

build() {
    ./configure --prefix=/usr
    make -j"$(nproc)"
}

package() {
    make DESTDIR="$pkgdir" install
}
```

Rules:

- Runtime deps go in `depends`. Build-only deps go in `makedepends`.
- Every real recipe needs a verified source checksum.
- `build()` must not install into the live system. `package()` only writes into
  `$pkgdir`.
- Examples are labelled and aren't CI-tested unless stated otherwise.

Recipes live in `core/`, `extra/` or `desktop/`. These are categories, not
channels. A recipe is built and tested before its binary package is published
to the one rolling repository.
