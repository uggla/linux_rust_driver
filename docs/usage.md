# Usage guide

This guide starts by validating the project with the final stage, then
walks through the six stages of the demonstration. Run **host** commands from
the repository root and **VM** commands inside the guest Linux system.

## 1. Validate the project — stage 06 by default

### Prepare the environment and build

Install Git, Make, Ninja, Python 3, `qemu-img`, and the QEMU/Buildroot build
dependencies (compilers, development libraries, and Perl modules). The first
build requires network access to initialize the submodules and download the
source code and tools.

**Host:**

```sh
make setup
make
```

`make setup` initializes the submodules and checks that the main host tools
are available. Install the system packages separately. `make` builds QEMU,
the kernel, the Rust module, and the VM filesystem. You can also build them
separately by running `make qemu` followed by `make image`.

The default stage is **`06-hw-offloading`** in both the main Makefile and the
Buildroot integration. Build results are stored under `.build/`, with a
separate Buildroot output directory for each stage.

### Run automated checks

Stop the demonstration VM before rebuilding or testing its image. The tests
need access to the VM filesystem and expect a build image with a passwordless
`root` account.

**Host:**

```sh
make smoke
make check
```

- `make smoke` builds if necessary, boots the VM, loads the module,
  temporarily creates `/dev/rgb`, writes red, and checks the Linux and QEMU
  logs. On success, it prints `RGB VM smoke test: OK`.
- `make check` also verifies the repository layout and submodule versions,
  then runs the QEMU test and the VM scenarios for the selected stage.
  With the default stage 06, this covers fading, one IRQ per operation,
  acknowledgement, concurrent and late waiters, errors, signals, device
  removal, and module reloading.
- The timeout test deliberately masks the IRQ and waits **65 seconds**. This
  delay is part of the test.

The expected messages from `make check` are:

```text
QEMU fade/reset/VMState checks: OK
fade/IRQ VM scenarios: OK
RGB VM smoke test: OK
```

The first test exercises the device directly with QTest/QMP: interpolation,
level-triggered IRQs, acknowledgement, cancellation, reset, and saving and
restoring an active fade. IRQ scenarios inside the VM run for stage 06. The
other stages are checked according to their available interfaces.

```sh
make smoke RGB_DRIVER_STAGE=01-character-device
make check RGB_DRIVER_STAGE=03-device-tree
make check-stages  # build all six stages without running the demos
```

`make check-stages` can take a long time because each stage has its own
Buildroot output directory. `make clean` removes the generated files in
`.build/`.

### Try the final stage manually

**Host, first terminal:**

```sh
make run
```

In the Buildroot console, log in as `root` (with no password in the initial
image). **VM:**

```sh
modprobe rgb
lsmod
major=$(awk '$2 == "rgb" { print $1 }' /proc/devices)
mknod /dev/rgb c "$major" 0
```

To use SSH/SCP, set a password for `root` in the **VM** console (once per
image), then enter it when connecting:

```sh
passwd
```

**Host, second terminal:**

```sh
scp -O -P 2222 driver/rgb_ioctl_fade.py root@localhost:/tmp/
```

`-O` forces the legacy SCP protocol because the image uses Dropbear without
an SFTP server. If a password has been set in the VM, SSH/SCP will prompt
for it.

**VM:**

```sh
python3 /tmp/rgb_ioctl_fade.py
python3 /tmp/rgb_ioctl_fade.py --color FF0000 --duration-ms 10000
```

The client sets the color to red, then requests a hardware fade to black over
3,000 ms by default. `--color` selects the starting color, and the client's
target is always black. START returns immediately, then Python sleeps in WAIT
until it receives the completion notification.

To observe a 10-second fade, record the IRQ count before starting and check
the state of the PID printed by Python in a second **VM** terminal:

```sh
grep rgb /proc/interrupts
# During the fade: replace 123 with the printed PID.
grep '^State:' /proc/123/status
# After completion: compare the IRQ count.
grep rgb /proc/interrupts
```

You can open another connection to the VM from the host with
`ssh -p 2222 root@localhost`. The `S (sleeping)` state shows that the process
is waiting. To verify IRQ delivery, check that the counter increases by one
and that the logs show QEMU completing the fade, the Rust threaded handler
logging `completion IRQ received, acknowledging`, and Python returning from
WAIT.

## 2. Run the demonstration — from stage 01 to stage 06

This walkthrough uses a single VM booted with stage 01. For subsequent
stages, only its Rust module is replaced. Stop any previous VM before
starting this one, in particular to free SSH port 2222.

### Prepare and boot stage 01

**Host:**

```sh
make setup
make qemu
make image RGB_DRIVER_STAGE=01-character-device
make run RGB_DRIVER_STAGE=01-character-device
```

