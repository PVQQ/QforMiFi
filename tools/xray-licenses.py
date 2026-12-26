"""Bundle notices for the exact Linux/ARM build, in reproducible order."""
import gzip
import pathlib
import re
import subprocess
import sys

out = pathlib.Path(sys.argv[1])
fmt = "{{if .Module}}{{.Module.Path}} {{.Module.Version}} {{.Module.Dir}}{{end}}"
deps = subprocess.check_output(["go", "list", "-mod=readonly", "-deps", "-f", fmt, "./qformifi"], text=True)
modules = {}
for row in deps.splitlines():
    if not row:
        continue
    name, version, directory = row.split(" ", 2)
    if name != "github.com/xtls/xray-core":
        modules[name + " " + version] = pathlib.Path(directory)
modules["Go " + subprocess.check_output(["go", "env", "GOVERSION"], text=True).strip()] = pathlib.Path(
    subprocess.check_output(["go", "env", "GOROOT"], text=True).strip()
)
notices = []
for name, root in sorted(modules.items()):
    found = False
    for path in sorted(root.iterdir()):
        if path.is_file() and re.match(r"^(license|licence|copying|copyright|notice|patents)([._-].*)?$", path.name, re.I):
            notices.append(f"--- {name} / {path.name} ---\n\n".encode() + path.read_bytes() + b"\n")
            found = True
    if not found:
        sys.exit("Missing license for " + name)
print("License bundles:", len(modules))
out.write_bytes(gzip.compress(b"\n".join(notices), mtime=0))
