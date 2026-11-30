import os
import re
import shutil
import struct
import subprocess

REPO = "https://packages-cf.termux.dev/apt/termux-main"
PACKAGES_URL = f"{REPO}/dists/stable/main/binary-aarch64/Packages"
ROOT_PKGS = ["qemu-system-aarch64-headless", "qemu-common"]

# Android NDK/Bionic system libs provided by /system/lib64 (do NOT rename or bundle)
BIONIC_SYS_LIBS = {
    "libc.so",
    "libm.so",
    "libdl.so",
    "liblog.so",
    "libandroid.so",
    "libOpenSLES.so",
    "libmediandk.so",
}


def download_file(url, dest):
    subprocess.run(["curl", "-fsSL", "-o", dest, url], check=True)


def get_needed(elf_path):
    out = subprocess.check_output(
        ["readelf", "-d", elf_path], text=True, errors="ignore"
    )
    return re.findall(r"\(NEEDED\)\s+Shared library: \[([^\]]+)\]", out)


def to_whelk_so_name(soname):
    if soname in BIONIC_SYS_LIBS:
        return soname
    if soname == "libz.so":
        return "libwz.so"
    base = re.sub(r"\.so.*$", "", soname)
    rest = base[3:] if base.startswith("lib") else base
    return f"libw{rest}.so"


def read_cstr(buf, offset):
    if offset < 0 or offset >= len(buf):
        return ""
    end = buf.find(b"\x00", offset)
    if end == -1:
        end = len(buf)
    return buf[offset:end].decode("utf-8", errors="ignore")


def patch_elf64_verneed(elf_path, soname_map, bundled_set):
    """Sync SHT_GNU_verneed (vn_file) offsets with patched DT_NEEDED entries."""
    with open(elf_path, "rb") as f:
        data = bytearray(f.read())

    if len(data) < 64 or data[:4] != b"\x7fELF" or data[4] != 2:  # ELFCLASS64
        return

    e_shoff = struct.unpack_from("<Q", data, 40)[0]
    e_shentsize, e_shnum = struct.unpack_from("<HH", data, 58)
    if e_shoff == 0 or e_shnum == 0:
        return

    shdrs = []
    for i in range(e_shnum):
        off = e_shoff + i * e_shentsize
        shdrs.append(struct.unpack_from("<IIQQQQIIQQ", data, off))

    dyn_shdr = next((s for s in shdrs if s[1] == 6), None)  # SHT_DYNAMIC
    verneed_shdr = next((s for s in shdrs if s[1] == 0x6FFFFFFE), None)  # SHT_GNU_verneed
    if not dyn_shdr or not verneed_shdr:
        return

    dynstr_idx = dyn_shdr[6]
    if dynstr_idx >= len(shdrs):
        return
    dynstr_shdr = shdrs[dynstr_idx]  # sh_link -> .dynstr
    dynstr_off, dynstr_size = dynstr_shdr[4], dynstr_shdr[5]
    dynstr = bytes(data[dynstr_off : dynstr_off + dynstr_size])

    # Map each DT_NEEDED string -> its exact offset in .dynstr
    needed_offsets = {}
    dyn_off, dyn_size = dyn_shdr[4], dyn_shdr[5]
    for pos in range(dyn_off, dyn_off + dyn_size, 16):
        d_tag, d_val = struct.unpack_from("<qQ", data, pos)
        if d_tag == 0:  # DT_NULL
            break
        if d_tag == 1:  # DT_NEEDED
            name = read_cstr(dynstr, d_val)
            if name:
                needed_offsets[name] = d_val

    # Walk Elf64_Verneed entries and update vn_file to match DT_NEEDED
    vn_base = verneed_shdr[4]
    vn_count = verneed_shdr[7]  # sh_info = number of Verneed entries
    cur = vn_base
    changed = False
    for _ in range(vn_count):
        if cur + 16 > len(data):
            break
        vn_version, vn_cnt, vn_file, vn_aux, vn_next = struct.unpack_from(
            "<HHIII", data, cur
        )
        old_name = read_cstr(dynstr, vn_file)
        if old_name in BIONIC_SYS_LIBS:
            if vn_next == 0:
                break
            cur += vn_next
            continue

        if old_name in bundled_set:
            new_name = old_name
        else:
            new_name = soname_map.get(old_name) or to_whelk_so_name(old_name)

        if new_name in needed_offsets and needed_offsets[new_name] != vn_file:
            struct.pack_into("<I", data, cur + 4, needed_offsets[new_name])
            changed = True
            print(f"  [verneed] {os.path.basename(elf_path)}: {old_name} -> {new_name}")
        elif new_name != old_name and new_name not in needed_offsets:
            raise RuntimeError(
                f"{elf_path}: verneed '{old_name}' -> '{new_name}' missing from DT_NEEDED {list(needed_offsets)}"
            )

        if vn_next == 0:
            break
        cur += vn_next

    if changed:
        with open(elf_path, "wb") as f:
            f.write(data)


