import tarfile, io, gzip, os, struct
out = "corpus"
def mk(name, entries, raw_patch=None):
    bio = io.BytesIO()
    with tarfile.open(fileobj=bio, mode="w", format=tarfile.PAX_FORMAT) as t:
        for kind, path, data, link in entries:
            ti = tarfile.TarInfo(path)
            if kind == "file": ti.size = len(data); ti.mode = 0o644; t.addfile(ti, io.BytesIO(data))
            elif kind == "dir": ti.type = tarfile.DIRTYPE; ti.mode = 0o755; t.addfile(ti)
            elif kind == "sym": ti.type = tarfile.SYMTYPE; ti.linkname = link; t.addfile(ti)
            elif kind == "hard": ti.type = tarfile.LNKTYPE; ti.linkname = link; t.addfile(ti)
    b = bio.getvalue()
    if raw_patch: b = raw_patch(b)
    open(f"{out}/{name}.tar.gz", "wb").write(gzip.compress(b))
F = lambda p, d=b"x": ("file", p, d, None)
D = lambda p: ("dir", p, None, None)
S = lambda p, l: ("sym", p, None, l)
H = lambda p, l: ("hard", p, None, l)
mk("00_good", [D("hello"), D("hello/1.0"), F("hello/1.0/bin"), F("hello/1.0/a")])
mk("01_absolute", [F("/etc/evil")])
mk("02_parent_escape", [F("hello/../../evil")])
mk("03_parent_leading", [F("../evil")])
mk("04_backslash", [F("hello\\evil")])
mk("05_dup_path", [F("hello/a"), F("hello/a", b"y")])
mk("06_file_then_dir", [F("hello/a"), D("hello/a")])
mk("07_symlink_escape_target", [S("hello/link", "../../../etc")])
mk("08_symlink_then_write", [S("hello/link", "/tmp"), F("hello/link/pwned")])
mk("09_hardlink_outside", [H("hello/h", "/etc/passwd")])
mk("10_hardlink_forward", [H("hello/h", "hello/later"), F("hello/later")])
mk("19_safe_symlink_then_write", [D("hello"), D("hello/dir"), S("hello/link", "dir"), F("hello/link/pwned")])
mk("20_symlink_to_dot_then_write", [D("hello"), S("hello/self", "."), F("hello/self/pwned")])
mk("21_symlink_replaces_dir", [D("hello"), D("hello/d"), S("hello/d", "x")])
mk("11_root_dot", [D("."), F("./x")])
mk("12_empty_name", [F("")])
mk("13_long_name", [F("hello/" + "a" * 5000)])
# NUL byte in a name: patch the first header name field
def nul_patch(b):
    i = b.find(b"hello/nulx")
    return b[:i+9] + b"\x00" + b[i+10:]
mk("14_nul_in_name", [F("hello/nulx")], raw_patch=nul_patch)
# size lie: header claims more than present (truncate payload)
def trunc(b): return b[:600]
mk("15_truncated", [F("hello/big", b"z" * 5000)], raw_patch=trunc)
# gzip bomb: 512 MiB of zeros inside a tar entry
def bomb():
    bio = io.BytesIO()
    ti = tarfile.TarInfo("hello/bomb"); ti.size = 512 * 1024 * 1024; ti.mode = 0o644
    hdr = ti.tobuf(tarfile.GNU_FORMAT)
    with gzip.GzipFile(fileobj=open(f"{out}/16_gzip_bomb.tar.gz", "wb"), mode="wb", compresslevel=9) as g:
        g.write(hdr)
        z = b"\0" * (1024 * 1024)
        for _ in range(512): g.write(z)
        g.write(b"\0" * 1024)
bomb()
open(f"{out}/17_not_gzip.tar.gz", "wb").write(b"this is not gzip at all")
# many entries (200k empty files) for the tracked-path limit
many = [F(f"hello/f{i}", b"") for i in range(200000)]
mk("18_many_entries", many)
print(sorted(os.listdir(out)))
