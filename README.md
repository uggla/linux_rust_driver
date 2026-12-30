# Linux Drivers in Rust: User Space, Kernel, and Hardware

This project accompanies a presentation on Linux driver development in Rust.
An RGB device emulated in QEMU serves as a running example to explore how an
application, the Linux kernel, and the hardware communicate with each other.

The driver is built step by step: a character device, MMIO register access,
Device Tree discovery, ioctl commands, and deferred work. The final stage
hands a fade operation to the virtual device, which signals completion with
an IRQ and allows the driver to wake up the waiting application.

Buildroot provides the guest Linux system and the build tools. The QEMU and
Buildroot versions are pinned as submodules. The device source, Rust drivers,
and integration patches are kept in this repository to make the demonstrations
reproducible.

## Versions and tested environment

The project was tested on **Fedora 44**, using **GCC 16.2.1** on the host
(`20260819`, Red Hat package `16.2.1-2`). This compiler builds QEMU and the
host tools. Buildroot separately provides the ARM64 cross-compiler
**GCC 15.2.0** for the guest system. The driver uses Rust.

| Component | Version used | Reference |
| --- | --- | --- |
| QEMU | `11.0.50` (development, `v11.0.0-2352-g8f1d3b586f`) | `vendor/qemu/` submodule, commit `8f1d3b586f1265023f75ea9c227c35d463321aef` |
| Buildroot | `2026.05-334-g6b1f6f7a48` | `vendor/buildroot/` submodule, commit `6b1f6f7a480765b3d6ca07691095035a8b899eaf` |
| Linux kernel | `6.18.7` | Downloaded by Buildroot, version pinned in `buildroot-external/configs/rgb_defconfig` |
| Reveal.js | `5.2.1-20-gbecc9bd1` | `reveal.js/` submodule, commit `becc9bd19e418b75027b541c41952105a1425c96` |

The compilers are used as follows:

| Compiler | Provided by | Purpose |
| --- | --- | --- |
| GCC 16.2.1 | Fedora 44 | QEMU and tools running on the host |
| GCC 15.2.0 | Buildroot | C code in the Linux kernel and ARM64 guest programs |
| Rust 1.96.0 | Buildroot | Rust code, including the driver |

The tools provided by Buildroot are located in
`.build/buildroot-output/<stage>/host/bin/`. Buildroot builds GCC, LLVM, and
Clang from source, while Rust is installed from a prebuilt binary
distribution. Bindgen, also built by Buildroot, uses `libclang` to generate the
C bindings needed by the kernel's Rust code.

The Linux kernel is downloaded by Buildroot. The QEMU, Buildroot, and
Reveal.js references identify the pinned commits, which may include changes
beyond their respective releases.

## Submodules

The repository references three external projects as Git submodules. Each
reference identifies a specific commit so the same source can be retrieved
for a new build.

### QEMU — `vendor/qemu/`

