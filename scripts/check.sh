#!/usr/bin/env bash
# What can be checked without building anything: scripts lint, and recipes and
# pins agree with each other.
set -euo pipefail

cd "$(dirname "$0")/.."

scripts=()
while IFS= read -r file; do scripts+=("$file"); done < <(
    find base docker image scripts src toolchain -type f \
        \( -name '*.sh' -o -path 'docker/scripts/*' \) | sort)
for file in "${scripts[@]}"; do bash -n "$file"; done
# Excluded: variables a recipe sets for its driver (2034), commas and dashes in
# arguments of other programs (2054, 2100), and cd under set -e (2164).
shellcheck --severity=warning --exclude=SC2034,SC2054,SC2100,SC2164 "${scripts[@]}"

python3 - <<'PY'
import json, pathlib, re, sys, xml.dom.minidom

problems = []
pins = json.load(open("base/sources.json"))["sources"]
for name, pin in pins.items():
    if not re.fullmatch(r"[0-9a-f]{64}", pin.get("sha256") or ""):
        problems.append(f"{name} has no sha256")

def value(text, variable):
    match = re.search(rf'^{variable}="([^"]*)"', text, re.M)
    return match.group(1).replace("\\\n", " ").split() if match else []

recipes, used, optional = {}, set(), set()
for path in pathlib.Path("base/recipes").glob("*/recipe.sh"):
    if path.parent.name == "_template":
        continue
    text = path.read_text()
    recipes[path.parent.name] = value(text, "RECIPE_DEPENDS")
    if re.search(r"^RECIPE_OPTIONAL=1", text, re.M):
        optional.add(path.parent.name)
    for source in value(text, "RECIPE_SOURCE") + value(text, "RECIPE_EXTRA_SOURCES"):
        used.add(source)
        if source not in pins:
            problems.append(f"{path.parent.name} uses {source}, which is not pinned")

for name, needs in recipes.items():
    problems += [f"{name} depends on {n}, which has no recipe" for n in needs if n not in recipes]

problems += [f"{name} is always built and depends on {n}, which is optional"
             for name, needs in recipes.items() if name not in optional for n in needs if n in optional]

done, stack = set(), []
def visit(name):
    if name in stack:
        problems.append("cycle: " + " -> ".join(stack[stack.index(name):] + [name]))
    elif name in recipes and name not in done:
        stack.append(name)
        for need in recipes[name]:
            visit(need)
        stack.pop()
        done.add(name)
for name in sorted(recipes):
    visit(name)

# The toolchain's scripts fetch by name too.
scripts = "\n".join(p.read_text() for d in ("toolchain", "docker", "base/scripts")
                    for p in pathlib.Path(d).rglob("*") if p.is_file())
problems += [f"nothing uses the pin {n}" for n in sorted(set(pins) - used)
             if not re.search(rf"\b{re.escape(n)}\b", scripts)]

# A program names a git package by the commit that is pinned.
for path in pathlib.Path("src").glob("*/package.sb"):
    for url, rev in re.findall(r'\.git\("[^"]*",\s*"([^"]*)",\s*rev:\s*"([^"]*)"', path.read_text()):
        if not any(pin["url"].startswith(url + "/archive/") and pin["version"] == rev for pin in pins.values()):
            problems.append(f"{path} takes {url} at {rev}, which is not pinned")

# What a package takes is in its lock, or a build with --locked, as all of CI's are,
# refuses it.
for path in pathlib.Path("src").glob("*/package.sb"):
    lock = path.parent / "sable.lock"
    written = path.read_text()
    needs = re.findall(r'\.(?:path|git)\("([^"]*)"', written)
    if needs and not lock.is_file():
        problems.append(f"{path.parent} has no sable.lock")
        continue
    own = re.search(r'name: "([^"]*)"', written).group(1)
    entry = next((part for part in lock.read_text().split("[[package]]") if f'name = "{own}"' in part), "") if needs else ""
    problems += [f"{lock} does not have {name}, which the package takes: check it once without --locked"
                 for name in needs if not re.search(rf'"{re.escape(name)} [^"]*"', entry)]
    # So is what these take, which changes without the package that has the lock.
    for part in lock.read_text().split("[[package]]") if needs else []:
        source = re.search(r'source = "path\+([^"]*)"', part)
        other = path.parent / source.group(1) / "package.sb" if source else path
        if other == path or not other.is_file(): continue
        taken = re.search(r'^    dependencies: \[.*?\]', other.read_text(), re.S | re.M)
        problems += [f"{lock} does not have that {other.parent.name} takes {name}: check {path.parent} once without --locked"
                     for name in re.findall(r'\.(?:path|git)\("([^"]*)"', taken.group(0) if taken else "")
                     if f'"{name} ' not in part]

