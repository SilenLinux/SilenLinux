# SPKBUILD recipe format (draft)

The canonical draft and examples live in the sibling `packages` repository
(`docs/SPKBUILD.md`). This is a summary for the main project.

SPKBUILD recipes are Bash files that declare package metadata and implement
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

- Runtime dependencies go in `depends`; build-only dependencies in
  `makedepends`.
- Every real recipe must include a verified source checksum.
- `build()` must not install into the live system; `package()` writes only into
  `$pkgdir`.
- Example recipes are clearly labeled and are not claimed to be CI-tested.

Package categories: `core/`, `extra/`, `desktop/`. Channels: `testing`, then
promotion to `stable`. See the packages repository for the full draft.