These explicit stage selections are for the step-by-step demonstration. The
default remains stage 06. Keep this console open and use a second host
terminal to build and copy the modules. Before the first copy, set the SSH
password with `passwd` in the VM console if you have not already done so.

### Load the first module and create the device node

After logging in as `root`, run the following in the **VM**:

```sh
modprobe rgb
lsmod
major=$(awk '$2 == "rgb" { print $1 }' /proc/devices)
mknod /dev/rgb c "$major" 0
ls -l /dev/rgb
echo "FF0000" > /dev/rgb
```

`modprobe` loads the stage 01 module installed in this image. `lsmod` displays
an `rgb` entry when the module is loaded. At stage 01, the driver receives the
color and logs it in Linux. The QEMU device has yet to receive a color.

**Create `/dev/rgb` once for this demonstration session.** The node associates
the driver's dynamically allocated major number with minor number 0. It
remains after `rmmod`, so later stages reuse it. If the major number changes,
remove the node and recreate it using the new number from `/proc/devices`.
Recreate it after rebooting the VM, since `/dev` uses devtmpfs.

### Build, copy, and load a new stage

For example, to switch to stage 02, run the following on the **host**:

```sh
make image RGB_DRIVER_STAGE=02-mmio-fixed
scp -O -P 2222 \
  .build/buildroot-output/02-mmio-fixed/build/linux-6.18.7/samples/rust/rgb.ko \
  root@localhost:/tmp/rgb.ko
```

Then in the **VM**:

```sh
rmmod rgb
lsmod
insmod /tmp/rgb.ko
lsmod
echo "FF0000" > /dev/rgb
```

The `rgb` entry disappears after `rmmod` and reappears after `insmod`. Wait
for previous operations to complete and close clients before unloading the
driver. `insmod` loads the exact module that was copied. Running `modprobe
rgb` would reload the stage 01 module still installed in the image.

**For each new stage, repeat the build and copy steps on the host, followed
by unloading and loading the module in the VM.** Replace the stage name in
both paths in the example. Under normal conditions, you can reuse the same
running VM and device node throughout the demonstration. All six stages use
the same kernel configuration, allowing modules to be replaced in this way.

### What each stage demonstrates

| Stage | Addition | VM command and expected result |
| --- | --- | --- |
| `01-character-device` | Character device interface and copying from user space | `echo "FF0000" > /dev/rgb` — Linux logs the received color, with no hardware access |
| `02-mmio-fixed` | Reservation and mapping of MMIO at a fixed address | Same write — Linux logs `wrote MMIO color` and QEMU logs `rgb-led: apply RGB(255, 0, 0)` |
| `03-device-tree` | Device Tree discovery and a platform driver | On loading, `platform device matched`, followed by the same MMIO write |
| `04-ioctl-sync` | Red → green → blue cycle inside the ioctl | Cycle client — Python blocks for about three seconds during the software-driven cycle |
| `05-ioctl-async` | Cycle executed by a kernel workqueue | Same client — Python returns immediately and the worker continues changing colors |
| `06-hw-offloading` | Autonomous QEMU fade and completion IRQ | Fade client — red → black, START returns immediately, Python sleeps in WAIT and is woken up by the IRQ notification |

For stages 04–05, copy the client **from the host**:

```sh
scp -O -P 2222 driver/rgb_ioctl_cycle.py root@localhost:/tmp/
```

Then in the **VM**:

```sh
python3 /tmp/rgb_ioctl_cycle.py /dev/rgb
```

For stage 06, copy `driver/rgb_ioctl_fade.py` and follow the manual test
commands from the first section using the same running VM. Stage 06 uses
the fade client because the old cycle ioctl is unsupported.

At stage 04, the Python thread sleeps during the pauses in the software-driven
cycle. At stage 05, the kernel worker waits between colors. At stage 06, QEMU
performs the transitions and its IRQ wakes up Python in WAIT.

### QEMU console and monitor

In the terminal launched by `make run`, press `Ctrl-a`, then `c` to switch
between the Linux console and the QEMU monitor. In the monitor:

```text
info qtree
xp /5wx 0x090d0000
```

Press `Ctrl-a`, then `x` to quit QEMU. The `rgb-led:` log messages come from
the QEMU process on the host. The `rgb:` messages come from the driver inside
the guest Linux system.

## 3. Visualize the LED on the host

The device publishes its color through a Unix socket on the host for all
stages that apply a color to the hardware. At stage 01, the circle stays black
because the driver has yet to access the device. At stage 06, it shows the
fade from red to black while Python waits for the IRQ notification in the VM.

Install `uv`, then start the VM with `make run`. In a second **host** terminal,
run:

