# The Linux packages

The FreeBASIC version (`freebasic/`) as an AppImage and as `.deb` packages,
next to the `.tar.gz`. GitHub builds and tests them on every change
(`.github/workflows/editions.yml`): artifact `linux` has the packages and
their checksums, and `linux-looks` has pictures of the program on a desktop.

| File | What it does |
|---|---|
| `version.sh` | The version: `VERSION`, or else the one in `freebasic/src/version.bi` |
| `install-tree.sh` | The files both packages have: program, menu entry, icons, file type, and samples |
| `make-icons.py` | Icons from 16 to 256 pixels, from `src/SolidCraft98.ico` |
| `make-deb.sh` | A `.deb` for the system it runs on |
| `make-appimage.sh` | The AppImage and its `.zsync` file |
| `test-appimage.sh`, `test-deb.sh` | Use the packages in a clean container |
| `looks.sh` | Takes the light and dark pictures |

To try one here, after `freebasic/build.sh src/sc98.bas build/sc98`:

    packaging/linux/make-deb.sh freebasic/build/sc98 amd64 out
    podman run --rm -v "$PWD":/w:z -w /w debian:stable \
        bash packaging/linux/looks.sh out/solidcraft98_1.4.0_amd64.deb looks

The program's own tests are in `freebasic/tests`: `all-ui.sh`,
`desktop-ui.sh`, `window.sh`, and `remote-tutor.sh`.