[QEMU](https://gitlab.com/qemu-project/qemu) emulates the ARM64 machine running
Linux and the hardware accessed by the driver. This project adds an RGB
device with MMIO registers, a fade timer, and an IRQ line connected to the
interrupt controller. The emulated machine also describes this device in the
Device Tree passed to Linux.

The build uses a clone under `.build/src/qemu/`. The scripts apply the
patches from `integrations/qemu/` and copy in the device from `device/qemu/`,
keeping the original submodule intact.

### Buildroot — `vendor/buildroot/`

[Buildroot](https://github.com/buildroot/buildroot) builds the toolchain and
the guest Linux system: a Rust-enabled kernel, the driver module, and a root
filesystem containing the demonstration tools, including Python and the
Dropbear SSH server.

Its build clone is located under `.build/src/buildroot/`. The
`buildroot-external/` directory provides the configurations, Linux patches,
and the mechanism for injecting the selected driver version. Each stage has
its own output directory under `.build/buildroot-output/`.

### Reveal.js — `reveal.js/`

[Reveal.js](https://github.com/hakimel/reveal.js) powers the HTML presentations,
including slide navigation, themes, speaker notes, and syntax highlighting.
The presentations load their styles, scripts, and plugins directly from this
submodule.

Initialize all three submodules from the repository root with
`git submodule update --init`. Project-specific changes are kept in the
source files, templates, and patches of the main repository.

## Run the presentation

Run all of the following commands from the **repository root**. The
presentation is in English, includes demonstration notes, and uses Reveal.js.
Install `uv`, then initialize the submodules:

```sh
git submodule update --init
make slides
```

`make slides` serves the original presentation and rebuilds it whenever its
template changes. Open [http://localhost:8000/slides/pres_rust_drv/](http://localhost:8000/slides/pres_rust_drv/).

Use `make slides-solo` to serve the solo version with automatic rebuilds at
[http://localhost:8000/slides/pres_rust_drv_solo/](http://localhost:8000/slides/pres_rust_drv_solo/).

To export the original presentation as a PDF, also install Podman and `curl`.
Keep `make slides` running and execute the following commands in a second
terminal:

```sh
make slides-pdf-image
make slides-pdf
```

The first command builds the container image used for the export. The second
produces `slides/pres_rust_drv/linux_rust_drivers.pdf` and
`slides/pres_rust_drv/linux_rust_drivers.png`.

For the solo version, keep `make slides-solo` running and execute
`make slides-solo-pdf` in a second terminal. It uses the same container image
and produces `slides/pres_rust_drv_solo/linux_rust_drivers.pdf` and
`slides/pres_rust_drv_solo/linux_rust_drivers.png`.
If you set `HOST` or `PORT` to serve either presentation, use the same values
for its PDF export.

### Read solo speaker notes on a phone

Connect the phone and PC to the same trusted local network. Replace
`192.168.1.42` with the PC's local IP address when starting the server.

```sh
HOST=192.168.1.42 make slides-solo
```

If the PC uses the Fedora `FedoraWorkstation` firewalld zone, this command
allows TCP port 8000 for 10 minutes.

```sh
sudo firewall-cmd --zone=FedoraWorkstation --add-port=8000/tcp --timeout=10m
```

On the phone, open the [solo presentation with speaker notes](http://192.168.1.42:8000/slides/pres_rust_drv_solo/?showNotes=true&scrollActivationWidth=false),
using the same PC address. The phone navigates the slides independently of
the projection.

## Repository layout

| Directory | Contents and purpose |
| --- | --- |
| `docs/` | Guide to building, validating, and demonstrating the six driver stages. |
| `slides/pres_rust_drv/` | Original presentation template, generated HTML, styles, images, and exports. Edit `slides/pres_rust_drv/templates/index.html`. |
| `slides/pres_rust_drv_solo/` | Solo presentation template, generated HTML, styles, images, and exports. Edit `slides/pres_rust_drv_solo/templates/index.html`. |
| `reveal.js/` | Submodule containing the presentation engine and its plugins. |
| `build_pdf/` | Container and scripts used to export the presentation as a PDF. |
| `device/` | QEMU virtual RGB device source: registers, fade timer, and IRQ. |
| `driver/` | Standalone educational driver versions in `stages/` and Python clients for ioctl commands. |
| `buildroot-external/` | Buildroot and kernel configurations, Linux patches, and injection of the selected driver into the build. |
| `integrations/` | Patches integrating the device into QEMU and Linux/Rust support into Buildroot. |
| `scripts/` | Repository layout checks and preparation of the QEMU and Buildroot build clones. |
| `tools/` | Pygame LED viewer, launched with `uv`, using a Unix socket or TCP relay. |
| `tests/` | QEMU device tests and driver tests inside the VM. |
| `vendor/` | QEMU and Buildroot submodules pinned to specific versions. |
| `.build/` | Generated directory containing build clones, downloads, caches, tools, modules, and VM images. |

The scripts apply patches in the clones under `.build/src/`, keeping the
original submodules intact. At the repository root, the `Makefile` exposes the
common commands, and `server.py` builds and serves the slides.

## Build, validate, and demonstrate

See the [docs/](docs/) directory:

- [Usage guide](docs/usage.md) — prepare the environment, build and validate
  the project, then follow the step-by-step demonstration in a single VM to
  understand what each driver stage adds.
