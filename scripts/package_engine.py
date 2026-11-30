import os
import re
import shutil
import subprocess

REPO = "https://packages-cf.termux.dev/apt/termux-main"
PACKAGES_URL = f"{REPO}/dists/stable/main/binary-aarch64/Packages"
ROOT_PKGS = ["qemu-system-aarch64-headless", "qemu-common"]
ANDROID_SYS_LIBS = {
    "libc.so",
    "libm.so",
    "libdl.so",
    "liblog.so",
    "libandroid.so",
    "libz.so",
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


def normalize_name(soname):
    if soname.endswith(".so"):
        return soname
    base = re.sub(r"\.so\..*$", "", soname)
    return f"{base}.so"


def main():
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

    soname_map = {}
    seen_elfs = set()
    elf_queue = [qemu_dst]

    while elf_queue:
        cur = elf_queue.pop(0)
        if cur in seen_elfs:
            continue
        seen_elfs.add(cur)

        for needed in get_needed(cur):
            if needed in ANDROID_SYS_LIBS:
                continue
            norm = normalize_name(needed)
            soname_map[needed] = norm
            target = os.path.join(dst_dir, norm)
            if not os.path.exists(target):
                src = os.path.join(usr_lib, needed)
                if os.path.exists(src):
                    real_src = os.path.realpath(src)
                    shutil.copy2(real_src, target)
                    elf_queue.append(target)
                else:
                    print(f"WARNING: {needed} not found in usr/lib")

    for fname in os.listdir(dst_dir):
        fpath = os.path.join(dst_dir, fname)
        os.chmod(fpath, 0o755)
        subprocess.run(["patchelf", "--set-rpath", "$ORIGIN", fpath], check=False)
        for old_so in get_needed(fpath):
            new_so = soname_map.get(old_so)
            if new_so and new_so != old_so:
                subprocess.run(
                    ["patchelf", "--replace-needed", old_so, new_so, fpath],
                    check=False,
                )

    print(f"Done! Bundled {len(os.listdir(dst_dir))} ELF files into {dst_dir}")


if __name__ == "__main__":
    main()