# A recipe is given the folders it names and no others, so all that its packages
# take by path are among them. What a package has for its tests alone is asked for
# only where it is the one that is built, which is named first.
for path in pathlib.Path("base/recipes").glob("*/recipe.sh"):
    given = value(path.read_text(), "RECIPE_SABLE")
    for name in given:
        manifest = pathlib.Path("src", name, "package.sb")
        if not manifest.is_file():
            problems.append(f"{path.parent.name} names src/{name}, which is no package")
            continue
        written = manifest.read_text()
        if name != given[0]:
            written = re.sub(r"devDependencies: \[[^\]]*\]", "", written)
        for needed in re.findall(r'\.path\("[^"]*",\s*"\.\./([^"/]*)"', written):
            if needed not in given:
                problems.append(f"{path.parent.name} builds src/{name}, which needs src/{needed}: it is not in RECIPE_SABLE")

# A library that two recipes build is one of both, and only the first has it: it is to
# be made by jinx-libraries, or the build stops at the second.
def parts(names, seen):
    for name in names:
        manifest = pathlib.Path("src", name, "package.sb")
        if name in seen or not manifest.is_file():
            continue
        # Not what its tests and its build use.
        written = re.sub(r"(?:devDependencies|tools): \[[^\]]*\]", "", manifest.read_text())
        if ".library(path" in written:
            seen.add(name)
        seen.update(re.findall(r'\.git\("([^"]*)"', written))
        parts(re.findall(r'\.path\("[^"]*",\s*"\.\./([^"/]*)"', written), seen)
    return seen

made = pathlib.Path("base/recipes/jinx-libraries/recipe.sh").read_text()
shared = parts(re.search(r"for package in ([^;]*);", made).group(1).split(), set())
owners = {}
for path in sorted(pathlib.Path("base/recipes").glob("*/recipe.sh")):
    if path.parent.name == "jinx-libraries":
        continue
    written = path.read_text()
    built = re.findall(r"jinx_sable_(?:build|application) (\S+)", written)
    for name in parts([n for n in built if n in value(written, "RECIPE_SABLE")], set()) - shared:
        owners.setdefault(name, []).append(path.parent.name)
problems += [f"{name} is built by {' and '.join(all)}: add its package to jinx-libraries"
             for name, all in sorted(owners.items()) if len(all) > 1]

# The compiler in the image's build is the one `sable` takes in this repository.
toolchain = pathlib.Path("sable-toolchain").read_text().strip()
problems += [f"{name} is {pins[name]['version']}, and sable-toolchain says {toolchain}"
             for name in ("sable-arm64", "sable-x86_64") if pins[name]["version"] != toolchain]

# What a recipe promises of a running system; jinx-conformance knows the rest.
for path in pathlib.Path("base/recipes").glob("*/promises.json"):
    try:
        json.loads(path.read_text())
    except ValueError as error:
        problems.append(f"{path} is no JSON: {error}")

# ProtectHome=yes hides /run/user as well, and with it the folder the unit is given.
for path in pathlib.Path("base").rglob("*.service"):
    unit = path.read_text()
    if re.search(r"^ProtectHome=(?:yes|true)$", unit, re.M) and "/run/user/" in unit:
        problems.append(f"{path} uses /run/user, which ProtectHome=yes hides: tmpfs and BindPaths instead")

for path in pathlib.Path("base").rglob("*.xml"):
    xml.dom.minidom.parse(str(path))

print("\n".join(problems) or f"{len(recipes)} recipes and {len(pins)} pins agree")
sys.exit(bool(problems))
PY
