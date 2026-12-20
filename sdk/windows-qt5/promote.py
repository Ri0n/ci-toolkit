#!/usr/bin/env python3
"""Promote one exact successful Qt 5 SDK artifact, with corresponding sources."""
import argparse
import hashlib
import json
import re
import shutil
import subprocess
import tarfile
import tempfile
import zipfile
from pathlib import Path


def run(*args, **kwargs):
    return subprocess.run(args, check=True, **kwargs)


def gh_json(endpoint):
    return json.loads(subprocess.check_output(["gh", "api", endpoint]))


def digest(path, algorithm="sha256"):
    with path.open("rb") as f:
        return hashlib.file_digest(f, algorithm).hexdigest()


def verify(path, expected, algorithm="sha256"):
    actual = digest(path, algorithm)
    if actual != expected:
        raise RuntimeError(f"{path.name}: {algorithm} mismatch: {actual} != {expected}")


def download(urls, destination, expected, algorithm):
    for url in urls:
        try:
            run("curl", "--fail", "--location", "--proto", "=https", "--proto-redir", "=https",
                "--retry", "3", "--connect-timeout", "30", "--max-time", "300",
                "--output", str(destination), url)
            verify(destination, expected, algorithm)
            return
        except subprocess.CalledProcessError:
            destination.unlink(missing_ok=True)
    raise RuntimeError(f"Unable to download {destination.name}")


def git_source(url, commit, destination, prefix, work):
    repo = work / prefix
    run("git", "init", "--quiet", str(repo))
    run("git", "-C", str(repo), "fetch", "--depth=1", url, commit)
    actual = subprocess.check_output(["git", "-C", str(repo), "rev-parse", "FETCH_HEAD"], text=True).strip()
    if actual != commit:
        raise RuntimeError(f"Unexpected source revision: {actual}")
    run("git", "-C", str(repo), "archive", "--format=tar.gz", f"--prefix={prefix}/",
        f"--output={destination}", commit)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("manifest", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    manifest = json.loads(args.manifest.read_text())
    if manifest["schema"] != 1:
        raise RuntimeError("Unsupported release manifest")
    repo = "Ri0n/ci-toolkit"
    run_data = gh_json(f"repos/{repo}/actions/runs/{manifest['run_id']}")
    if (run_data["status"], run_data["conclusion"], run_data["head_branch"], run_data["head_sha"], run_data["path"]) != (
        "completed", "success", "main", manifest["build_sha"], ".github/workflows/windows-qt5-sdk.yml"
    ):
        raise RuntimeError("The pinned SDK workflow is not a successful main build")
    artifact = gh_json(f"repos/{repo}/actions/artifacts/{manifest['artifact_id']}")
    if (artifact["name"], artifact["expired"], artifact["digest"], artifact["workflow_run"]["id"],
        artifact["workflow_run"]["head_sha"]) != (
        manifest["artifact_name"], False, "sha256:" + manifest["artifact_sha256"],
        manifest["run_id"], manifest["build_sha"]
    ):
        raise RuntimeError("The pinned artifact metadata does not match")
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=False)
    with tempfile.TemporaryDirectory() as temporary:
        work = Path(temporary)
        outer = work / "artifact.zip"
        with outer.open("wb") as f:
            run("gh", "api", f"repos/{repo}/actions/artifacts/{manifest['artifact_id']}/zip", stdout=f)
        verify(outer, manifest["artifact_sha256"])
        basename = manifest["artifact_name"]
        sdk_name = basename + ".zip"
        checksum_name = sdk_name + ".sha256"
        with zipfile.ZipFile(outer) as z:
            if sorted(z.namelist()) != sorted([sdk_name, checksum_name]):
                raise RuntimeError("Unexpected SDK artifact contents")
            z.extractall(output)
        verify(output / sdk_name, manifest["sdk_sha256"])
        if (output / checksum_name).read_text().split() != [manifest["sdk_sha256"], sdk_name]:
            raise RuntimeError("Unexpected SDK checksum file")

        sources = work / "sources"
        sources.mkdir()
        with zipfile.ZipFile(output / sdk_name) as z:
            for name in ("sources.lock.json", "vcpkg-packages.txt", "build.ps1", "package.ps1",
                         "x64-win7.cmake", "qt-configure.txt", "toolchain.txt", "smoke.ps1"):
                (sources / name).write_bytes(z.read(name))
            for name in z.namelist():
                if name.startswith("smoke/") and not name.endswith("/"):
                    z.extract(name, sources)
        shutil.copyfile(args.manifest, sources / "release-manifest.json")
        lock = json.loads((sources / "sources.lock.json").read_text())
        packages = {}
        for line in (sources / "vcpkg-packages.txt").read_text().splitlines():
            match = re.match(r"^(\w[\w-]*):x64-win7\s+(\S+)", line)
            if match:
                packages[match[1]] = match[2]
        expected = {port: version for entry in manifest["native_sources"] for port, version in entry["ports"].items()}
        if packages != expected:
            raise RuntimeError(f"Native dependency source manifest does not match SDK packages: {packages}")
        for module in lock["modules"]:
            name = module["name"]
            if "git" in module:
                git_source(module["git"], module["commit"], sources / f"{name}-{module['commit']}.tar.gz",
                           name, work)
            else:
                download([module["url"]], sources / f"{name}-{lock['qt']}.tar.xz", module["sha256"], "sha256")
        vcpkg = lock["vcpkg"]
        git_source(vcpkg["git"], vcpkg["commit"], sources / f"vcpkg-{vcpkg['commit']}.tar.gz", "vcpkg", work)
        for entry in manifest["native_sources"]:
            # Check each SHA-512 against the exact vcpkg port recipe before downloading.
            for port in entry["ports"]:
                recipe = subprocess.check_output(["git", "-C", str(work / "vcpkg"), "show",
                                                  f"{vcpkg['commit']}:ports/{port}/portfile.cmake"], text=True)
                if entry["sha512"] not in recipe:
                    raise RuntimeError(f"Unexpected source checksum for {port}")
            download(entry["urls"], sources / entry["filename"], entry["sha512"], "sha512")
        source_name = basename + "-sources.tar"
        def normalized(info):
            info.mtime = info.uid = info.gid = 0
            info.uname = info.gname = ""
            return info

        with tarfile.open(output / source_name, "w") as tar:
            tar.add(sources, arcname="sources", filter=normalized)
        (output / (source_name + ".sha256")).write_text(f"{digest(output / source_name)}  {source_name}\n")
        for path in sorted(output.iterdir()):
            print(f"{digest(path)}  {path.name}")


if __name__ == "__main__":
    main()