def verify_elf_verneed(elf_path, bundled_files):
    """Fail the build immediately if any DT_NEEDED or verneed entry is broken or references libz.so."""
    needed = set(get_needed(elf_path))
    if "libz.so" in needed:
        raise RuntimeError(
            f"{os.path.basename(elf_path)}: unpatched 'libz.so' still in DT_NEEDED {sorted(needed)}"
        )

    for lib in needed:
        if lib not in BIONIC_SYS_LIBS and lib not in bundled_files:
            raise RuntimeError(f"{os.path.basename(elf_path)}: missing bundled lib '{lib}'")

    with open(elf_path, "rb") as f:
        data = f.read()
    e_shoff = struct.unpack_from("<Q", data, 40)[0]
    e_shentsize, e_shnum = struct.unpack_from("<HH", data, 58)
    shdrs = [
        struct.unpack_from("<IIQQQQIIQQ", data, e_shoff + i * e_shentsize)
        for i in range(e_shnum)
    ]
    verneed_shdr = next((s for s in shdrs if s[1] == 0x6FFFFFFE), None)
    if not verneed_shdr:
        return

    dynstr_shdr = shdrs[verneed_shdr[6]]
    dynstr = data[dynstr_shdr[4] : dynstr_shdr[4] + dynstr_shdr[5]]
    cur = verneed_shdr[4]
    for _ in range(verneed_shdr[7]):
        _, _, vn_file, _, vn_next = struct.unpack_from("<HHIII", data, cur)
        vn_name = read_cstr(dynstr, vn_file)
        if vn_name == "libz.so":
            raise RuntimeError(
                f"{os.path.basename(elf_path)}: unpatched 'libz.so' still in verneed"
            )
        if vn_name not in BIONIC_SYS_LIBS and vn_name not in needed:
            raise RuntimeError(
                f"{os.path.basename(elf_path)}: verneed '{vn_name}' is not in DT_NEEDED {sorted(needed)}"
            )
        if vn_next == 0:
            break
        cur += vn_next


def main():
    shutil.rmtree("out", ignore_errors=True)
    os.makedirs("work/debs", exist_ok=True)
    os.makedirs("work/root", exist_ok=True)
    os.makedirs("out/jniLibs/arm64-v8a", exist_ok=True)

    print("Downloading Termux aarch64 package index...")
    idx_path = "work/Packages"
    download_file(PACKAGES_URL, idx_path)

    with open(idx_path, "r", encoding="utf-8", errors="ignore") as f:
        idx_text = f.read()

    pkgs = {}
    for block in idx_text.strip().split("\n\n"):
        info = {}
        for line in block.splitlines():
            if ": " in line:
                k, v = line.split(": ", 1)
                info[k] = v
        if "Package" in info:
            pkgs[info["Package"]] = info

    visited = set()
    queue = list(ROOT_PKGS)
    while queue:
        name = queue.pop(0)
        if name in visited or name not in pkgs:
            continue
        visited.add(name)
        deps = pkgs[name].get("Depends", "")
        for part in deps.split(","):
            dep_name = part.strip().split(" ")[0].split("|")[0].strip()
            if dep_name and dep_name not in visited:
                queue.append(dep_name)

    print(f"Downloading and extracting {len(visited)} Android aarch64 packages...")
    for name in sorted(visited):
        fn = pkgs[name]["Filename"]
        deb_path = f"work/debs/{name}.deb"
        download_file(f"{REPO}/{fn}", deb_path)
        subprocess.run(["dpkg-deb", "-x", deb_path, "work/root"], check=True)

    usr_bin = "work/root/data/data/com.termux/files/usr/bin"
    usr_lib = "work/root/data/data/com.termux/files/usr/lib"
    dst_dir = "out/jniLibs/arm64-v8a"

    qemu_src = os.path.join(usr_bin, "qemu-system-aarch64")
    qemu_dst = os.path.join(dst_dir, "libqemu.so")
    shutil.copy2(qemu_src, qemu_dst)

    soname_map = {"libz.so": "libwz.so"}
    seen_elfs = set()
    elf_queue = [qemu_dst]

    while elf_queue:
        cur = elf_queue.pop(0)
        if cur in seen_elfs:
            continue
        seen_elfs.add(cur)

        for needed in get_needed(cur):
            if needed in BIONIC_SYS_LIBS:
                continue
            new_name = to_whelk_so_name(needed)
            soname_map[needed] = new_name
            target = os.path.join(dst_dir, new_name)
            if not os.path.exists(target):
                src = os.path.join(usr_lib, needed)
                if os.path.exists(src):
                    shutil.copy2(os.path.realpath(src), target)
                    elf_queue.append(target)
                else:
                    raise RuntimeError(
                        f"Required shared library '{needed}' not found in {usr_lib}"
                    )

    # Patch SONAME, RPATH, DT_NEEDED, and SHT_GNU_verneed on every ELF
    all_files = sorted(os.listdir(dst_dir))
    bundled_set = set(all_files)
    for fname in all_files:
        fpath = os.path.join(dst_dir, fname)
        os.chmod(fpath, 0o755)
        if fname != "libqemu.so":
            subprocess.run(["patchelf", "--set-soname", fname, fpath], check=True)
        subprocess.run(["patchelf", "--set-rpath", "$ORIGIN", fpath], check=True)
        for old_so in get_needed(fpath):
            if old_so in BIONIC_SYS_LIBS or old_so in bundled_set:
                continue
            new_so = soname_map.get(old_so) or to_whelk_so_name(old_so)
            if new_so != old_so:
                subprocess.run(
                    ["patchelf", "--replace-needed", old_so, new_so, fpath],
                    check=True,
                )
        patch_elf64_verneed(fpath, soname_map, bundled_set)

    # Strict self-check before zipping
    for fname in all_files:
        verify_elf_verneed(os.path.join(dst_dir, fname), bundled_set)

    print(f"Verified! {len(all_files)} ELF files cleanly patched in {dst_dir}")


if __name__ == "__main__":
    main()