```sh
uv run tools/rgb_viewer.py
```

The script declares its Pygame dependency, which `uv` manages in an isolated
environment. It uses Python 3.10 to 3.13 to take advantage of prebuilt Pygame
distributions. If Python downloads are configured for manual installation and
no compatible version is installed, run:

```sh
uv python install 3.13
```

The window opens at 480 × 480 pixels and can be resized. The circle remains
round and centered, and the text displays the hexadecimal color, connection
status, and address. Close the window or press Escape to quit. The LED is
black at startup and when disconnected. The client retries once per second
and receives the current color as soon as it connects.

By default, `make run` creates `.build/rgb-led.sock`. The viewer resolves this
path relative to its script, even when launched outside the repository root.
One connection is served at a time. The VM continues running if the client is
absent or slow. To choose another path:

```sh
make run RGB_LED_SOCKET=/tmp/rgb-led.sock
uv run tools/rgb_viewer.py --unix /tmp/rgb-led.sock
```

### Relay over TCP with socat

On the QEMU host, run the relay from the repository root:

```sh
socat TCP-LISTEN:9999,reuseaddr UNIX-CONNECT:.build/rgb-led.sock
```

Then, on the machine with the graphical display:

```sh
uv run tools/rgb_viewer.py --tcp qemu-host:9999
```

Use `127.0.0.1:9999` if both programs run on the same host. This relay serves
one connection at a time and must be restarted after it closes. The viewer
retries automatically in the meantime. The stream is for observation only,
and the client sends no commands.

### Format and verification

The stream contains an ASCII line of `RRGGBB` followed by `\n` for each
published color, for example `FF0000\n`. It describes the applied color.
Register values being prepared are published when APPLY is issued. QEMU
publishes on connection, on APPLY, at each step of the fade, on reset, and
after restoration. For a slow client, intermediate values may be coalesced
in favor of the latest color, while preserving complete lines.

`make check` includes verification of this stream with QTest, including
reconnections and the case where a client stops reading. To test the viewer
(protocol, Unix/TCP, reconnection, and drawing with headless SDL), run:

```sh
uv run --python 3.13 --with 'pygame>=2.6,<3' python -B tests/test_rgb_viewer.py
```

## 4. Stage 06 interface reference

### User-space contract

- START — `_IOW('r', 0x02, 8)`, or `0x40087202` on this ARM64 machine.
  Eight-byte argument containing two `u32` values in native byte order: the
  color `0x00RRGGBB`, followed by the duration between 1 and 60,000 ms.
  Python uses `struct.pack('=II', ...)`.
- WAIT — `_IO('r', 0x03)`, or `0x7203`, with no argument. Waits for the
  latest generation submitted as of the call. Multiple calls can observe
  the same completion, and a call made after completion returns immediately.
- State is global to the device, with no per-open-file owner. No preceding
  START: `EINVAL`. Invalid parameters: `EINVAL`. START or write during a
  fade: `EBUSY`. Old cycle ioctl: `ENOTTY`.
- WAIT is interruptible and times out after 65 seconds (`ETIMEDOUT`). Signals,
  closing the client, or the timeout leave the fade running. After a timeout,
  the device remains busy until the driver receives the IRQ or the device is
  removed. Device removal wakes up waiters with `ENODEV`.

### Hardware contract

Aligned 32-bit MMIO accesses, base address `0x090d0000`, window size `0x100`:

| Offset | Register | Meaning |
| --- | --- | --- |
| `0x00/04/08` | RED/GREEN/BLUE | Current channels, writes accepted immediately while idle |
| `0x0c` | APPLY | Write 1 to apply the color immediately |
| `0x10` | STATUS | BUSY=0, READY=1, ERROR=2 |
| `0x14` | TARGET | Target color `0x00RRGGBB` |
| `0x18` | DURATION_MS | 1 to 60,000 ms |
| `0x1c` | COMMAND | 1=start, 2=cancel, reads return 0 |
| `0x20` | IRQ_STATUS | Bit 0=completion pending, write 1 to acknowledge |
| `0x24` | IRQ_ENABLE | Bit 0=enable the IRQ line |

Linear interpolation every 20 ms of virtual time, reaching the exact target
at the deadline, with no gamma correction. The parameters are fixed during
the fade. Cancellation preserves the color reached and clears the IRQ.
Reset sets the color to black. The IRQ uses SPI index 10 (GIC INTID 42), as
described in the Device Tree. The Linux IRQ number is allocated dynamically.
The mask controls the line, while the completion bit is independent of it.
Re-enabling the mask after an unacknowledged completion raises the IRQ.

The device uses migration format version 2. Saved device states using the
older version 1 format are incompatible.
